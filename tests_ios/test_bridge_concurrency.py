"""Bezpieczeństwo wątkowe mostu: wiele wątków Swifta naraz, także w trakcie `init` (krok 3)."""

from __future__ import annotations

import json
import random
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta

from programista_bridge import bridge
from programista_bridge.concurrency import RuntimeGate
from tests_ios.conftest import ok
from tests_ios.fakes import AUTHOR_FIXTURES, PR_MULTISCHEDULE, TELEMAN, pr_multischedule_html, teleman_station_html

TODAY = date.today()


def _route_everything(web) -> None:
    web.route(TELEMAN + "/", (AUTHOR_FIXTURES / "teleman_moje_stacje.html").read_text(encoding="utf-8"))
    for offset in range(3):
        day = (TODAY + timedelta(days=offset)).isoformat()
        for slug in ("TVP-1", "TVN", "Polsat"):
            web.route(
                f"{TELEMAN}/program-tv/stacje/{slug}?date={day}",
                teleman_station_html([("06:00", f"{slug} rano {day}", f"/tv/{slug}-{offset}", "Opis.")]),
            )
    web.route(
        PR_MULTISCHEDULE,
        lambda _url, data: pr_multischedule_html(data["selectedDate"], [[("07:00", "Audycja", "5")]] * 6),
        method="POST",
    )


def test_gate_exclusive_waits_for_shared_and_blocks_new_readers():
    gate = RuntimeGate()
    reader_inside = threading.Event()
    release_reader = threading.Event()
    writer_done = threading.Event()
    late_reader_done = threading.Event()
    order: list[str] = []

    def reader():
        with gate.shared():
            reader_inside.set()
            release_reader.wait(5)
            order.append("czytelnik 1")

    def writer():
        reader_inside.wait(5)
        with gate.exclusive():
            order.append("pisarz")
        writer_done.set()

    def late_reader():
        # Startuje, gdy pisarz już czeka: musi przepuścić pisarza.
        while gate.snapshot()["writers_waiting"] == 0:
            time.sleep(0.001)
        with gate.shared():
            order.append("czytelnik 2")
        late_reader_done.set()

    threads = [threading.Thread(target=f) for f in (reader, writer, late_reader)]
    for t in threads:
        t.start()
    reader_inside.wait(5)
    while gate.snapshot()["writers_waiting"] == 0:
        time.sleep(0.001)
    assert not writer_done.is_set()
    release_reader.set()
    for t in threads:
        t.join(5)
    assert order == ["czytelnik 1", "pisarz", "czytelnik 2"]
    assert gate.snapshot() == {"readers": 0, "writer": False, "writers_waiting": 0}


def test_many_threads_with_reinit_in_between(initialized, app_dirs, web):
    _route_everything(web)
    tv = {s["id"]: s for s in ok("list_sources", {"kind": "tv"})["sources"]}
    radio = ok("list_sources", {"kind": "radio"})["sources"]
    stations = [tv["TVP-1"], tv["TVN"], tv["Polsat"]]
    days = [(TODAY + timedelta(days=i)).isoformat() for i in range(3)]

    def job(n: int) -> dict:
        rnd = random.Random(n)
        choice = n % 9
        if choice == 0:
            method, args = "list_sources", {"kind": rnd.choice(["tv", "radio", "favorites"])}
        elif choice == 1:
            method, args = "list_days", {"kind": rnd.choice(["tv", "radio", "favorites"])}
        elif choice == 2:
            method, args = "get_schedule", {"kind": "tv", "source": rnd.choice(stations), "day": rnd.choice(days)}
        elif choice == 3:
            method, args = "get_schedule", {"kind": "radio", "source": rnd.choice(radio), "day": rnd.choice(days)}
        elif choice == 4:
            method, args = "favorite_add", {"kind": "tv", "source": rnd.choice(stations)}
        elif choice == 5:
            method, args = "favorite_remove", {"kind": "tv", "source": rnd.choice(stations)}
        elif choice == 6:
            method, args = "set_settings", {"tv_accessibility_filters": {"ad": rnd.choice([True, False])}}
        elif choice == 7:
            method, args = "sources_for_day", {"kind": "tv", "day": rnd.choice(days)}
        else:
            method, args = "providers_status", {}
        return {"method": method, **json.loads(bridge.call(method, json.dumps(args)))}

    stop = threading.Event()
    reinit_results: list[dict] = []

    def reinit_loop():
        # Kilka podmian środowiska w trakcie ruchu. Przerwy, bo pisarz ma pierwszeństwo:
        # ciągłe `init` bez przerw (czego aplikacja nie robi) wstrzymałoby pozostałe wątki.
        for _ in range(6):
            if stop.wait(0.05):
                break
            reinit_results.append(json.loads(bridge.call("init", json.dumps({**app_dirs, "reinit": True}))))

    reinit_thread = threading.Thread(target=reinit_loop)
    reinit_thread.start()
    try:
        with ThreadPoolExecutor(max_workers=8) as pool:
            results = list(pool.map(job, range(240)))
    finally:
        stop.set()
        reinit_thread.join(30)

    failures = [r for r in results if not r["ok"]]
    assert failures == []
    assert reinit_results and all(r["ok"] for r in reinit_results)
    # Plik ulubionych po wszystkim jest poprawnym JSON-em w formacie desktopu.
    favorites = ok("favorites_list")
    assert favorites["count"] == len(favorites["favorites"]) <= 3


def test_init_without_changes_is_reused_from_many_threads(initialized, app_dirs):
    with ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(lambda _: ok("init", app_dirs), range(32)))
    assert all(r["reused"] for r in results)
