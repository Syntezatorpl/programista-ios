"""Zakładka „Programy TV z udogodnieniami”: filtry AD/JM/N i indeks udogodnień.

Wzór: `TvAccessibilityTab` w `src/tvguide_app/gui/schedule_tabs.py`.

- Filtry są w `settings.json` (`SettingsStore`); puste zaznaczenie znaczy „wszystkie”
  (`_current_a11y_features`, `_apply_filters`).
- Ramówka pokazuje tylko pozycje z wybranymi udogodnieniami; pozycje bez
  udogodnień odpadają zawsze.
- Indeks udogodnień (`_compute_a11y_pair_features`) przechodzi po wszystkich
  parach stacja×dzień i zapamiętuje zbiór udogodnień każdej pary. Najpierw
  rozgrzewa cache w 4 wątkach (jedna przykładowa stacja dostawcy na każdy dzień),
  potem czyta pary po kolei. Dni spoza listy dostawcy dają pusty zbiór, a błąd
  dostawcy — wynik „nieznany” (`None`), i taka para jest pokazywana.
- Listy stacji i dni (`_nav_root_sources`, `_nav_root_days`,
  `_nav_child_days_for_source`, `_nav_child_sources_for_day`) zostawiają tylko
  pary pasujące do filtrów albo nieznane.

Indeks liczy zadanie w tle (`jobs.py`): `a11y_index_start`, `a11y_index_status`,
`a11y_index_cancel`. Jak na desktopie, rozpoczęcie analizy unieważnia poprzedni
indeks, a listy rodzaju `tv_accessibility` są dostępne dopiero po jej zakończeniu.
"""

from __future__ import annotations

import logging
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from datetime import date
from typing import Any

from tvguide_app.core.models import AccessibilityFeature, ScheduleItem, Source
from tvguide_app.core.providers.base import ScheduleProvider
from tvguide_app.core.settings import TvAccessibilityFilters

from programista_bridge import clock, past_days
from programista_bridge.codec import bool_arg, source_to_json, str_arg
from programista_bridge.errors import A11Y_INDEX_NOT_READY, BAD_ARGS, BridgeError
from programista_bridge.jobs import MAX_WAIT_MS, RUNNING, Job
from programista_bridge.registry import method

_LOG = logging.getLogger("programista.bridge")

ALL_FEATURES: tuple[AccessibilityFeature, ...] = ("AD", "JM", "N")
WARM_UP_WORKERS = 4  # jak `ThreadPoolExecutor(max_workers=4)` na desktopie
JOB_KIND = "a11y_index"

# Teksty: pasek stanu desktopu („Analizowanie udogodnień…”, „Gotowe.”) i komunikat
# listy (`_apply_filters`). Tekst anulowania nie ma odpowiednika na desktopie.
MESSAGES = {
    "running": "Analizowanie udogodnień…",
    "done": "Gotowe.",
    "cancelled": "Przerwano analizowanie udogodnień.",
}
NO_MATCHING_ITEMS = "Brak programów spełniających wybrane udogodnienia."

PairKey = tuple[str, str, date]


def pair_key(source: Source, day: date) -> PairKey:
    return (str(source.provider_id), str(source.id), day)


# --- filtry ---------------------------------------------------------------------


def selected_features(filters: TvAccessibilityFilters) -> frozenset[AccessibilityFeature]:
    """Wybrane udogodnienia; żadne zaznaczone = wszystkie (`_current_a11y_features`)."""
    selected: set[AccessibilityFeature] = set()
    if filters.ad:
        selected.add("AD")
    if filters.jm:
        selected.add("JM")
    if filters.n:
        selected.add("N")
    return frozenset(selected or ALL_FEATURES)


def filter_items(
    items: list[ScheduleItem], selected: frozenset[AccessibilityFeature]
) -> list[ScheduleItem]:
    """Pozycje z co najmniej jednym wybranym udogodnieniem (`_apply_filters`)."""
    return [it for it in items if it.accessibility and any(f in selected for f in it.accessibility)]


