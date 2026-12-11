"""Pomiary czasu metod mostu na zimnym i ciepłym cache, z listą zapytań sieciowych.

Odtwarza typową ścieżkę aplikacji w świeżych katalogach (zimny cache): `init`,
`update_providers`, a potem dla TV, radia i ulubionych listy stacji i dni,
ramówka, szczegóły, ulubione, ustawienia i utrzymanie. Każdą metodę ramówek
woła dwa razy pod rząd (zimno, ciepło). Na końcu symuluje ponowne uruchomienie
aplikacji (nowe środowisko, cache na dysku) i mierzy `list_days` radia jeszcze raz.

Dla każdego wywołania wypisuje czas oraz zapytania sieciowe, które wykonało
(`requests` i `urllib` — tego drugiego używają paczki `rmf24` i `rmffm`), co
pokazuje, które metody i którzy dostawcy sięgają do sieci.

Scenariusz `krok4` (domyślnie oba) mierzy metody z kroku 4: „Teraz w TV”, kategorie,
sport na żywo, analizę udogodnień (zadanie w tle, zimno i ciepło), archiwum,
diagnostykę i zgłoszenie. **Nie woła serwera wyszukiwania autora**: zapytania do
`https://tyflo.eu.org/programista/api` są w tym skrypcie zablokowane, a metody
`search*` pominięte.

Nie jest częścią CI (prawdziwa sieć). Uruchomienie (PowerShell):

    uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt `
        --env-file ios/python/pytest-shim.env python ios/python/measure_bridge.py `
        --work $env:TEMP\\programista-pomiary --report $env:TEMP\\programista-pomiary\\pomiary.txt

`pytest-shim.env` wymusza obejście `lxml`, czyli parser taki jak na iOS.
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
import time
import urllib.parse
import urllib.request
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path
from typing import Any

import requests

# Serwer wyszukiwania autora: poza ręczną próbą nie pytamy go w ogóle. Ten sam host
# udostępnia też pliki EPG paczki TV Puls (`/epg/puls/`) — te są zwykłymi danymi
# dostawcy (desktop pobiera je zawsze), więc blokada dotyczy tylko API wyszukiwania.
BLOCKED_PREFIX = "https://tyflo.eu.org/programista/api"


@dataclass
class NetLog:
    events: list[tuple[str, str, float]] = field(default_factory=list)

    def install(self) -> None:
        real_send = requests.Session.send
        real_urlopen = urllib.request.urlopen
        log = self

        def send(session, request, **kwargs):
            if str(request.url).startswith(BLOCKED_PREFIX):
                raise requests.ConnectionError(f"Zablokowane w pomiarach: {request.url}")
            started = time.perf_counter()
            try:
                return real_send(session, request, **kwargs)
            finally:
                log.events.append(("requests", request.url, time.perf_counter() - started))

        def urlopen(request, *args, **kwargs):
            url = request.full_url if isinstance(request, urllib.request.Request) else str(request)
            started = time.perf_counter()
            try:
                return real_urlopen(request, *args, **kwargs)
            finally:
                log.events.append(("urllib", url, time.perf_counter() - started))

        requests.Session.send = send
        urllib.request.urlopen = urlopen


@dataclass
class Measurement:
    label: str
    method: str
    ms: float
    ok: bool
    requests: list[tuple[str, str, float]]
    note: str = ""


class Runner:
    def __init__(self, netlog: NetLog) -> None:
        from programista_bridge import bridge

        self.bridge = bridge
        self.netlog = netlog
        self.results: list[Measurement] = []

    def call(self, label: str, method: str, args: dict[str, Any] | None = None) -> dict[str, Any]:
        before = len(self.netlog.events)
        started = time.perf_counter()
        response = json.loads(self.bridge.call(method, json.dumps(args or {}, ensure_ascii=False)))
        elapsed = (time.perf_counter() - started) * 1000
        events = self.netlog.events[before:]
        note = "" if response["ok"] else f"{response['error']['code']}: {response['error']['message']}"
        self.results.append(Measurement(label, method, elapsed, response["ok"], events, note))
        print(f"{label}: {elapsed:.0f} ms, zapytań {len(events)} {note}", flush=True)
        return response.get("result") or {}

    def cold_warm(self, label: str, method: str, args: dict[str, Any]) -> dict[str, Any]:
        result = self.call(f"{label} — zimno", method, args)
        self.call(f"{label} — ciepło", method, args)
        return result


def _host(url: str) -> str:
    return urllib.parse.urlsplit(url).netloc


def scenario(runner: Runner, work: Path) -> None:
    init_args = {
        "data_dir": str(work / "dane"),
        "cache_dir": str(work / "cache"),
        "app_version": "pomiary",
    }
    runner.call("ping (bez init)", "ping")
    runner.call("init — pierwsze uruchomienie, puste katalogi", "init", init_args)
    runner.call("init — ponownie, te same katalogi", "init", init_args)
    runner.call("update_providers — pobranie 4 paczek", "update_providers", {"force_check": True})
    runner.call("update_providers — paczki aktualne", "update_providers", {"force_check": True})
    runner.call("providers_status", "providers_status")

    today = date.today().isoformat()

    # Radio: to wywołanie zmierzono na iPhonie w kroku 2 (ok. 4 s).
    radio_days = runner.cold_warm("list_days radio", "list_days", {"kind": "radio"})
    radio_sources = runner.cold_warm("list_sources radio", "list_sources", {"kind": "radio"})["sources"]
    radio_source = next((s for s in radio_sources if s["name"] == "Jedynka"), radio_sources[0])
    runner.cold_warm("days_for_source radio (Jedynka)", "days_for_source", {"kind": "radio", "source": radio_source})
    runner.cold_warm("sources_for_day radio (dziś)", "sources_for_day", {"kind": "radio", "day": today})
    radio_schedule = runner.cold_warm(
        "get_schedule radio (Jedynka, dziś)", "get_schedule", {"kind": "radio", "source": radio_source, "day": today}
    )
    radio_items = radio_schedule.get("items") or []
    if radio_items:
        item = next((i for i in radio_items if i.get("details_ref")), radio_items[0])
        runner.cold_warm("get_details radio (Jedynka)", "get_details", {"kind": "radio", "item": item})

    tv_sources = runner.cold_warm("list_sources tv", "list_sources", {"kind": "tv"})["sources"]
    runner.cold_warm("list_days tv", "list_days", {"kind": "tv"})
    tvp1 = next((s for s in tv_sources if s["id"] == "TVP-1"), tv_sources[0])
    runner.cold_warm("days_for_source tv (TVP 1)", "days_for_source", {"kind": "tv", "source": tvp1})
    runner.cold_warm("sources_for_day tv (dziś)", "sources_for_day", {"kind": "tv", "day": today})
    tv_schedule = runner.cold_warm(
        "get_schedule tv (TVP 1, dziś)", "get_schedule", {"kind": "tv", "source": tvp1, "day": today}
    )
    tv_items = tv_schedule.get("items") or []
    if tv_items:
        item = next((i for i in tv_items if i.get("details_ref")), tv_items[0])
        runner.cold_warm("get_details tv (TVP 1)", "get_details", {"kind": "tv", "item": item})

    runner.call("favorite_add tv (TVP 1)", "favorite_add", {"kind": "tv", "source": tvp1})
    runner.call("favorite_add radio (Jedynka)", "favorite_add", {"kind": "radio", "source": radio_source})
    runner.call("favorites_list", "favorites_list")
    favorites = runner.cold_warm("list_sources favorites", "list_sources", {"kind": "favorites"})["sources"]
    runner.cold_warm("list_days favorites", "list_days", {"kind": "favorites"})
    fav_tv = next(s for s in favorites if s["name"].startswith("TV: "))
    runner.cold_warm(
        "get_schedule favorites (TV: TVP 1, dziś)", "get_schedule", {"kind": "favorites", "source": fav_tv, "day": today}
    )
    runner.call("favorite_remove tv (TVP 1)", "favorite_remove", {"kind": "tv", "source": tvp1})
    runner.call("favorite_remove favorites (Radio: Jedynka)", "favorite_remove",
                {"kind": "favorites", "source": next(s for s in favorites if s["name"].startswith("Radio: "))})

    runner.call("get_settings", "get_settings")
    runner.call("set_settings", "set_settings", {"tv_accessibility_filters": {"ad": True}})
    runner.call("log_path", "log_path")

    # Ponowne uruchomienie aplikacji: nowe środowisko, cache HTTP i ramówek na dysku.
    runner.bridge._reset_for_tests()
    runner.call("init — ponowne uruchomienie (cache na dysku)", "init", init_args)
    runner.call("list_days radio — po ponownym uruchomieniu", "list_days", {"kind": "radio"})
    runner.call("list_sources tv — po ponownym uruchomieniu", "list_sources", {"kind": "tv"})
    runner.call("get_schedule tv — po ponownym uruchomieniu", "get_schedule",
                {"kind": "tv", "source": tvp1, "day": today})

    runner.call("clear_cache", "clear_cache")
    runner.call("list_days radio — po clear_cache", "list_days", {"kind": "radio"})
    runner.bridge._reset_for_tests()


def job(runner: Runner, label: str, args: dict[str, Any]) -> dict[str, Any]:
    """Zadanie w tle: start, odpytywanie z czekaniem, łączny czas i zapytania."""
    before = len(runner.netlog.events)
    started = time.perf_counter()
    status = runner.call(f"{label} — start", "a11y_index_start", args)
    polls = 0
    while status.get("state") == "running":
        polls += 1
        status = runner.call(f"{label} — status {polls}", "a11y_index_status",
                             {"job_id": status["job_id"], "wait_ms": 5000})
    elapsed = (time.perf_counter() - started) * 1000
    events = runner.netlog.events[before:]
    note = f"stan {status.get('state')}, kroki {status.get('done')}/{status.get('total')}, "            f"wynik {status.get('result')}"
    runner.results.append(Measurement(f"{label} — razem", "a11y_index", elapsed, status.get("state") == "done",
                                      events, note))
    print(f"{label} — razem: {elapsed:.0f} ms, zapytań {len(events)} {note}", flush=True)
    return status


def scenario_step4(runner: Runner, work: Path) -> None:
    init_args = {
        "data_dir": str(work / "dane4"),
        "cache_dir": str(work / "cache4"),
        "app_version": "pomiary",
    }
    runner.call("init — krok 4, puste katalogi", "init", init_args)
    runner.call("update_providers — krok 4", "update_providers", {"force_check": True})
    today = date.today().isoformat()

    now = runner.cold_warm("now_tv", "now_tv", {})
    items = now.get("items") or []
    if items:
        item = next((i for i in items if i.get("details_ref")), items[0])
        runner.cold_warm("now_tv_details", "now_tv_details", {"item": item})
    runner.call("now_tv — wymuszone odświeżenie", "now_tv", {"force_refresh": True})

    categories = runner.cold_warm("tv_categories", "tv_categories", {}).get("categories") or []
    if categories and categories[0]["sources"]:
        source = categories[0]["sources"][0]
        runner.cold_warm("category_schedule (pierwsza kategoria, dziś)", "category_schedule",
                         {"category_id": categories[0]["id"], "source": source, "day": today})
    live = runner.cold_warm("live_sport", "live_sport", {})
    if live.get("sources"):
        source = live["sources"][0]
        runner.call("category_schedule sport na żywo (wycinek)", "category_schedule",
                    {"category_id": "sport", "source": source, "day": source["days"][0], "live_only": True})
        if live.get("items"):
            runner.cold_warm("category_details (transmisja)", "category_details", {"item": live["items"][0]})

    job(runner, "a11y_index zimno", {})
    job(runner, "a11y_index ciepło (rebuild)", {"rebuild": True})
    a11y_sources = runner.call("list_sources tv_accessibility", "list_sources", {"kind": "tv_accessibility"})
    runner.call("list_days tv_accessibility", "list_days", {"kind": "tv_accessibility"})
    if a11y_sources.get("sources"):
        source = a11y_sources["sources"][0]
        runner.call("days_for_source tv_accessibility", "days_for_source", {"kind": "tv_accessibility", "source": source})
        runner.call("sources_for_day tv_accessibility (dziś)", "sources_for_day", {"kind": "tv_accessibility", "day": today})
        runner.cold_warm("get_schedule tv_accessibility", "get_schedule",
                         {"kind": "tv_accessibility", "source": source, "day": today})

    runner.call("archive_years", "archive_years")
    runner.cold_warm("archive_days_in_month (1995-03)", "archive_days_in_month", {"year": 1995, "month": 3})
    sources = runner.cold_warm("archive_sources_for_day (1995-03-01)", "archive_sources_for_day",
                               {"day": "1995-03-01"}).get("sources") or []
    if sources:
        source = next((s for s in sources if s["name"] == "TVP 1"), sources[0])
        runner.cold_warm("archive_schedule (TVP 1, 1995-03-01)", "archive_schedule",
                         {"source": source, "day": "1995-03-01"})
    runner.call("diagnostics", "diagnostics")
    runner.call("feedback_prepare (z logiem)", "feedback_prepare",
                {"title": "Pomiar", "description": "Próba przygotowania zgłoszenia.", "include_log": True})
    runner.bridge._reset_for_tests()


def report(runner: Runner) -> str:
    lines = [
        "# Pomiary metod mostu (lokalnie)",
        f"Data: {date.today().isoformat()}; Python {sys.version.split()[0]}; {sys.platform}",
        "",
        "## Czasy wywołań",
    ]
    for m in runner.results:
        status = "" if m.ok else f" — BŁĄD {m.note}"
        hosts = sorted({_host(url) for _kind, url, _s in m.requests})
        net = f", zapytania: {len(m.requests)} ({', '.join(hosts)})" if m.requests else ", bez sieci"
        lines.append(f"- {m.label}: {m.ms:.0f} ms{net}{status}")
    lines.append("")
    lines.append("## Zapytania sieciowe wywołań list_days radio")
    for m in runner.results:
        if m.method == "list_days" and "radio" in m.label:
            total = sum(s for _k, _u, s in m.requests)
            lines.append(f"- {m.label}: {m.ms:.0f} ms, w tym sieć {total * 1000:.0f} ms")
            for kind, url, seconds in m.requests:
                lines.append(f"  - {seconds * 1000:.0f} ms ({kind}) {url}")
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Pomiary metod mostu na zimnym i ciepłym cache.")
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--report", type=Path, default=None)
    parser.add_argument("--scenario", choices=("krok3", "krok4", "oba"), default="oba")
    options = parser.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")

    work = options.work.resolve()
    if work.exists():
        for name in ("dane", "cache", "dane4", "cache4"):
            shutil.rmtree(work / name, ignore_errors=True)
    work.mkdir(parents=True, exist_ok=True)

    netlog = NetLog()
    netlog.install()
    runner = Runner(netlog)
    if options.scenario in ("krok3", "oba"):
        scenario(runner, work)
    if options.scenario in ("krok4", "oba"):
        scenario_step4(runner, work)
    text = report(runner)
    print(text)
    if options.report:
        options.report.write_text(text, encoding="utf-8")
    return 0 if all(m.ok for m in runner.results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
