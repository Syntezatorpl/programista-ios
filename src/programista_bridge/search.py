"""Zakładka „Wyszukiwanie”: serwer wyszukiwania autora z zapasem w lokalnym indeksie.

Wzory: `gui/search_tab.py` (`SearchTab`, `_SearchResultsProvider`),
`core/hub_api.py` (`HubClient`), `core/search_index.py` (`SearchIndex`).

- Pierwsza strona: `HubClient.search`; przy błędzie — lokalny indeks z ostrzeżeniem
  (`_fetch_next_page(reset=True)`). Kolejne strony („Pokaż więcej”) tylko online,
  a ich błąd jest błędem metody.
- Stronicowanie kursorem: kursor to najmniejsze `item_id` strony, „jest więcej”,
  gdy strona jest pełna i kursor istnieje. Strona ma 100 wyników, gdy wśród typów
  jest archiwum, a 200 bez niego.
- Wyniki kolejnych stron są doklejane i deduplikowane; całość jest grupowana po
  stacjach i dniach jak w `_SearchResultsProvider.set_results` (stacje o tej samej
  nazwie dostają dopisek typu, np. „TVP 1 (TV z udogodnieniami)”).
- Szczegóły: tekst z serwera, skrót, podtytuł z udogodnieniami, „Brak szczegółów.”.

Stan wyszukiwania (wyniki, kursor) jest w moście, jak w zakładce desktopu:
`search` zwraca `search_id`, a `search_more` i `search_schedule` z niego korzystają.
Most pamięta kilka ostatnich wyszukiwań; starsze dają błąd `search_not_found`.
"""

from __future__ import annotations

import itertools
import logging
import threading
from collections import OrderedDict
from dataclasses import dataclass, field
from datetime import date, time
from typing import Any

from tvguide_app.core.models import ACCESSIBILITY_FEATURE_LABELS, ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.search_index import SearchResult
from tvguide_app.core.settings import SearchKindFilters

from programista_bridge.codec import NO_DETAILS, date_arg, item_from_json, item_to_json, source_from_json, str_arg
from programista_bridge.errors import (
    BAD_ARGS,
    PROVIDER,
    PROVIDER_MESSAGE,
    SEARCH_NOT_FOUND,
    BridgeError,
    ProviderFailure,
    classify,
)
from programista_bridge.registry import method

_LOG = logging.getLogger("programista.bridge")

ALL_KINDS = ("tv", "radio", "tv_accessibility", "archive")
# `SEARCH_KIND_LABELS` z `gui/search_tab.py` (etykiety filtrów i kolumny „Typ”).
SEARCH_KIND_LABELS = {
    "tv": "Telewizja",
    "radio": "Radio",
    "tv_accessibility": "TV z udogodnieniami",
    "archive": "Archiwum",
}
PAGE_SIZE_WITH_ARCHIVE = 100
PAGE_SIZE = 200
KEEP_SESSIONS = 8

# Teksty paska stanu i zakładki (`gui/search_tab.py`).
EMPTY_QUERY = "Wpisz frazę i naciśnij Szukaj."
ONLINE_ERROR = "Błąd wyszukiwania online."


def selected_kinds(filters: SearchKindFilters) -> frozenset[str]:
    """`_UiFilters.selected`: żaden typ zaznaczony = wszystkie."""
    chosen = {k for k in ALL_KINDS if getattr(filters, k)}
    return frozenset(chosen or ALL_KINDS)


def page_size_for(kinds: frozenset[str]) -> int:
    # Archiwum jest ogromne: mniejsza strona dla szybkości (`_page_size`).
    return PAGE_SIZE_WITH_ARCHIVE if "archive" in kinds else PAGE_SIZE