def filters_json(filters: TvAccessibilityFilters) -> dict[str, Any]:
    selected = selected_features(filters)
    return {
        "ad": filters.ad,
        "jm": filters.jm,
        "n": filters.n,
        # Udogodnienia faktycznie użyte do filtrowania, w stałej kolejności.
        "features": [f for f in ALL_FEATURES if f in selected],
    }


# --- indeks ---------------------------------------------------------------------


@dataclass
class A11yIndex:
    job_id: str
    today: date
    sources: list[Source]
    days: list[date]
    # None = nieznane (błąd dostawcy); para nieobecna w słowniku też jest nieznana.
    pairs: dict[PairKey, frozenset[AccessibilityFeature] | None]
    elapsed_ms: int = 0
    # Krok 28: ten sam indeks z minionymi dniami (`past_index`), liczony raz, na prośbę.
    past: A11yIndex | None = field(default=None, repr=False)

    def matches(self, source: Source, day: date, selected: frozenset[AccessibilityFeature]) -> bool:
        """`_pair_matches`: nieznana para jest pokazywana."""
        feats = self.pairs.get(pair_key(source, day))
        if feats is None:
            return True
        return bool(feats & selected)

    def root_sources(self, selected: frozenset[AccessibilityFeature]) -> list[Source]:
        return [s for s in self.sources if any(self.matches(s, d, selected) for d in self.days)]

    def root_days(self, selected: frozenset[AccessibilityFeature]) -> list[date]:
        return [d for d in self.days if any(self.matches(s, d, selected) for s in self.sources)]

    def days_for_source(self, source: Source, selected: frozenset[AccessibilityFeature]) -> list[date]:
        return [d for d in self.days if self.matches(source, d, selected)]

    def sources_for_day(self, day: date, selected: frozenset[AccessibilityFeature]) -> list[Source]:
        return [s for s in self.sources if self.matches(s, day, selected)]

    def summary(self) -> dict[str, Any]:
        values = list(self.pairs.values())
        return {
            "sources": len(self.sources),
            "days": len(self.days),
            "pairs": len(values),
            "pairs_with_features": sum(1 for v in values if v),
            "pairs_without_features": sum(1 for v in values if v is not None and not v),
            "pairs_unknown": sum(1 for v in values if v is None),
        }


@dataclass
class A11yState:
    """Stan analizy jednego środowiska: bieżące zadanie i gotowy indeks."""

    lock: threading.Lock = field(default_factory=threading.Lock)
    job: Job | None = None
    index: A11yIndex | None = None
    # Krok 28: liczenie minionych dni indeksu — jedno naraz (`past_index`).
    past_lock: threading.Lock = field(default_factory=threading.Lock)

    def invalidate(self) -> None:
        """Po `update_providers` i `clear_cache` (desktop wtedy liczy indeks od nowa)."""
        with self.lock:
            job, self.job, self.index = self.job, None, None
        if job is not None:
            job.request_cancel()


