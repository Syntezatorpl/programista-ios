"""Zakładka „Programy TV z udogodnieniami”: filtry, indeks udogodnień, zadanie w tle (krok 4).

Wzór: `TvAccessibilityTab` w `gui/schedule_tabs.py`. Dane z atrapy paczki
`tv_accessibility` (`A11Y_MODULE` w `fakes.py`): dwóch dostawców o różnych dniach.

Przesunięcie dnia względem dziś → udogodnienia w parze:

- TVP 1 (tvp): 0 → N, JM; 1 → AD, N; 2 → brak; 3 → spoza dni dostawcy;
- TVP 2 (tvp): 0 → AD; 1 → brak; 2 → N; 3 → spoza dni dostawcy;
- Polsat (polsat): 0 → spoza dni dostawcy; 1 → JM; 2 → brak; 3 → N.
"""

from __future__ import annotations

import sys
import threading
from datetime import date, timedelta

import pytest

from programista_bridge import a11y, bridge, clock
from tests_ios.conftest import error, ok
from tests_ios.fakes import A11Y_MODULE, FakeRelease

TODAY = date.today()
SCHEDULE_METHODS = ("list_sources", "list_days", "days_for_source", "sources_for_day")


def iso(offset: int) -> str:
    return (TODAY + timedelta(days=offset)).isoformat()


def module():
    return sys.modules["fakepack_a11y.entry"]


def src(sid: str) -> dict:
    names = {"tvp1": ("tvp", "TVP 1"), "tvp2": ("tvp", "TVP 2"), "polsat": ("polsat", "Polsat")}
    pid, name = names[sid]
    return {"provider_id": pid, "id": sid, "name": name}


