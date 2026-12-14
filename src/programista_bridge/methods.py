"""Metody mostu korzystające ze środowiska rdzenia (`Runtime`).

Grupy (kontrakt: `docs/ios/bridge-api.md`):

- ramówki: `list_sources`, `list_days`, `days_for_source`, `sources_for_day`,
  `get_schedule`, `get_details` — wzorowane na `gui/schedule_tabs.py`; rodzaj
  `tv_accessibility` bierze listy z indeksu udogodnień (`a11y.py`);
- ulubione: `favorites_list`, `favorite_add`, `favorite_remove`;
- ustawienia: `get_settings`, `set_settings`;
- utrzymanie: `update_providers`, `providers_status`, `clear_cache`, `log_path`.
"""

from __future__ import annotations

import logging
from collections.abc import Callable
from datetime import date
from typing import Any

from tvguide_app.core.favorites import FavoriteRef, decode_favorite_source_id
from tvguide_app.core.models import Source
from tvguide_app.core.providers.base import ScheduleProvider
from tvguide_app.core.settings import SearchKindFilters, TvAccessibilityFilters

from programista_bridge import a11y, clock, full_day, past_days, search
from programista_bridge.codec import (
    bool_arg,
    date_arg,
    favorite_ref_to_json,
    favorite_source,
    item_from_json,
    item_to_json,
    object_arg,
    source_from_json,
    source_to_json,
)
from programista_bridge.errors import BAD_ARGS, UNSUPPORTED, BridgeError, pack_load_message, provider_call
from programista_bridge.kinds import KINDS, KindSpec, allowed_days, resolve_kind
from programista_bridge.registry import method
from programista_bridge.runtime import (
    LOG_KEEP_FILES,
    Runtime,
    current_log_file,
    list_log_files,
)

_LOG = logging.getLogger("programista.bridge")


def kind_provider(rt: Runtime, spec: KindSpec) -> ScheduleProvider:
    return getattr(rt, spec.provider_attr)


def add_to_search_index(rt: Runtime, search_kind: str | None, items: list[Any]) -> None:
    """Jak zakładki desktopu: każda pobrana ramówka trafia do lokalnego indeksu
    wyszukiwania; błąd indeksu nie psuje wyniku (trafia do logu)."""
    if search_kind is None or not items:
        return
    try:
        rt.search_index.add_items(search_kind, items)  # type: ignore[arg-type]
    except Exception as e:  # noqa: BLE001
        _LOG.warning("Indeks wyszukiwania: %s: %s", type(e).__name__, e)


def source_json(rt: Runtime, spec: KindSpec, source: Source) -> dict[str, Any]:
    """Stacja z informacją „czy ulubiona” (dla ulubionych: z opisem wpisu)."""
    data = source_to_json(source)
    if spec.kind == "favorites":
        ref = decode_favorite_source_id(data["id"])
        data["is_favorite"] = ref is not None
        if ref is not None:
            data["favorite"] = favorite_ref_to_json(rt.favorites_store.get(ref) or ref)
    elif spec.favorite_kind is not None:
        ref = FavoriteRef(
            kind=spec.favorite_kind,  # type: ignore[arg-type]
            provider_id=data["provider_id"],
            source_id=data["id"],
        )
        data["is_favorite"] = rt.favorites_store.is_favorite(ref)
    else:
        data["is_favorite"] = False
    return data


def fetch_sources(rt: Runtime, spec: KindSpec, *, force: bool, today: date) -> list[Source]:
    generation = rt.listings.generation()
    provider = kind_provider(rt, spec)
    sources = provider_call(lambda: provider.list_sources(force_refresh=force))
    rt.listings.put("sources", spec.kind, today, sources, generation=generation)
    return sources


def fetch_days(rt: Runtime, spec: KindSpec, *, force: bool, today: date) -> list[date]:
    """Dni dostawcy (przed regułą radia); zapamiętane dla `days_for_source`/`sources_for_day`."""
    generation = rt.listings.generation()
    provider = kind_provider(rt, spec)
    days = provider_call(lambda: provider.list_days(force_refresh=force))
    rt.listings.put("days", spec.kind, today, days, generation=generation)
    return days