def compute_pair_features(
    provider: ScheduleProvider,
    sources: list[Source],
    days: list[date],
    job: Job,
    *,
    workers: int = WARM_UP_WORKERS,
) -> dict[PairKey, frozenset[AccessibilityFeature] | None]:
    """`TvAccessibilityTab._compute_a11y_pair_features` z postępem i anulowaniem."""
    sources_by_provider: dict[str, list[Source]] = {}
    for src in sources:
        sources_by_provider.setdefault(str(src.provider_id), []).append(src)

    list_days_for_provider = getattr(provider, "list_days_for_provider", None)
    allowed_days_by_provider: dict[str, set[date] | None] = {}
    for pid in sources_by_provider:
        job.check_cancelled()
        if callable(list_days_for_provider):
            try:
                allowed_days_by_provider[pid] = set(list_days_for_provider(pid, force_refresh=False))
            except Exception as e:  # noqa: BLE001 - jak na desktopie: brak listy = wszystkie dni
                _LOG.warning("list_days_for_provider(%s): %s: %s", pid, type(e).__name__, e)
                allowed_days_by_provider[pid] = None
        else:
            allowed_days_by_provider[pid] = None

    # Rozgrzanie cache: jedna stacja każdego dostawcy na każdy jego dzień (zwykle jedno
    # zapytanie zwraca cały dzień dostawcy, więc kolejne stacje czytają już z cache).
    warm_tasks: list[tuple[Source, date]] = []
    for pid, srcs in sources_by_provider.items():
        if not srcs:
            continue
        sample = srcs[0]
        allowed = allowed_days_by_provider.get(pid)
        warm_days = sorted(allowed) if allowed else list(days)
        warm_tasks.extend((sample, d) for d in warm_days)

    job.set_phase("warm_up", total=len(warm_tasks) + len(sources) * len(days))

    def warm_up(sample_source: Source, day: date) -> None:
        if job.cancelled():
            return
        try:
            provider.get_schedule(sample_source, day, force_refresh=False)
        except Exception:  # noqa: BLE001 - jak na desktopie: rozgrzewanie nie zgłasza błędów
            pass
        finally:
            job.advance()

    with ThreadPoolExecutor(max_workers=workers, thread_name_prefix="programista-rozgrzewanie") as ex:
        futures = [ex.submit(warm_up, src, d) for src, d in warm_tasks]
        for f in futures:
            f.result()
    job.check_cancelled()

    job.set_phase("pairs")
    out: dict[PairKey, frozenset[AccessibilityFeature] | None] = {}
    for src in sources:
        pid = str(src.provider_id)
        allowed = allowed_days_by_provider.get(pid)
        for d in days:
            job.check_cancelled()
            key = pair_key(src, d)
            if allowed is not None and d not in allowed:
                out[key] = frozenset()
                job.advance()
                continue
            try:
                items = provider.get_schedule(src, d, force_refresh=False)
            except Exception:  # noqa: BLE001 - błąd dostawcy = para nieznana (pokazywana)
                out[key] = None
                job.advance()
                continue
            features: set[AccessibilityFeature] = set()
            for it in items:
                if it.accessibility:
                    features.update(it.accessibility)
            out[key] = frozenset(features)
            job.advance()
    return out


# --- minione dni (krok 28) -------------------------------------------------------


def _past_days_by_provider(index: A11yIndex) -> dict[str, list[date]]:
    """Minione dni spoza indeksu, które most dokłada dostawcom stacji indeksu (`past_days.py`)."""
    out: dict[str, list[date]] = {}
    known = set(index.days)
    for pid in sorted({str(s.provider_id) for s in index.sources}):
        days = [d for d in past_days.extension_days("tv_accessibility", pid, index.today) if d not in known]
        if days:
            out[pid] = days
    return out


def has_past_candidates(index: A11yIndex, source: Source | None = None) -> bool:
    """Czy prośba o minione dni może coś dołożyć (przycisk „Pokaż wcześniejsze dni”).

    Bez liczenia: ile minionych dni ma pasujące udogodnienia, wiadomo dopiero po `past_index`.
    """
    if index.past is not None:
        days = set(index.past.days) - set(index.days)
        if source is None:
            return bool(days)
        return any(index.past.pairs.get(pair_key(source, d)) != frozenset() for d in days)
    candidates = _past_days_by_provider(index)
    if source is None:
        return bool(candidates)
    return str(source.provider_id) in candidates