@pytest.fixture
def a11y_pack(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", a11y_module=A11Y_MODULE).install(monkeypatch)
    ok("update_providers")
    mod = module()
    for counter in mod.CALLS:
        mod.CALLS[counter] = 0
    mod.SCHEDULE_THREADS.clear()
    mod.FAIL.clear()
    mod.GATE["event"] = None
    mod.GATE["started"].clear()
    yield mod
    if mod.GATE["event"] is not None:
        mod.GATE["event"].set()


def build_index(**args) -> dict:
    started = ok("a11y_index_start", args)
    status = ok("a11y_index_status", {"job_id": started["job_id"], "wait_ms": 5000})
    assert status["state"] == "done", status
    return status


def set_filters(**flags) -> None:
    ok("set_settings", {"tv_accessibility_filters": {"ad": False, "jm": False, "n": False, **flags}})


def names(result: dict) -> list[str]:
    return [s["name"] for s in result["sources"]]


# --- indeks i listy -------------------------------------------------------------


@pytest.mark.parametrize("method", SCHEDULE_METHODS)
def test_lists_need_index(a11y_pack, method):
    err = error(method, {"kind": "tv_accessibility", "source": src("tvp1"), "day": iso(0)})
    assert err["code"] == "a11y_index_not_ready"
    assert err["message"] == "Udogodnienia nie zostały jeszcze przeanalizowane. Najpierw uruchom analizę."


def test_index_job_reports_progress_and_summary(a11y_pack):
    started = ok("a11y_index_start")
    assert started["job_id"] == "a11y_index-1"
    assert started["kind"] == "a11y_index"
    assert started["current"] is True
    # Odpowiedź startu opisuje zadanie w chwili założenia, niezależnie od tempa wątku.
    assert (started["state"], started["phase"], started["done"], started["total"]) == ("running", "start", 0, 0)
    status = ok("a11y_index_status", {"job_id": started["job_id"], "wait_ms": 5000})
    # Rozgrzewanie: stacja przykładowa każdego dostawcy na każdy jego dzień (3 + 3),
    # potem wszystkie pary stacja×dzień (3 stacje × 4 dni).
    assert (status["state"], status["phase"], status["done"], status["total"]) == ("done", "done", 18, 18)
    assert status["percent"] == 100
    assert status["ready"] is True
    assert status["message"] == "Gotowe."
    assert status["error"] is None
    assert status["result"] == {
        "sources": 3,
        "days": 4,
        "pairs": 12,
        "pairs_with_features": 6,
        "pairs_without_features": 6,
        "pairs_unknown": 0,
    }
    assert isinstance(status["elapsed_ms"], int)


def test_all_filters_show_pairs_with_any_feature(a11y_pack):
    build_index()
    sources = ok("list_sources", {"kind": "tv_accessibility"})
    assert names(sources) == ["Polsat", "TVP 1", "TVP 2"]
    assert sources["sources"][0] == {"provider_id": "polsat", "id": "polsat", "name": "Polsat", "is_favorite": False}
    assert sources["a11y_index"]["job_id"] == "a11y_index-1"
    assert sources["filters"] == {"ad": True, "jm": True, "n": True, "features": ["AD", "JM", "N"]}
    days = ok("list_days", {"kind": "tv_accessibility"})
    assert days["days"] == [iso(0), iso(1), iso(2), iso(3)]
    assert days["today"] == TODAY.isoformat()
    assert ok("days_for_source", {"kind": "tv_accessibility", "source": src("tvp1")})["days"] == [iso(0), iso(1)]
    assert ok("days_for_source", {"kind": "tv_accessibility", "source": src("polsat")})["days"] == [iso(1), iso(3)]
    by_day = ok("sources_for_day", {"kind": "tv_accessibility", "day": iso(2)})
    assert names(by_day) == ["TVP 2"]
    assert by_day["day_listed"] is True


def test_single_filter_hides_sources_and_days(a11y_pack):
    build_index()
    set_filters(ad=True)
    assert names(ok("list_sources", {"kind": "tv_accessibility"})) == ["TVP 1", "TVP 2"]
    assert ok("list_days", {"kind": "tv_accessibility"})["days"] == [iso(0), iso(1)]
    assert ok("days_for_source", {"kind": "tv_accessibility", "source": src("tvp1")})["days"] == [iso(1)]
    assert ok("days_for_source", {"kind": "tv_accessibility", "source": src("polsat")})["days"] == []
    assert names(ok("sources_for_day", {"kind": "tv_accessibility", "day": iso(0)})) == ["TVP 2"]
    set_filters(jm=True)
    assert names(ok("list_sources", {"kind": "tv_accessibility"})) == ["Polsat", "TVP 1"]
    assert ok("list_days", {"kind": "tv_accessibility"})["filters"]["features"] == ["JM"]


def test_no_filter_selected_means_all(a11y_pack):
    build_index()
    set_filters()
    result = ok("list_sources", {"kind": "tv_accessibility"})
    assert names(result) == ["Polsat", "TVP 1", "TVP 2"]
    assert result["filters"] == {"ad": False, "jm": False, "n": False, "features": ["AD", "JM", "N"]}


def test_provider_error_makes_pair_unknown_and_shown(a11y_pack):
    a11y_pack.FAIL.add(("tvp2", 1))
    status = build_index()
    assert status["result"]["pairs_unknown"] == 1
    set_filters(ad=True)
    # TVP 2 w dniu 1 nie ma udogodnień, ale błąd dostawcy = „nieznane” → pokazane.
    assert ok("days_for_source", {"kind": "tv_accessibility", "source": src("tvp2")})["days"] == [iso(0), iso(1)]


def test_days_outside_provider_list_have_no_features(a11y_pack):
    build_index()
    index = bridge._runtime.a11y.index
    assert index.pairs[("polsat", "polsat", TODAY)] == frozenset()
    assert index.pairs[("tvp", "tvp1", TODAY + timedelta(days=3))] == frozenset()
    assert index.pairs[("tvp", "tvp1", TODAY)] == frozenset({"N", "JM"})


def test_failing_provider_day_list_means_all_days(a11y_pack, monkeypatch):
    provider = bridge._runtime.tv_accessibility_provider

    def broken(provider_id, *, force_refresh=False):  # noqa: ARG001
        raise RuntimeError("brak listy dni")

    monkeypatch.setattr(provider, "list_days_for_provider", broken)
    build_index()
    index = bridge._runtime.a11y.index
    # Bez listy dni dostawcy każda para jest sprawdzana (Polsat w dniu 0: brak programów).
    assert index.pairs[("polsat", "polsat", TODAY)] == frozenset()
    assert index.pairs[("tvp", "tvp1", TODAY + timedelta(days=3))] == frozenset()
    assert a11y_pack.CALLS["get_schedule"] > 9


def test_warm_up_uses_four_threads_and_schedule_cache(a11y_pack):
    build_index()
    threads = {t for t in a11y_pack.SCHEDULE_THREADS if t.startswith("programista-rozgrzewanie")}
    assert 1 <= len(threads) <= a11y.WARM_UP_WORKERS == 4
    # Rozgrzanie: 6 zapytań (stacje przykładowe), potem tylko TVP 2 w dniach 0–2;
    # pozostałe pary czytają cache ramówek (24 h).
    assert a11y_pack.CALLS["get_schedule"] == 9
    calls = a11y_pack.CALLS["get_schedule"]
    build_index(rebuild=True)
    assert a11y_pack.CALLS["get_schedule"] == calls  # ciepły cache: bez zapytań do dostawcy


def test_start_reuses_ready_or_running_job(a11y_pack):
    first = build_index()
    again = ok("a11y_index_start")
    assert again["job_id"] == first["job_id"]
    assert again["state"] == "done"
    rebuilt = build_index(rebuild=True)
    assert rebuilt["job_id"] == "a11y_index-2"
    forced = build_index(force_refresh=True)
    assert forced["job_id"] == "a11y_index-3"
    # Stare zadanie nie jest już bieżące.
    assert ok("a11y_index_status", {"job_id": first["job_id"]})["current"] is False


def test_force_refresh_passes_to_lists_only(a11y_pack, monkeypatch):
    seen = []
    provider = bridge._runtime.tv_accessibility_provider
    original_list_sources = provider.list_sources
    original_get_schedule = provider.get_schedule

    def spy_sources(*, force_refresh=False):
        seen.append(("list_sources", force_refresh))
        return original_list_sources(force_refresh=force_refresh)

    def spy_schedule(source, day, *, force_refresh=False):
        seen.append(("get_schedule", force_refresh))
        return original_get_schedule(source, day, force_refresh=force_refresh)

    monkeypatch.setattr(provider, "list_sources", spy_sources)
    monkeypatch.setattr(provider, "get_schedule", spy_schedule)
    build_index(force_refresh=True)
    assert ("list_sources", True) in seen
    # Jak na desktopie: pary zawsze z cache (`force_refresh=False`).
    assert {f for name, f in seen if name == "get_schedule"} == {False}


def test_cancel_running_job(a11y_pack):
    gate = threading.Event()
    a11y_pack.GATE["event"] = gate
    started = ok("a11y_index_start")
    assert a11y_pack.GATE["started"].wait(5)
    running = ok("a11y_index_status", {"job_id": started["job_id"]})
    assert running["state"] == "running"
    assert running["message"] == "Analizowanie udogodnień…"
    assert running["phase"] == "warm_up"
    assert running["total"] == 18
    # Listy niedostępne w trakcie analizy, z innym komunikatem.
    err = error("list_sources", {"kind": "tv_accessibility"})
    assert err["code"] == "a11y_index_not_ready"
    assert err["message"].startswith("Trwa analizowanie udogodnień.")
    cancelling = ok("a11y_index_cancel", {"job_id": started["job_id"]})
    assert cancelling["cancel_requested"] is True
    gate.set()  # trwające zapytania kończą się normalnie, kolejne już nie startują
    final = ok("a11y_index_status", {"job_id": started["job_id"], "wait_ms": 5000})
    assert final["state"] == "cancelled"
    assert final["message"] == "Przerwano analizowanie udogodnień."
    assert final["ready"] is False
    assert final["done"] < final["total"]
    assert error("list_sources", {"kind": "tv_accessibility"})["code"] == "a11y_index_not_ready"
    # Po anulowaniu można zacząć od nowa.
    assert build_index()["job_id"] == "a11y_index-2"


def test_new_start_cancels_running_job(a11y_pack):
    gate = threading.Event()
    a11y_pack.GATE["event"] = gate
    first = ok("a11y_index_start")
    assert a11y_pack.GATE["started"].wait(5)
    second = ok("a11y_index_start", {"rebuild": True})
    assert second["job_id"] != first["job_id"]
    gate.set()
    assert ok("a11y_index_status", {"job_id": first["job_id"], "wait_ms": 5000})["state"] == "cancelled"
    assert ok("a11y_index_status", {"job_id": second["job_id"], "wait_ms": 5000})["state"] == "done"
    assert ok("list_sources", {"kind": "tv_accessibility"})["a11y_index"]["job_id"] == second["job_id"]


def test_status_wait_returns_early_when_running(a11y_pack):
    gate = threading.Event()
    a11y_pack.GATE["event"] = gate
    started = ok("a11y_index_start")
    status = ok("a11y_index_status", {"job_id": started["job_id"], "wait_ms": 50})
    assert status["state"] == "running"
    gate.set()


def test_status_without_job(a11y_pack):
    status = ok("a11y_index_status")
    assert status["state"] == "none"
    assert status["job_id"] is None
    assert status["ready"] is False
    build_index()
    assert ok("a11y_index_status")["state"] == "done"


@pytest.mark.parametrize("wait_ms", [-1, "5", 1.5, True])
def test_status_rejects_bad_wait(a11y_pack, wait_ms):
    assert error("a11y_index_status", {"wait_ms": wait_ms})["code"] == "bad_args"


def test_unknown_job(a11y_pack):
    err = error("a11y_index_status", {"job_id": "a11y_index-99"})
    assert err["code"] == "job_not_found"
    assert error("a11y_index_cancel", {"job_id": "x"})["code"] == "job_not_found"
    assert error("a11y_index_cancel", {})["code"] == "bad_args"


def test_failed_job_reports_error(a11y_pack, monkeypatch):
    def broken(*, force_refresh=False):  # noqa: ARG001
        raise RuntimeError("Serwis TVP zmienił układ strony.")

    monkeypatch.setattr(bridge._runtime.tv_accessibility_provider, "list_sources", broken)
    started = ok("a11y_index_start")
    status = ok("a11y_index_status", {"job_id": started["job_id"], "wait_ms": 5000})
    assert status["state"] == "failed"
    assert status["error"] == {"code": "provider", "message": "Serwis TVP zmienił układ strony.", "type": "RuntimeError"}
    assert status["message"] == "Serwis TVP zmienił układ strony."
    assert error("list_sources", {"kind": "tv_accessibility"})["code"] == "a11y_index_not_ready"


def test_index_is_valid_only_for_its_day(a11y_pack, monkeypatch):
    build_index()
    monkeypatch.setattr(clock, "today", lambda: TODAY + timedelta(days=1))
    assert error("list_sources", {"kind": "tv_accessibility"})["code"] == "a11y_index_not_ready"
    # Nowy dzień: start liczy indeks od nowa zamiast zwracać wczorajszy.
    assert ok("a11y_index_start")["job_id"] == "a11y_index-2"


def test_new_packs_and_clear_cache_invalidate_index(a11y_pack, tmp_path, monkeypatch):
    build_index()
    ok("clear_cache")
    assert error("list_days", {"kind": "tv_accessibility"})["code"] == "a11y_index_not_ready"
    build_index(rebuild=True)
    # Nowe wydanie paczek: desktop liczy indeks od nowa, most go unieważnia.
    FakeRelease(tmp_path / "release-2", a11y_module=A11Y_MODULE, version="9.9.2").install(monkeypatch)
    assert ok("update_providers")["changed"] is True
    assert error("list_days", {"kind": "tv_accessibility"})["code"] == "a11y_index_not_ready"


def test_update_without_new_packs_keeps_index(a11y_pack):
    # Krok 11 (wersja 4): sprawdzenie dostawców bez nowych paczek (np. przy każdym starcie
    # aplikacji) nie unieważnia gotowego indeksu — aplikacja nie analizuje drugi raz.
    built = build_index()
    days = ok("list_days", {"kind": "tv_accessibility"})["days"]
    result = ok("update_providers")
    assert result["changed"] is False
    assert result["message"] == "Dostawcy są aktualni."
    assert ok("list_days", {"kind": "tv_accessibility"})["days"] == days
    status = ok("a11y_index_status")
    assert status["ready"] is True
    assert status["job_id"] == built["job_id"]


def test_reinit_cancels_running_job(a11y_pack, app_dirs):
    gate = threading.Event()
    a11y_pack.GATE["event"] = gate
    started = ok("a11y_index_start")
    assert a11y_pack.GATE["started"].wait(5)
    job = bridge._runtime.jobs.get(started["job_id"])
    threading.Timer(0.2, gate.set).start()
    ok("init", {**app_dirs, "reinit": True})  # czeka na wątek zadania przed zamknięciem baz
    assert job.state == "cancelled"
    assert error("a11y_index_status", {"job_id": started["job_id"]})["code"] == "job_not_found"


# --- ramówka z filtrami ---------------------------------------------------------


def test_schedule_drops_items_without_selected_features(a11y_pack):
    build_index()
    result = ok("get_schedule", {"kind": "tv_accessibility", "source": src("tvp1"), "day": iso(0)})
    # „Pogoda” nie ma udogodnień, więc odpada zawsze.
    assert [(i["title"], i["accessibility"]) for i in result["items"]] == [("Wiadomości", ["N", "JM"])]
    assert (result["count"], result["all_count"]) == (1, 2)
    assert result["message"] is None
    set_filters(ad=True)
    filtered = ok("get_schedule", {"kind": "tv_accessibility", "source": src("tvp1"), "day": iso(0)})
    assert filtered["items"] == []
    assert filtered["message"] == "Brak programów spełniających wybrane udogodnienia."
    empty_day = ok("get_schedule", {"kind": "tv_accessibility", "source": src("tvp1"), "day": iso(3)})
    assert (empty_day["all_count"], empty_day["message"]) == (0, None)


def test_schedule_and_details_work_without_index(a11y_pack):
    # Ramówka i opis nie wymagają indeksu (desktop: wybór pary z drzewa).
    result = ok("get_schedule", {"kind": "tv_accessibility", "source": src("tvp2"), "day": iso(0)})
    item = result["items"][0]
    text = ok("get_details", {"kind": "tv_accessibility", "item": item})["text"]
    assert text == "Opis programu „Serial obyczajowy”."


def test_schedule_adds_only_items_with_features_to_search_index(a11y_pack):
    ok("get_schedule", {"kind": "tv_accessibility", "source": src("tvp1"), "day": iso(0)})
    index = bridge._runtime.search_index
    assert [r.title for r in index.search("wiadomości", kinds={"tv_accessibility"})] == ["Wiadomości"]
    assert index.search("pogoda", kinds={"tv_accessibility"}) == []


def test_tv_accessibility_has_no_favorites(a11y_pack):
    assert error("favorite_add", {"kind": "tv_accessibility", "source": src("tvp1")})["code"] == "unsupported"


def test_builtin_empty_provider_gives_empty_index(initialized):
    status = build_index()
    assert status["result"]["sources"] == 0
    assert ok("list_sources", {"kind": "tv_accessibility"})["sources"] == []