def _remembered_sources(rt: Runtime, spec: KindSpec, *, force: bool, today: date) -> list[Source]:
    remembered = None if force else rt.listings.get("sources", spec.kind, today)
    return remembered if remembered is not None else fetch_sources(rt, spec, force=force, today=today)


def _remembered_raw_days(rt: Runtime, spec: KindSpec, *, force: bool, today: date) -> list[date]:
    """Dni rodzaju z pamięci list (przed regułą radia)."""
    remembered = None if force else rt.listings.get("days", spec.kind, today)
    return remembered if remembered is not None else fetch_days(rt, spec, force=force, today=today)


def _remembered_days(rt: Runtime, spec: KindSpec, *, force: bool, today: date) -> list[date]:
    return spec.filter_days(_remembered_raw_days(rt, spec, force=force, today=today), today)


class _PastDays:
    """Minione dni stacji rodzaju (`past_days.py`), liczone raz na dostawcę.

    Dla `favorites` — dni dostawcy ulubionej stacji w jej rodzaju (`tv` albo `radio`): rdzeń
    (`FavoritesProvider.list_days`, plik autora) liczy dni radia od dziś, więc most sięga
    do dostawców rodzajów sam.
    """

    def __init__(self, rt: Runtime, spec: KindSpec, today: date) -> None:
        self._rt = rt
        self._spec = spec
        self._today = today
        self._by_provider: dict[tuple[str, str], set[date]] = {}

    def for_provider(self, spec: KindSpec, provider_id: str) -> set[date]:
        key = (spec.kind, provider_id)
        if key not in self._by_provider:
            allowed = allowed_days(kind_provider(self._rt, spec), provider_id)
            kind_days: list[date] = []
            if allowed is None:
                kind_days = _remembered_raw_days(self._rt, spec, force=False, today=self._today)
            self._by_provider[key] = past_days.provider_past_days(
                spec.kind, provider_id, allowed, kind_days, self._today
            )
        return self._by_provider[key]

    def for_source(self, source: Source) -> set[date]:
        if self._spec.kind == "favorites":
            ref = decode_favorite_source_id(str(source.id))
            spec = KINDS.get(ref.kind) if ref is not None else None
            if ref is None or spec is None:
                return set()
            return self.for_provider(spec, ref.provider_id)
        return self.for_provider(self._spec, str(source.provider_id))

    def for_sources(self, sources: list[Source]) -> set[date]:
        out: set[date] = set()
        for source in sources:
            out |= self.for_source(source)
        return out


def _a11y_context(rt: Runtime, today: date) -> tuple[a11y.A11yIndex, frozenset[str], dict[str, Any]]:
    """Gotowy indeks udogodnień, wybrane udogodnienia i opis do wyniku."""
    index = a11y.ready_index(rt, today)
    filters = rt.settings_store.get_tv_accessibility_filters()
    extra = {"a11y_index": a11y.index_json(index), "filters": a11y.filters_json(filters)}
    return index, a11y.selected_features(filters), extra


def _a11y_days(
    rt: Runtime,
    today: date,
    *,
    wants_past: bool,
    days_of: Callable[[a11y.A11yIndex, frozenset[str]], list[date]],
    source: Source | None = None,
) -> tuple[list[date], dict[str, Any], dict[str, Any]]:
    """Dni z indeksu udogodnień (`days_of` wybiera listę) z polami wyniku list dni.

    Z prośbą o minione dni lista i opis indeksu pochodzą z indeksu z minionymi dniami
    (`a11y.past_index`); bez prośby `can_load_earlier` mówi, czy prośba może coś dołożyć.
    """
    index, selected, extra = _a11y_context(rt, today)
    default = days_of(index, selected)
    days = default
    if wants_past:
        past_index = a11y.past_index(rt, index)
        days = days_of(past_index, selected)
        extra["a11y_index"] = a11y.index_json(past_index)
    fields = past_days.result_fields(requested=wants_past, default=default, merged=days)
    if not wants_past:
        fields["can_load_earlier"] = a11y.has_past_candidates(index, source)
    return days, fields, extra