def _parse_hhmm(value: str) -> time | None:
    """Kopia `_parse_hhmm` z `gui/search_tab.py` (moduł GUI importuje wx).

    Nie zastępuje jej `parse_time_hhmm` rdzenia, która czyta tylko `GG:MM`; ta funkcja
    czyta też `GG:MM:SS` i dłuższe zapisy ISO, jak desktop.
    """
    value = (value or "").strip()
    if not value:
        return None
    try:
        if len(value) == 5:
            return time.fromisoformat(value)
        return time.fromisoformat(value[:8])
    except ValueError:
        return None


def format_accessibility(features: tuple[str, ...]) -> str:
    return ", ".join(ACCESSIBILITY_FEATURE_LABELS.get(f, str(f)) for f in features)  # type: ignore[arg-type]


def dedup_key(r: SearchResult) -> tuple[str, str, str, str, str, str]:
    return (
        str(r.kind),
        str(r.provider_id),
        str(r.source_id),
        r.day.isoformat(),
        str(r.start),
        str(r.title).casefold(),
    )


def merge_results(previous: list[SearchResult], page: list[SearchResult]) -> list[SearchResult]:
    """Doklejenie strony i deduplikacja (`on_success` w `_fetch_next_page`)."""
    seen: set[tuple[str, str, str, str, str, str]] = set()
    out: list[SearchResult] = []
    for r in list(previous) + list(page):
        key = dedup_key(r)
        if key in seen:
            continue
        seen.add(key)
        out.append(r)
    return out


def next_page_state(page: list[SearchResult], page_size: int) -> tuple[int | None, bool]:
    """Kursor = najmniejsze `item_id`; „jest więcej”, gdy strona pełna i kursor istnieje."""
    ids = [r.item_id for r in page if isinstance(r.item_id, int)]
    cursor = min(ids) if ids else None
    return cursor, len(page) >= page_size and cursor is not None