def compute_past_pairs(
    provider: ScheduleProvider,
    index: A11yIndex,
    *,
    workers: int = WARM_UP_WORKERS,
) -> tuple[list[date], dict[PairKey, frozenset[AccessibilityFeature] | None]]:
    """Pary stacja×dzień dla minionych dni — jak `compute_pair_features`: rozgrzanie cache
    w 4 wątkach (pierwsza stacja dostawcy na każdy dzień), potem odczyt par. Stacje
    dostawców bez minionych dni dostają w tych dniach pusty zbiór."""
    by_provider = _past_days_by_provider(index)
    new_days = sorted({d for days in by_provider.values() for d in days})
    sources_by_provider: dict[str, list[Source]] = {}
    for src in index.sources:
        sources_by_provider.setdefault(str(src.provider_id), []).append(src)

    warm_tasks = [
        (sources_by_provider[pid][0], d) for pid, days in by_provider.items() if sources_by_provider.get(pid) for d in days
    ]

    def warm_up(sample: Source, day: date) -> None:
        try:
            provider.get_schedule(sample, day, force_refresh=False)
        except Exception:  # noqa: BLE001 - jak w analizie: rozgrzewanie nie zgłasza błędów
            pass

    with ThreadPoolExecutor(max_workers=workers, thread_name_prefix="programista-minione-dni") as ex:
        for f in [ex.submit(warm_up, src, d) for src, d in warm_tasks]:
            f.result()

    pairs: dict[PairKey, frozenset[AccessibilityFeature] | None] = {}
    for src in index.sources:
        own = set(by_provider.get(str(src.provider_id), []))
        for d in new_days:
            key = pair_key(src, d)
            if d not in own:
                pairs[key] = frozenset()
                continue
            try:
                items = provider.get_schedule(src, d, force_refresh=False)
            except Exception:  # noqa: BLE001 - błąd dostawcy = para nieznana (pokazywana)
                pairs[key] = None
                continue
            features: set[AccessibilityFeature] = set()
            for it in items:
                if it.accessibility:
                    features.update(it.accessibility)
            pairs[key] = frozenset(features)
    return new_days, pairs


def past_index(rt: Any, index: A11yIndex) -> A11yIndex:
    """Indeks z minionymi dniami (krok 28), liczony przy pierwszej prośbie i zapamiętany przy
    indeksie — nowa analiza (nowy indeks) liczy je od nowa. Trwa kilka sekund (most pobiera
    po jednej stronie TVP na dzień), więc aplikacja ogłasza start i wynik (zasada 5)."""
    from programista_bridge import methods  # cykl importów: methods importuje ten moduł

    state: A11yState = rt.a11y
    with state.past_lock:
        if index.past is not None:
            return index.past
        started = time.monotonic()
        provider = methods.kind_provider(rt, methods.KINDS["tv_accessibility"])
        new_days, pairs = compute_past_pairs(provider, index)
        elapsed = round((time.monotonic() - started) * 1000)
        index.past = A11yIndex(
            job_id=index.job_id,
            today=index.today,
            sources=list(index.sources),
            days=sorted(set(index.days) | set(new_days)),
            pairs={**index.pairs, **pairs},
            elapsed_ms=index.elapsed_ms + elapsed,
        )
        _LOG.info("Udogodnienia, minione dni: %d dni, %d par w %d ms", len(new_days), len(pairs), elapsed)
        return index.past


def ready_index(rt: Any, today: date) -> A11yIndex:
    """Gotowy indeks z dzisiejszą datą albo błąd `a11y_index_not_ready`."""
    state: A11yState = rt.a11y
    with state.lock:
        index, job = state.index, state.job
    if index is not None and index.today == today:
        return index
    if job is not None and job.state == RUNNING:
        message = "Trwa analizowanie udogodnień. Listy będą dostępne po jego zakończeniu."
    else:
        message = "Udogodnienia nie zostały jeszcze przeanalizowane. Najpierw uruchom analizę."
    raise BridgeError(A11Y_INDEX_NOT_READY, message)


def _status(rt: Any, job: Job) -> dict[str, Any]:
    data = job.snapshot()
    state: A11yState = rt.a11y
    with state.lock:
        current = state.job is job
        index = state.index if current else None
    data["current"] = current
    data["filters"] = filters_json(rt.settings_store.get_tv_accessibility_filters())
    data["ready"] = index is not None and index.job_id == job.id and index.today == clock.today()
    return data


# --- metody ---------------------------------------------------------------------