# --- ramówki --------------------------------------------------------------------


@method("list_sources", network=True, summary="Stacje danego rodzaju.")
def list_sources(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    spec = resolve_kind(args)
    force = bool_arg(args, "force_refresh", False)
    extra: dict[str, Any] = {}
    if spec.a11y_index:
        # `_nav_root_sources`: stacje mające choć jeden pasujący (albo nieznany) dzień.
        index, selected, extra = _a11y_context(rt, clock.today())
        sources = index.root_sources(selected)
    else:
        sources = fetch_sources(rt, spec, force=force, today=clock.today())
    return {
        "kind": spec.kind,
        "count": len(sources),
        "sources": [source_json(rt, spec, s) for s in sources],
        **extra,
    }


@method("list_days", network=True, summary="Dni danego rodzaju (radio: od dziś; z past_days także minione).")
def list_days(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    spec = resolve_kind(args)
    force = bool_arg(args, "force_refresh", False)
    wants_past = bool_arg(args, "past_days", False)
    today = clock.today()
    extra: dict[str, Any] = {}
    if spec.a11y_index:
        # `_nav_root_days`: dni mające choć jedną pasującą (albo nieznaną) stację.
        days, fields, extra = _a11y_days(
            rt, today, wants_past=wants_past, days_of=lambda index, selected: index.root_days(selected)
        )
    else:
        raw = fetch_days(rt, spec, force=force, today=today)
        default = spec.filter_days(raw, today)
        # Minione dni: suma minionych dni dostawców stacji rodzaju (`past_days.py`).
        sources = _remembered_sources(rt, spec, force=False, today=today)
        merged = past_days.merge(default, _PastDays(rt, spec, today).for_sources(sources))
        days = merged if wants_past else default
        fields = past_days.result_fields(requested=wants_past, default=default, merged=merged)
    return {
        "kind": spec.kind,
        "today": today.isoformat(),
        "count": len(days),
        "days": [d.isoformat() for d in days],
        **fields,
        **extra,
    }


@method("days_for_source", network=True, summary="Dni dostępne dla stacji (widok wg kanałów).")
def days_for_source(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    spec = resolve_kind(args)
    source = source_from_json(args.get("source"))
    force = bool_arg(args, "force_refresh", False)
    wants_past = bool_arg(args, "past_days", False)
    provider = kind_provider(rt, spec)
    today = clock.today()
    extra: dict[str, Any] = {}
    if spec.a11y_index:
        # `_nav_child_days_for_source` zakładki udogodnień.
        days, fields, extra = _a11y_days(
            rt,
            today,
            wants_past=wants_past,
            days_of=lambda index, selected: index.days_for_source(source, selected),
            source=source,
        )
    else:
        # Jak rozwinięcie stacji na desktopie: lista dni z ostatniego `list_days` rodzaju.
        default = _remembered_days(rt, spec, force=force, today=today)
        allowed = allowed_days(provider, str(source.provider_id))
        if allowed is not None:
            default = [d for d in default if d in allowed]
        # Minione dni dostawcy stacji (`past_days.py`).
        merged = past_days.merge(default, _PastDays(rt, spec, today).for_source(source))
        days = merged if wants_past else default
        fields = past_days.result_fields(requested=wants_past, default=default, merged=merged)
    return {
        "kind": spec.kind,
        "source": source_json(rt, spec, source),
        "today": today.isoformat(),
        "count": len(days),
        "days": [d.isoformat() for d in days],
        **fields,
        **extra,
    }


@method("sources_for_day", network=True, summary="Stacje mające dany dzień (widok wg dni).")
def sources_for_day(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    spec = resolve_kind(args)
    day = date_arg(args, "day")
    force = bool_arg(args, "force_refresh", False)
    wants_past = bool_arg(args, "past_days", False)
    provider = kind_provider(rt, spec)
    today = clock.today()
    extra: dict[str, Any] = {}
    if spec.a11y_index:
        # `_nav_child_sources_for_day` zakładki udogodnień.
        index, features, extra = _a11y_context(rt, today)
        if wants_past:
            index = a11y.past_index(rt, index)
            extra["a11y_index"] = a11y.index_json(index)
        selected = index.sources_for_day(day, features)
        days = index.days
    else:
        # Jak rozwinięcie dnia na desktopie: listy z ostatnich `list_sources` i `list_days`.
        sources = _remembered_sources(rt, spec, force=force, today=today)
        days = _remembered_days(rt, spec, force=force, today=today)
        allowed_by_provider = {
            pid: allowed_days(provider, pid) for pid in sorted({str(s.provider_id) for s in sources})
        }
        selected = []
        for source in sources:
            allowed = allowed_by_provider[str(source.provider_id)]
            if allowed is None or day in allowed:
                selected.append(source)
        if wants_past and day not in days:
            # Dzień miniony (spoza listy rodzaju) — stacje, których dostawca go ma
            # (`past_days.py`). W Ulubionych też: każda ulubiona stacja ma wszystkie dni
            # od dziś, ale minione dni tylko swojego dostawcy.
            resolver = _PastDays(rt, spec, today)
            selected = [s for s in sources if day in resolver.for_source(s)]
            days = past_days.merge(days, resolver.for_sources(sources))
    return {
        "kind": spec.kind,
        "day": day.isoformat(),
        "today": today.isoformat(),
        "day_listed": day in days,
        "count": len(selected),
        "sources": [source_json(rt, spec, s) for s in selected],
        "past_days": wants_past,
        **extra,
    }


@method("get_schedule", network=True, summary="Ramówka stacji na dzień.")
def get_schedule(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    spec = resolve_kind(args)
    source = source_from_json(args.get("source"))
    day = date_arg(args, "day")
    force = bool_arg(args, "force_refresh", False)
    wants_full_day = bool_arg(args, "full_day", False)
    provider = kind_provider(rt, spec)
    items = provider_call(lambda: provider.get_schedule(source, day, force_refresh=force))
    # Rozszerzenie spoza wersji desktop: dzisiejsza ramówka Teleman.pl zaczyna się od
    # trwającego programu; `full_day` dokleja wcześniejsze pozycje doby (`full_day.py`).
    items, earlier_fields = full_day.with_earlier(
        rt, spec.kind, source, day, items, requested=wants_full_day, force=force
    )
    # Jak `_load_schedule` na desktopie: do indeksu trafia cała ramówka (także w zakładce
    # udogodnień, przed filtrami; indeks rdzenia sam pomija tam pozycje bez udogodnień).
    add_to_search_index(rt, spec.search_kind, items)
    extra: dict[str, Any] = {}
    if spec.a11y_index:
        # `TvAccessibilityTab._apply_filters`: tylko pozycje z wybranymi udogodnieniami.
        filters = rt.settings_store.get_tv_accessibility_filters()
        shown = a11y.filter_items(items, a11y.selected_features(filters))
        extra = {
            "all_count": len(items),
            "filters": a11y.filters_json(filters),
            "message": a11y.NO_MATCHING_ITEMS if items and not shown else None,
        }
        items = shown
    return {
        "kind": spec.kind,
        "source": source_json(rt, spec, source),
        "day": day.isoformat(),
        "count": len(items),
        "items": [item_to_json(item) for item in items],
        **earlier_fields,
        **extra,
    }


@method("get_details", network=True, summary="Pełny opis pozycji ramówki.")
def get_details(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    spec = resolve_kind(args)
    item = item_from_json(args.get("item"))
    force = bool_arg(args, "force_refresh", False)
    provider = kind_provider(rt, spec)
    text = provider_call(lambda: provider.get_item_details(item, force_refresh=force))
    return {"kind": spec.kind, "text": text or ""}


# --- ulubione -------------------------------------------------------------------


def _favorites_json(rt: Runtime) -> list[dict[str, Any]]:
    out = []
    for entry in rt.favorites_store.list_entries():
        data = favorite_ref_to_json(entry)
        data["source"] = source_to_json(favorite_source(entry))
        out.append(data)
    return out


@method("favorites_list", summary="Ulubione stacje TV i radia.")
def favorites_list(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:  # noqa: ARG001
    favorites = _favorites_json(rt)
    return {"count": len(favorites), "favorites": favorites}


def _favorite_kind(spec: KindSpec) -> str:
    if spec.favorite_kind is None:
        raise BridgeError(
            UNSUPPORTED, f"Stacji z rodzaju „{spec.kind}” nie można dodawać do ulubionych."
        )
    return spec.favorite_kind


@method("favorite_add", summary="Dodaje stację TV albo radia do ulubionych.")
def favorite_add(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    spec = resolve_kind(args)
    kind = _favorite_kind(spec)
    source = source_from_json(args.get("source"))
    changed = rt.favorites_store.add_source(kind, source)  # type: ignore[arg-type]
    if changed:
        rt.listings.invalidate("favorites")
    ref = FavoriteRef(kind=kind, provider_id=str(source.provider_id), source_id=str(source.id))  # type: ignore[arg-type]
    if changed:
        _LOG.info("Dodano do ulubionych: %s/%s", ref.kind, ref.provider_id)
    return {
        "changed": changed,
        "is_favorite": True,
        # Tekst paska stanu wersji desktop (`_toggle_favorite`); null, gdy nic się nie zmieniło.
        "message": f"Dodano do ulubionych: {source.name}" if changed else None,
        "favorite": favorite_ref_to_json(rt.favorites_store.get(ref) or ref),
        "count": len(rt.favorites_store.list_entries()),
    }


@method("favorite_remove", summary="Usuwa stację z ulubionych.")
def favorite_remove(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    spec = resolve_kind(args)
    source = source_from_json(args.get("source"))
    if spec.kind == "favorites":
        # Stacja z zakładki Ulubione (jak `FavoritesTab._selected_favorite_ref`).
        ref = decode_favorite_source_id(str(source.id))
        if ref is None:
            raise BridgeError(BAD_ARGS, "Pole „id” stacji nie opisuje ulubionej stacji.")
    else:
        ref = FavoriteRef(
            kind=_favorite_kind(spec),  # type: ignore[arg-type]
            provider_id=str(source.provider_id),
            source_id=str(source.id),
        )
    changed = rt.favorites_store.remove(ref)
    if changed:
        rt.listings.invalidate("favorites")
        _LOG.info("Usunięto z ulubionych: %s/%s", ref.kind, ref.provider_id)
    return {
        "changed": changed,
        "is_favorite": False,
        "message": f"Usunięto z ulubionych: {source.name}" if changed else None,
        "favorite": favorite_ref_to_json(ref),
        "count": len(rt.favorites_store.list_entries()),
    }


# --- ustawienia -----------------------------------------------------------------


def settings_json(rt: Runtime) -> dict[str, Any]:
    a11y_filters = rt.settings_store.get_tv_accessibility_filters()
    search_filters = rt.settings_store.get_search_kind_filters()
    return {
        "tv_accessibility_filters": {k: getattr(a11y_filters, k) for k in a11y.FILTER_KEYS},
        "search_kind_filters": {k: getattr(search_filters, k) for k in search.ALL_KINDS},
    }


def _merge_flags(value: Any, keys: tuple[str, ...], name: str, current: object) -> dict[str, bool]:
    if not isinstance(value, dict):
        raise BridgeError(BAD_ARGS, f"Argument „{name}” musi być obiektem JSON.")
    unknown = sorted(set(value) - set(keys))
    if unknown:
        raise BridgeError(
            BAD_ARGS, f"Nieznane pola w „{name}”: {', '.join(unknown)}. Dozwolone: {', '.join(keys)}."
        )
    for key, flag in value.items():
        if not isinstance(flag, bool):
            raise BridgeError(BAD_ARGS, f"Pole „{key}” w „{name}” musi być wartością logiczną.")
    return {k: value.get(k, getattr(current, k)) for k in keys}


@method("get_settings", summary="Ustawienia użytkownika (filtry udogodnień i wyszukiwania).")
def get_settings(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:  # noqa: ARG001
    return settings_json(rt)


@method("set_settings", summary="Zapisuje część ustawień; pozostałe bez zmian.")
def set_settings(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    allowed = ("tv_accessibility_filters", "search_kind_filters")
    unknown = sorted(set(args) - set(allowed))
    if unknown:
        raise BridgeError(
            BAD_ARGS, f"Nieznane ustawienia: {', '.join(unknown)}. Dozwolone: {', '.join(allowed)}."
        )
    store = rt.settings_store
    # Najpierw sprawdzenie obu grup, potem zapis — błąd nie zostawia połowy zmian.
    a11y_flags = search_flags = None
    if "tv_accessibility_filters" in args:
        a11y_flags = _merge_flags(
            args["tv_accessibility_filters"],
            a11y.FILTER_KEYS,
            "tv_accessibility_filters",
            store.get_tv_accessibility_filters(),
        )
    if "search_kind_filters" in args:
        search_flags = _merge_flags(
            args["search_kind_filters"],
            search.ALL_KINDS,
            "search_kind_filters",
            store.get_search_kind_filters(),
        )
    if a11y_flags is not None:
        store.set_tv_accessibility_filters(TvAccessibilityFilters(**a11y_flags))
    if search_flags is not None:
        store.set_search_kind_filters(SearchKindFilters(**search_flags))
    return settings_json(rt)


# --- utrzymanie -----------------------------------------------------------------


@method("update_providers", network=True, summary="Pobiera i ładuje nowe paczki dostawców.")
def update_providers(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:
    force = bool_arg(args, "force_check", True)
    with rt.update_lock:
        result = rt.providers.update_and_reload(force_check=force)
        if result.updated:
            # Nowe paczki: listy i indeks udogodnień trzeba policzyć od nowa (desktop odświeża
            # wtedy wszystkie zakładki i liczy indeks od nowa). Bez nowych paczek dane się nie
            # zmieniają, więc gotowe listy i indeks zostają: aplikacja nie analizuje udogodnień
            # drugi raz po każdym sprawdzeniu przy starcie.
            rt.listings.invalidate()
            rt.a11y.invalidate()
    _LOG.info("update_providers: %s", result.message)
    for kind, message in rt.providers.last_load_errors.items():
        _LOG.warning("Błąd ładowania paczki %s: %s", kind, message)
    return {
        "message": result.message,
        "changed": bool(result.updated),
        "updated": [{"kind": u.kind, "version": u.version} for u in result.updated],
        # Komunikat dla użytkownika (ekran „Aktualizuj dostawców”); surowy tekst wyjątku
        # jest w logu (wyżej) i w `providers_status` (`load_error`, diagnostyka).
        "load_errors": {
            kind: pack_load_message(message) for kind, message in rt.providers.last_load_errors.items()
        },
        "status": rt.providers_status(),
    }


@method("providers_status", summary="Wersje paczek dostawców i błędy ładowania.")
def providers_status(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:  # noqa: ARG001
    return rt.providers_status()


@method("clear_cache", summary="Czyści cache i lokalny indeks wyszukiwania.")
def clear_cache(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:  # noqa: ARG001
    # Jak `MainFrame._on_clear_cache`.
    rt.cache.clear()
    rt.search_index.clear()
    rt.listings.invalidate()
    rt.a11y.invalidate()
    _LOG.info("Wyczyszczono cache i indeks wyszukiwania.")
    return {"message": "Wyczyszczono cache."}


@method("log_path", summary="Plik logu bieżącego uruchomienia i lista plików logów.")
def log_path(rt: Runtime, args: dict[str, Any]) -> dict[str, Any]:  # noqa: ARG001
    current = current_log_file()
    files = []
    for path in list_log_files(rt.paths.log_dir):
        try:
            size = path.stat().st_size
        except OSError:
            continue
        files.append({"name": path.name, "path": str(path), "size_bytes": size})
    return {
        "log_file": str(current) if current else None,
        "log_dir": str(rt.paths.log_dir),
        "keep_files": LOG_KEEP_FILES,
        "files": files,
    }


def kinds_json() -> list[dict[str, Any]]:
    return [spec.to_json() for spec in KINDS.values()]