@dataclass
class GroupedResults:
    """`_SearchResultsProvider.set_results`: wyniki jako stacje, dni i ramówki par."""

    sources: list[Source] = field(default_factory=list)
    days: list[date] = field(default_factory=list)
    items_by_pair: dict[tuple[str, str, date], list[ScheduleItem]] = field(default_factory=dict)
    days_by_source: dict[tuple[str, str], list[date]] = field(default_factory=dict)
    sources_by_day: dict[date, list[Source]] = field(default_factory=dict)
    kind_by_provider_id: dict[str, str] = field(default_factory=dict)

    @classmethod
    def build(cls, results: list[SearchResult]) -> GroupedResults:
        kinds_by_provider_id: dict[str, str] = {}
        source_names_by_key: dict[tuple[str, str], str] = {}
        for r in results:
            pid = str(r.provider_id)
            kinds_by_provider_id.setdefault(pid, r.kind)
            src_key = (pid, str(r.source_id))
            if src_key not in source_names_by_key:
                source_names_by_key[src_key] = str(r.source_name)

        name_counts: dict[str, int] = {}
        for name in source_names_by_key.values():
            key = str(name).casefold()
            name_counts[key] = name_counts.get(key, 0) + 1

        sources_by_key: dict[tuple[str, str], Source] = {}
        for (pid, sid), name in source_names_by_key.items():
            label = str(name)
            if name_counts.get(label.casefold(), 0) > 1:
                kind = kinds_by_provider_id.get(pid)
                kind_label = SEARCH_KIND_LABELS.get(kind or "", str(kind or "")).strip()
                if kind_label:
                    label = f"{label} ({kind_label})"
            sources_by_key[(pid, sid)] = Source(provider_id=ProviderId(pid), id=SourceId(sid), name=label)

        items_by_pair: dict[tuple[str, str, date], list[ScheduleItem]] = {}
        days_by_source: dict[tuple[str, str], set[date]] = {}
        days_with_sources: dict[date, set[tuple[str, str]]] = {}
        for r in results:
            pid, sid = str(r.provider_id), str(r.source_id)
            src = sources_by_key.get((pid, sid))
            if not src:
                continue
            item = ScheduleItem(
                provider_id=ProviderId(pid),
                source=src,
                day=r.day,
                start_time=_parse_hhmm(r.start),
                end_time=None,
                title=r.title,
                subtitle=r.subtitle,
                details_ref=r.details_ref,
                details_summary=r.details_summary,
                accessibility=r.accessibility,
            )
            items_by_pair.setdefault((pid, sid, r.day), []).append(item)
            days_by_source.setdefault((pid, sid), set()).add(r.day)
            days_with_sources.setdefault(r.day, set()).add((pid, sid))

        for items in items_by_pair.values():
            items.sort(key=lambda it: (it.start_time or time.min, it.title.casefold()))

        sources = sorted(sources_by_key.values(), key=lambda s: s.name.casefold())
        # Desktop sortuje zbiór stacji dnia po nazwie; przy równych nazwach kolejność
        # bierzemy z listy stacji, żeby wynik był powtarzalny.
        sources_by_day = {
            d: [s for s in sources if (str(s.provider_id), str(s.id)) in keys]
            for d, keys in days_with_sources.items()
        }
        return cls(
            sources=sources,
            days=sorted(days_with_sources),
            items_by_pair=items_by_pair,
            days_by_source={k: sorted(v) for k, v in days_by_source.items()},
            sources_by_day=sources_by_day,
            kind_by_provider_id=kinds_by_provider_id,
        )

    def kind_for(self, provider_id: str) -> str | None:
        return self.kind_by_provider_id.get((provider_id or "").strip())

    def kind_json(self, provider_id: str) -> dict[str, Any]:
        kind = self.kind_for(provider_id)
        return {"kind": kind, "kind_label": SEARCH_KIND_LABELS.get(kind or "", str(kind or ""))}

    def count_for_source(self, source: Source) -> int:
        """Liczba wyników stacji (wszystkie dni) — do etykiety wiersza."""
        key = (str(source.provider_id), str(source.id))
        return sum(len(self.items_by_pair.get((*key, d), [])) for d in self.days_by_source.get(key, []))

    def count_for_day(self, day: date, source: Source | None = None) -> int:
        """Liczba wyników dnia (albo stacji w tym dniu)."""
        if source is not None:
            return len(self.items_by_pair.get((str(source.provider_id), str(source.id), day), []))
        return sum(
            len(self.items_by_pair.get((str(s.provider_id), str(s.id), day), []))
            for s in self.sources_by_day.get(day, [])
        )

    def source_json(self, source: Source) -> dict[str, Any]:
        return {
            "provider_id": str(source.provider_id),
            "id": str(source.id),
            "name": source.name,
            **self.kind_json(str(source.provider_id)),
        }