@method(
    "a11y_index_start",
    network=True,
    summary="Rozpoczyna analizę udogodnień (zadanie w tle); zwraca identyfikator zadania.",
)
def a11y_index_start(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    from programista_bridge import methods  # cykl importów: methods importuje ten moduł

    force = bool_arg(args, "force_refresh", False)
    rebuild = bool_arg(args, "rebuild", False)
    today = clock.today()
    state: A11yState = rt.a11y
    spec = methods.KINDS["tv_accessibility"]

    with state.lock:
        job = state.job
        reusable = not (force or rebuild) and job is not None and (
            job.state == RUNNING or (state.index is not None and state.index.today == today)
        )
        if not reusable:
            old_job = job
            new_job = _start_job(rt, state, force=force, today=today, spec=spec, methods=methods)
    if reusable:
        assert job is not None
        return _status(rt, job)
    if old_job is not None and old_job.state == RUNNING:
        old_job.request_cancel()
    _LOG.info("Analiza udogodnień: zadanie %s (force_refresh=%s)", new_job.id, force)
    try:
        return _status(rt, new_job)  # stan w chwili założenia: faza `start`, postęp 0
    finally:
        new_job.launch()


def _start_job(rt: Any, state: A11yState, *, force: bool, today: date, spec: Any, methods: Any) -> Job:
    """Zakłada zadanie analizy; wołane pod `state.lock`."""
    state.index = None  # jak `_start_a11y_index_build`: nawigacja pusta do końca analizy

    holder: dict[str, A11yIndex] = {}

    def work(job: Job) -> dict[str, Any]:
        started = time.monotonic()
        job.set_phase("lists")
        # Jak `refresh_all`: stacje i dni rodzaju, z `force_refresh` przekazanym dalej.
        sources = methods.fetch_sources(rt, spec, force=force, today=today)
        job.check_cancelled()
        days = methods.fetch_days(rt, spec, force=force, today=today)
        job.check_cancelled()
        provider = methods.kind_provider(rt, spec)
        pairs = compute_pair_features(provider, sources, days, job)
        index = A11yIndex(
            job_id=job.id,
            today=today,
            sources=list(sources),
            days=list(days),
            pairs=pairs,
            elapsed_ms=round((time.monotonic() - started) * 1000),
        )
        holder["index"] = index
        return index.summary()

    def on_done(job: Job, _result: dict[str, Any]) -> None:
        with state.lock:
            if state.job is job:
                state.index = holder["index"]

    new_job = rt.jobs.start(JOB_KIND, work, messages=MESSAGES, on_done=on_done, launch=False)
    state.job = new_job
    return new_job


def _wait_ms(args: dict[str, Any]) -> int:
    value = args.get("wait_ms", 0)
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise BridgeError(BAD_ARGS, "Argument „wait_ms” musi być nieujemną liczbą całkowitą.")
    return min(value, MAX_WAIT_MS)


@method(
    "a11y_index_status",
    summary="Stan analizy udogodnień; z wait_ms czeka na jej koniec (najwyżej 5 s).",
)
def a11y_index_status(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    job_id = str_arg(args, "job_id", required=False)
    wait_ms = _wait_ms(args)
    state: A11yState = rt.a11y
    if job_id is None:
        with state.lock:
            job = state.job
        if job is None:
            return {
                "job_id": None,
                "state": "none",
                "ready": False,
                "current": False,
                "filters": filters_json(rt.settings_store.get_tv_accessibility_filters()),
                "message": "Udogodnienia nie zostały jeszcze przeanalizowane.",
            }
    else:
        job = rt.jobs.get(job_id)
    if wait_ms:
        job.wait(wait_ms / 1000)
    return _status(rt, job)


@method("a11y_index_cancel", summary="Anuluje analizę udogodnień.")
def a11y_index_cancel(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    job = rt.jobs.get(str_arg(args, "job_id"))
    job.request_cancel()
    state: A11yState = rt.a11y
    with state.lock:
        if state.job is job and job.state == RUNNING:
            state.index = None
    return _status(rt, job)


def index_json(index: A11yIndex) -> dict[str, Any]:
    """Opis indeksu dołączany do list rodzaju `tv_accessibility`."""
    return {"job_id": index.job_id, "today": index.today.isoformat(), **index.summary()}


def source_list_json(sources: list[Source]) -> list[dict[str, Any]]:
    return [source_to_json(s) for s in sources]