@dataclass
class SearchSession:
    id: str
    query: str
    kinds: frozenset[str]
    page_size: int
    mode: str | None = None
    results: list[SearchResult] = field(default_factory=list)
    cursor: int | None = None
    has_more: bool = False
    warning: str | None = None
    grouped: GroupedResults = field(default_factory=GroupedResults)
    lock: threading.Lock = field(default_factory=threading.Lock)

    def apply(self, mode: str, page: list[SearchResult], warning: str | None, *, reset: bool) -> None:
        self.mode = mode
        self.warning = warning
        if mode == "online":
            cursor, has_more = next_page_state(page, self.page_size)
            self.results = merge_results([] if reset else self.results, page)
            self.cursor = cursor
            self.has_more = has_more
        else:
            # Wyniki lokalne obejmują tylko to, co już przeglądano; bez kolejnych stron.
            self.results = list(page)
            self.cursor = None
            self.has_more = False
        self.grouped = GroupedResults.build(self.results)

    def status_text(self) -> str:
        """Pasek stanu po wyszukiwaniu (`on_success` w `_fetch_next_page`)."""
        online = self.mode == "online"
        if not self.results:
            return "Brak wyników" + (" (online)." if online else " (w pobranych danych).")
        msg = f"{'Wyniki (online)' if online else 'Wyniki (lokalnie)'}: {len(self.results)}"
        if online and self.has_more:
            msg += " • następna strona"
        if self.warning and not online:
            msg += f" • {self.warning}"
        return msg

    def to_json(self) -> dict[str, Any]:
        g = self.grouped
        return {
            "search_id": self.id,
            "query": self.query,
            "kinds": [k for k in ALL_KINDS if k in self.kinds],
            "page_size": self.page_size,
            "mode": self.mode,
            "count": len(self.results),
            "cursor": self.cursor,
            "has_more": self.has_more,
            # Przycisk „Pokaż więcej” jest aktywny tylko online (`_update_paging_controls`).
            "can_load_more": self.mode == "online" and self.has_more,
            "warning": self.warning,
            "status_text": self.status_text(),
            "results_label": f"Wyniki: {len(self.results)}",
            # Liczba wyników stacji, dnia i stacji w dniu (`count`): po „Pokaż więcej” zmienia
            # się przy wierszach, także gdy nie doszła żadna nowa stacja ani dzień. Nie
            # w `source_json` (używa go też `search_schedule`).
            "sources": [
                {
                    **g.source_json(s),
                    "days": [d.isoformat() for d in g.days_by_source.get((str(s.provider_id), str(s.id)), [])],
                    "count": g.count_for_source(s),
                }
                for s in g.sources
            ],
            "days": [
                {
                    "day": d.isoformat(),
                    "count": g.count_for_day(d),
                    "sources": [
                        {**g.source_json(s), "count": g.count_for_day(d, s)} for s in g.sources_by_day.get(d, [])
                    ],
                }
                for d in g.days
            ],
        }


class SearchSessions:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._sessions: OrderedDict[str, SearchSession] = OrderedDict()
        self._counter = itertools.count(1)

    def create(self, query: str, kinds: frozenset[str]) -> SearchSession:
        with self._lock:
            session = SearchSession(
                id=f"search-{next(self._counter)}",
                query=query,
                kinds=kinds,
                page_size=page_size_for(kinds),
            )
            self._sessions[session.id] = session
            while len(self._sessions) > KEEP_SESSIONS:
                self._sessions.popitem(last=False)
            return session

    def get(self, search_id: str) -> SearchSession:
        with self._lock:
            session = self._sessions.get(search_id)
        if session is None:
            raise BridgeError(
                SEARCH_NOT_FOUND, "Wyniki tego wyszukiwania wygasły. Wyszukaj ponownie."
            )
        return session


def _kinds_arg(rt: Any, args: dict[str, Any]) -> frozenset[str]:
    value = args.get("kinds")
    if value is None:
        # Jak desktop: zapamiętane filtry typów (`settings.json`).
        return selected_kinds(rt.settings_store.get_search_kind_filters())
    if not isinstance(value, list) or any(not isinstance(k, str) for k in value):
        raise BridgeError(BAD_ARGS, "Argument „kinds” musi być listą typów.")
    unknown = sorted(set(value) - set(ALL_KINDS))
    if unknown:
        raise BridgeError(
            BAD_ARGS, f"Nieznane typy: {', '.join(unknown)}. Dozwolone: {', '.join(ALL_KINDS)}."
        )
    return frozenset(value or ALL_KINDS)


def _fetch_page(rt: Any, session: SearchSession, *, reset: bool) -> None:
    """`SearchTab._fetch_next_page`: online, a przy błędzie pierwszej strony lokalnie."""
    cursor = None if reset else session.cursor
    try:
        page = rt.hub.search(
            session.query, kinds=set(session.kinds), limit=session.page_size, cursor=cursor
        )
    except Exception as e:  # noqa: BLE001 - jak na desktopie: każdy błąd serwera
        if not reset:
            raise ProviderFailure(e) from e
        _LOG.warning("Wyszukiwanie online: %s: %s", type(e).__name__, e)
        # Komunikat dla użytkownika zamiast surowego tekstu wyjątku (desktop: `str(e)`);
        # polskie teksty `HubClient` („Nie udało się połączyć z serwerem wyszukiwania.”)
        # zostają, błąd HTTP ma kod i wyjaśnienie.
        code, warning = classify(ProviderFailure(e))
        if code == PROVIDER and warning == PROVIDER_MESSAGE:
            warning = ONLINE_ERROR
    else:
        session.apply("online", page, None, reset=reset)
        return
    # Poza blokiem `except`: błąd lokalnej bazy nie może dziedziczyć błędu sieci
    # w łańcuchu wyjątków (inaczej byłby zgłoszony jako `network`, a nie `storage`).
    local = rt.search_index.search(session.query, kinds=set(session.kinds))
    session.apply("local", local, warning, reset=True)


@method("search", network=True, summary="Wyszukiwanie programów: online, a przy błędzie lokalnie.")
def search(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    query = (str_arg(args, "query", required=False) or "").strip()
    kinds = _kinds_arg(rt, args)
    if not query:
        # `refresh_all` bez frazy: puste wyniki i podpowiedź na pasku stanu.
        return {
            "search_id": None,
            "query": "",
            "kinds": [k for k in ALL_KINDS if k in kinds],
            "page_size": page_size_for(kinds),
            "mode": None,
            "count": 0,
            "cursor": None,
            "has_more": False,
            "can_load_more": False,
            "warning": None,
            "status_text": EMPTY_QUERY,
            "results_label": "Wyniki: 0",
            "sources": [],
            "days": [],
        }
    session = rt.search_sessions.create(query, kinds)
    with session.lock:
        _fetch_page(rt, session, reset=True)
        return session.to_json()


@method("search_more", network=True, summary="Następna strona wyników online („Pokaż więcej”).")
def search_more(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    session = rt.search_sessions.get(str_arg(args, "search_id"))
    with session.lock:  # jedna strona naraz, jak `_is_loading` na desktopie
        if session.mode == "online" and session.has_more:
            _fetch_page(rt, session, reset=False)
        return session.to_json()


def _search_item_json(grouped: GroupedResults, item: ScheduleItem) -> dict[str, Any]:
    # Kolumny „Typ” i „Udogodnienia” listy wyników; typ według dostawcy, jak na desktopie.
    return {**item_to_json(item), **grouped.kind_json(str(item.provider_id))}


@method("search_schedule", summary="Wyniki wyszukiwania dla stacji i dnia.")
def search_schedule(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    session = rt.search_sessions.get(str_arg(args, "search_id"))
    source = source_from_json(args.get("source"))
    day = date_arg(args, "day")
    with session.lock:
        grouped = session.grouped
    items = grouped.items_by_pair.get((str(source.provider_id), str(source.id), day), [])
    return {
        "search_id": session.id,
        "source": grouped.source_json(source),
        "day": day.isoformat(),
        "count": len(items),
        "items": [_search_item_json(grouped, item) for item in items],
    }


@method("search_details", network=True, summary="Szczegóły wyniku wyszukiwania.")
def search_details(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    item = item_from_json(args.get("item"))
    # `_SearchResultsProvider.get_item_details`.
    if item.details_ref:
        try:
            text = rt.hub.get_details_text(str(item.provider_id), item.details_ref)
        except Exception as e:  # noqa: BLE001 - jak na desktopie: błąd serwera = brak tekstu
            _LOG.warning("Szczegóły z serwera wyszukiwania: %s: %s", type(e).__name__, e)
            text = None
        if text:
            return {"text": text, "source": "server"}
    if item.details_summary:
        return {"text": item.details_summary, "source": "summary"}
    parts: list[str] = []
    if item.subtitle:
        parts.append(item.subtitle)
    if item.accessibility:
        parts.append(f"Udogodnienia: {format_accessibility(item.accessibility)}")
    text = "\n".join(parts).strip()
    return {"text": text or NO_DETAILS, "source": "local" if text else "none"}
