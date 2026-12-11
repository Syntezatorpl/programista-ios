"""Przykładowe odpowiedzi mostu dla Swifta: `ios/ProgramistaKit/Fixtures/*.json`.

Każdy plik to jedno wywołanie mostu: `{"method", "args", "response"}`, gdzie
`response` jest dokładnie tym, co zwraca `programista_bridge.bridge.call`
(z poprawkami opisanymi niżej). `MockBackend` w ProgramistaKit (krok 5) podaje je
zamiast Pythona, a modele Swift dekodują je w testach.

Odpowiedzi są generowane deterministycznie, bez sieci:

- strony serwisów, paczki dostawców i serwer wyszukiwania są podstawione
  (atrapy z `tests_ios/fakes.py`), a data „dziś” jest stała: `FIXED_TODAY`;
- ścieżki są zamienione na fikcyjny kontener aplikacji iOS (`APP_CONTAINER`);
- pola zależne od maszyny (wersja systemu, czasy w milisekundach, rozmiary
  plików, ślady stosu, znaczniki czasu w nazwach plików) mają stałe wartości
  przykładowe; dane systemu w `ping` i `diagnostics` są przykładem z iPhone'a SE
  z kroku 2 (`EXAMPLE_ENV`), nie z komputera, na którym działa generator;
- identyfikator instalacji i klucz serwera wyszukiwania są fikcyjne.

Uruchomienie (z katalogu głównego repozytorium):

    uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt
        --env-file ios/python/pytest-shim.env python ios/python/generate_fixtures.py

`--check` porównuje wynik z plikami w repozytorium i kończy się kodem 1 przy
różnicach. To samo sprawdza test `tests_ios/test_fixtures.py` w CI.
"""

from __future__ import annotations

import argparse
import difflib
import json
import re
import sqlite3
import sys
import tempfile
import threading
import time as time_module
from collections.abc import Callable
from datetime import date
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
for extra in (REPO_ROOT, REPO_ROOT / "src"):
    if str(extra) not in sys.path:
        sys.path.insert(0, str(extra))

import pytest  # noqa: E402 - MonkeyPatch do podstawień, jak w testach
import requests  # noqa: E402

FIXTURES_DIR = REPO_ROOT / "ios" / "ProgramistaKit" / "Fixtures"
INDEX_FILE = "index.json"
FIXED_TODAY = date(2026, 12, 8)  # wtorek
APP_CONTAINER = "/var/mobile/Containers/Data/Application/00000000-0000-4000-8000-000000000000"
FAKE_INSTALL_ID = "00000000-0000-4000-8000-000000000001"
FAKE_API_KEY = "klucz-przykladowy-0000"
APP_VERSION = "0.1.0"
TRACEBACK_PLACEHOLDER = "Traceback (most recent call last):\n  …\n"
FIXTURE_PACKAGES = ("fixturepack_tv", "fixturepack_radio", "fixturepack_archive", "fixturepack_a11y")

# Środowisko z iPhone'a SE 3. generacji (krok 2).
EXAMPLE_ENV = {
    "python_version": "3.13.18",
    "python": "3.13.18 (main, …) [Clang …]",
    "platform": "ios",
    "machine": "iPhone14,6",
    "os": {"system": "iOS", "release": "26.1", "model": "iPhone", "is_simulator": False},
    "ssl_cert_file": f"{APP_CONTAINER}/../Programista.app/app_packages/certifi/cacert.pem",
    "sys_path": [
        "/private/var/containers/Bundle/Application/…/Programista.app/python/lib/python3.13",
        "/private/var/containers/Bundle/Application/…/Programista.app/app",
        "/private/var/containers/Bundle/Application/…/Programista.app/app_packages",
    ],
    # Wersje z `ios/python/requirements-runtime.lock.txt` (workflow autora `CI` instaluje
    # najnowsze, więc prawdziwe wersje w przykładach dawałyby różnice).
    "bs4_version": "4.15.0",
    "requests_version": "2.34.2",
    "modules": {
        "ssl": "OpenSSL 3.5.9 …; certyfikaty CA w kontekście domyślnym: 113",
        "hashlib": "sha256 działa (2b7c5a6d1d0e…)",
        "sqlite3": "SQLite 3.54.0",
        "zlib": "zlib 1.2.12",
        "xml.etree.ElementTree": "parsowanie XML działa",
        "bs4": "parser „lxml”: LxmlCompatTreeBuilder",
    },
}

TELEMAN = "https://www.teleman.pl"

STATIONS = [
    ("TVP-1", "TVP 1"),
    ("TVP-2", "TVP 2"),
    ("Polsat", "Polsat"),
    ("TVP-Sport", "TVP Sport"),
    ("Polsat-Sport", "Polsat Sport"),
]

# --- strony Teleman (układ jak w próbkach autora) --------------------------------


def _stations_nav() -> str:
    links = "".join(f'<a href="/program-tv/stacje/{slug}">{name}</a>' for slug, name in STATIONS)
    return f'<nav id="stations-index">{links}</nav>'


def _home_html() -> str:
    return f"<html><body>{_stations_nav()}</body></html>"


def _categories_html() -> str:
    def section(tag: str, heading: str, names: list[str]) -> str:
        labels = "".join(f'<label><input name="station" value="1"><span>{n}</span></label>' for n in names)
        return f"<{tag}><h2>{heading}</h2>{labels}</{tag}>"

    return (
        "<html><body>"
        + _stations_nav()
        + '<div id="user-stations-form"><form>'
        + section("fieldset", "Popularne", ["TVP 1", "TVP 2", "Polsat"])
        + section("fieldset", "Sportowe", ["TVP Sport", "Polsat Sport"])
        + "</form></div></body></html>"
    )


def _now_html() -> str:
    def row(header: str, start: str, items: list[tuple[str, str, str, str | None, bool]]) -> str:
        divs = []
        for slug, href, title, genre, current in items:
            bar = '<span class="bar bar-50" title="trwa"></span>' if current else ""
            genre_html = f' | <span class="genre">{genre}</span>' if genre else ""
            name = dict(STATIONS)[slug]
            divs.append(
                f'<div>{bar}<a class="prog-title" href="{href}" data-time="{start}">{title}</a>'
                f'{genre_html} | <a href="/program-tv/stacje/{slug}">{name}</a></div>'
            )
        return f"<tr><th>{header}</th><td>{''.join(divs)}</td></tr>"

    return (
        '<table id="now">'
        + row("od 25 minut <span>19:30</span>", "19:30-20:05", [
            ("TVP-1", "/tv/Wiadomosci-1001", "Wiadomości", "magazyn informacyjny", True),
            ("Polsat", "/tv/Wydarzenia-1002", "Wydarzenia", "magazyn informacyjny", True),
        ])
        + row("za 10 minut <span>20:05</span>", "20:05-21:40", [
            ("TVP-2", "/tv/Film-1003", "Film na dobranoc", None, False),
        ])
        + "</table>"
    )


def _sport_html(today: date) -> str:
    def row(day: date, slug: str, start: str, end: str, title: str, ref: str) -> str:
        name = dict(STATIONS)[slug]
        return (
            f'<tr><td>dziś</td><td>{start}</td>'
            f'<td><a href="/program-tv/stacje/{slug}?date={day.isoformat()}">{name}</a></td>'
            f'<td><a class="prog-title" href="{ref}" data-time="{start}-{end}">{title}</a>'
            f"<em>piłka nożna</em></td><td>Piłka nożna</td></tr>"
        )

    tomorrow = date.fromordinal(today.toordinal() + 1)
    rows = (
        row(today, "TVP-Sport", "18:00", "20:00", "Piłka nożna: Liga Narodów", "/tv/Liga-2001")
        + row(tomorrow, "TVP-Sport", "20:45", "22:45", "Piłka nożna: Liga Mistrzów", "/tv/Liga-2002")
        + row(today, "Polsat-Sport", "17:30", "19:30", "Siatkówka: PlusLiga", "/tv/Siatkowka-2003")
    )
    return (
        '<table id="sports-listing"><tr><th>Data</th><th>Godzina</th><th>Stacja</th><th>Tytuł</th>'
        f"<th>Kategoria</th></tr>{rows}</table>"
    )


def _station_html(rows: list[tuple[str, str, str, str | None]]) -> str:
    items = []
    for i, (start, title, href, summary) in enumerate(rows, start=1):
        desc = f"<p>{summary}</p>" if summary else ""
        items.append(
            f'<li id="prog{i}"><em>{start}</em><div class="detail">'
            f'<a href="{href}">{title}</a><p class="genre">magazyn informacyjny</p>{desc}</div></li>'
        )
    return f'<html><body><ul class="stationItems">{"".join(items)}</ul></body></html>'


def _show_html(description: str, episode: str | None = None) -> str:
    parts = [f'<div class="section"><h2>Opis</h2><p>{description}</p></div>']
    if episode:
        parts.append(f'<div class="section"><h2>W tym odcinku</h2><p>{episode}</p></div>')
    return f"<html><body>{''.join(parts)}</body></html>"


# --- paczki dostawców do przykładów -----------------------------------------------

TV_PACK = '''
from tvguide_app.core.providers.teleman import TelemanProvider


def get_providers(http):
    return [TelemanProvider(http)]
'''

RADIO_PACK = '''
from datetime import time, timedelta

from programista_bridge import clock
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider


class ExampleRadio(ScheduleProvider):
    def __init__(self, http, pid, name, stations, offsets):
        self._http = http
        self._pid = pid
        self._name = name
        self._stations = stations
        self._offsets = offsets

    @property
    def provider_id(self):
        return self._pid

    @property
    def display_name(self):
        return self._name

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId(self._pid), SourceId(sid), name) for sid, name in self._stations]

    def list_days(self, *, force_refresh=False):
        today = clock.today()
        return [today + timedelta(days=o) for o in self._offsets]

    def get_schedule(self, source, day, *, force_refresh=False):
        rows = [
            (time(6, 0), time(9, 0), "Sygnały dnia", "magazyn", "Poranny magazyn informacyjny."),
            (time(9, 0), None, "Lato z radiem", "audycja muzyczna", None),
        ]
        return [
            ScheduleItem(
                provider_id=ProviderId(self._pid),
                source=source,
                day=day,
                start_time=start,
                end_time=end,
                title=title,
                subtitle=subtitle,
                details_ref=f"{source.id}|{day.isoformat()}|{start.strftime('%H%M')}",
                details_summary=summary,
            )
            for start, end, title, subtitle, summary in rows
        ]

    def get_item_details(self, item, *, force_refresh=False):
        return f"Pełny opis audycji „{item.title}” ({item.source.name})."


def get_providers(http):
    return [
        ExampleRadio(http, "polskieradio", "Polskie Radio",
                     [("jedynka", "Polskie Radio Jedynka"), ("dwojka", "Polskie Radio Dwójka")], [-1, 0, 1, 2]),
        ExampleRadio(http, "radio357", "Radio 357", [("357", "Radio 357")], [0, 1]),
    ]
'''


def _archive_pack() -> str:
    from tests_ios.fakes import ARCHIVE_MODULE

    return ARCHIVE_MODULE.replace("fake-archive", "fandom-archive").replace(
        "Archiwum testowe", "Programy archiwalne"
    )


# --- zbieranie odpowiedzi ---------------------------------------------------------


class Recorder:
    def __init__(self) -> None:
        self.entries: list[dict[str, Any]] = []
        self.files: dict[str, dict[str, Any]] = {}

    def call(
        self,
        method: str,
        args: dict[str, Any] | None = None,
        *,
        variant: str | None = None,
        description: str,
        expect_ok: bool = True,
    ) -> dict[str, Any]:
        from programista_bridge import bridge

        raw = bridge.call(method, json.dumps(args) if args is not None else None)
        response = json.loads(raw)
        if response["ok"] is not expect_ok:
            raise RuntimeError(f"{method} {args}: nieoczekiwana odpowiedź {response}")
        if expect_ok:
            name = method if variant is None else f"{method}--{variant}"
        else:
            name = f"error--{response['error']['code']}" + (f"--{variant}" if variant else "")
        if name in self.files:
            raise RuntimeError(f"Powtórzona nazwa przykładu: {name}")
        entry = {"method": method, "args": args or {}, "response": response}
        self.files[name] = entry
        self.entries.append(
            {"file": f"{name}.json", "method": method, "ok": response["ok"], "description": description}
        )
        return response["result"] if response["ok"] else response["error"]


class FrozenDate(date):
    @classmethod
    def today(cls) -> date:  # type: ignore[override]
        return FIXED_TODAY


def _freeze_dates(monkeypatch: pytest.MonkeyPatch) -> None:
    """Stała data „dziś” w moście, rdzeniu i paczkach (także wczytanych później)."""
    from programista_bridge import clock

    monkeypatch.setattr(clock, "today", lambda: FIXED_TODAY)
    prefixes = ("tvguide_app", "programista_bridge", "fixturepack_", "tests_ios")
    for name, module in list(sys.modules.items()):
        if module is None or not name.startswith(prefixes):
            continue
        if getattr(module, "date", None) is date:
            monkeypatch.setattr(module, "date", FrozenDate)


class _FakeUrlopenResponse:
    status = 200

    def __init__(self, body: bytes) -> None:
        self._body = body

    def read(self) -> bytes:
        return self._body

    def __enter__(self) -> _FakeUrlopenResponse:
        return self

    def __exit__(self, *exc: object) -> None:
        return None


def _scenario(rec: Recorder, work: Path, mp: pytest.MonkeyPatch) -> None:  # noqa: PLR0915 - jeden scenariusz
    from programista_bridge import bridge, feedback
    from tests_ios.fakes import A11Y_MODULE, FakeHub, FakeRelease, FakeWeb, hub_row

    container = work / "app"
    dirs = {
        "data_dir": str(container / "Library" / "Application Support" / "Programista"),
        "cache_dir": str(container / "Library" / "Caches" / "Programista"),
        "app_version": APP_VERSION,
    }
    web = FakeWeb().install(mp)
    today = FIXED_TODAY
    tomorrow = date.fromordinal(today.toordinal() + 1)

    # Fikcyjny identyfikator instalacji (desktop tworzy go przy pierwszej rejestracji).
    Path(dirs["data_dir"]).mkdir(parents=True, exist_ok=True)
    (Path(dirs["data_dir"]) / "settings.json").write_text(
        json.dumps({"hub_install_id": FAKE_INSTALL_ID}), encoding="utf-8"
    )

    # --- start ---------------------------------------------------------------
    rec.call("ping", description="Wersje i moduły; działa bez init.")
    rec.call("list_sources", {"kind": "tv"}, expect_ok=False, description="Wywołanie przed init.")

    from programista_bridge import runtime as runtime_module

    def denied(path: Path) -> None:
        raise PermissionError(13, "Permission denied", str(path))

    with mp.context() as m:
        m.setattr(runtime_module, "SqliteCache", denied)
        bad = {**dirs, "cache_dir": str(container / "Library" / "Caches" / "Zablokowane")}
        rec.call("init", bad, expect_ok=False, description="Nie da się utworzyć pliku cache.")

    rec.call("init", dirs, description="Pierwsze uruchomienie: nowe środowisko.")
    rec.call("init", dirs, variant="reused", description="Ponowne init z tymi samymi argumentami.")
    rec.call("nie_ma_takiej_metody", expect_ok=False, description="Nieznana metoda.")
    rec.call("list_days", {"kind": "telegazeta"}, expect_ok=False, description="Nieznany rodzaj ramówki.")
    rec.call("selftest_cache", description="Test własny cache (krok 2).")
    with mp.context() as m:
        m.setattr(bridge._runtime.cache, "get_json", lambda key: None)  # noqa: SLF001
        rec.call("selftest_cache", expect_ok=False, description="Test własny wykrył niezgodność.")

    web.route(bridge.DEFAULT_HTTPS_URL, '{"schema": 1}')
    with mp.context() as m:
        import urllib.request

        m.setattr(urllib.request, "urlopen", lambda *_a, **_k: _FakeUrlopenResponse(b'{"schema": 1}'))
        rec.call("selftest_https", description="Test własny HTTPS (krok 2).")

    # --- paczki dostawców ----------------------------------------------------------
    broken = FakeRelease(work / "release-broken", version="0.1.46")
    broken.latest_json = broken.latest_json.replace('"sha256": "', '"sha256": "00', 1)
    with mp.context() as m:
        broken.install(m, web)
        rec.call("update_providers", expect_ok=False, description="Pobrana paczka ma złą sumę SHA-256.")

    release = FakeRelease(
        work / "release",
        tv_module=TV_PACK,
        radio_module=RADIO_PACK,
        a11y_module=A11Y_MODULE,
        archive_module=_archive_pack(),
        version="0.1.46",
    )
    for kind, package in (("tv", "fixturepack_tv"), ("radio", "fixturepack_radio"),
                          ("archive", "fixturepack_archive"), ("tv_accessibility", "fixturepack_a11y")):
        _rename_pack(release, kind, package)
    release.install(mp, web)
    rec.call("update_providers", description="Pobrano i załadowano paczki dostawców.")
    rec.call("update_providers", variant="current", description="Paczki są aktualne.")
    _freeze_dates(mp)  # moduły paczek wczytane przed chwilą
    rec.call("providers_status", description="Stan paczek dostawców.")

    # --- telewizja -------------------------------------------------------------------
    web.route(TELEMAN + "/", _home_html())
    web.route(TELEMAN + "/moje-stacje", _categories_html())
    web.route(TELEMAN + "/teraz", _now_html())
    web.route(TELEMAN + "/sport?live=1", _sport_html(today))
    web.route(
        f"{TELEMAN}/program-tv/stacje/TVP-1?date={today.isoformat()}",
        _station_html([
            ("06:00", "Kawa czy herbata?", "/tv/Kawa-Czy-Herbata-3001", "Program poranny."),
            ("19:30", "Wiadomości", "/tv/Wiadomosci-1001", None),
            ("20:05", "Pogoda", "/tv/Pogoda-3002", "Prognoza pogody."),
        ]),
    )
    web.route(TELEMAN + "/tv/Kawa-Czy-Herbata-3001", _show_html("Magazyn poranny.", "Goście w studiu."))
    web.route(TELEMAN + "/tv/Wiadomosci-1001", _show_html("Najważniejsze wydarzenia dnia."))
    web.route(TELEMAN + "/tv/Liga-2001", _show_html("Transmisja meczu."))

    tv_sources = rec.call("list_sources", {"kind": "tv"}, variant="tv", description="Stacje TV.")["sources"]
    tvp1 = next(s for s in tv_sources if s["id"] == "TVP-1")
    rec.call("list_days", {"kind": "tv"}, variant="tv", description="Dni TV (14 dni od dziś).")
    rec.call("days_for_source", {"kind": "tv", "source": tvp1}, variant="tv", description="Dni stacji TV.")
    rec.call("sources_for_day", {"kind": "tv", "day": today.isoformat()}, variant="tv",
             description="Stacje TV w danym dniu.")
    # Krok 28: wcześniejsze dni (`past_days`, wersja 6).
    rec.call("list_days", {"kind": "tv", "past_days": True}, variant="tv-past",
             description="Dni TV z minionymi dniami Teleman.pl (krok 28).")
    schedule = rec.call("get_schedule", {"kind": "tv", "source": tvp1, "day": today.isoformat()}, variant="tv",
                        description="Ramówka stacji TV.")
    rec.call("get_details", {"kind": "tv", "item": schedule["items"][0]}, variant="tv",
             description="Pełny opis pozycji.")
    tvp2 = next(s for s in tv_sources if s["id"] == "TVP-2")
    rec.call("get_schedule", {"kind": "tv", "source": tvp2, "day": today.isoformat()}, expect_ok=False,
             description="Błąd sieci przy pobieraniu ramówki (komunikat Teleman).")

    now = rec.call("now_tv", description="Teraz w TV: programy emitowane teraz i za chwilę.")
    rec.call("now_tv_details", {"item": now["items"][0]}, description="Opis pozycji Teraz w TV.")
    rec.call("now_tv_details", {"item": {**now["items"][2], "details_ref": None}}, variant="no-link",
             description="Pozycja bez odnośnika: sam skrót, bez sieci.")
    web.route(TELEMAN + "/teraz", "<html><body>zmieniony układ</body></html>")
    rec.call("now_tv", {"force_refresh": True}, expect_ok=False, description="Zmieniony układ strony Teleman.")

    categories = rec.call("tv_categories", description="Kategorie stacji i dni widoku wg kategorii.")
    popular = categories["categories"][0]
    rec.call("category_schedule", {"category_id": popular["id"], "source": popular["sources"][0],
                                   "day": today.isoformat()}, description="Ramówka w widoku kategorii.")
    live = rec.call("live_sport", description="Transmisje sportowe na żywo.")
    tvp_sport = live["sources"][0]
    rec.call(
        "category_schedule",
        {"category_id": "sport", "source": tvp_sport, "day": tomorrow.isoformat(), "live_only": True},
        variant="live", description="Sport z filtrem na żywo: wycinek listy transmisji.",
    )
    rec.call("category_schedule",
             {"category_id": "sport", "source": live["sources"][1], "day": tomorrow.isoformat(), "live_only": True},
             variant="live-empty", description="Brak transmisji dla stacji i dnia.")
    rec.call("category_details", {"item": live["items"][0]}, description="Opis pozycji z widoku kategorii.")

    # --- radio i ulubione ------------------------------------------------------------
    radio = rec.call("list_sources", {"kind": "radio"}, variant="radio", description="Stacje radiowe.")["sources"]
    rec.call("list_days", {"kind": "radio"}, variant="radio", description="Dni radia (od dziś).")
    jedynka = next(s for s in radio if s["id"] == "jedynka")
    rec.call("days_for_source", {"kind": "radio", "source": radio[-1]}, variant="radio",
             description="Dni stacji radiowej (dni jej dostawcy).")
    rec.call("sources_for_day", {"kind": "radio", "day": date.fromordinal(today.toordinal() + 2).isoformat()},
             variant="radio", description="Stacje radiowe mające dany dzień.")
    rec.call("days_for_source", {"kind": "radio", "source": jedynka, "past_days": True}, variant="radio-past",
             description="Dni stacji radiowej z minionymi dniami jej dostawcy (krok 28).")
    rec.call("sources_for_day",
             {"kind": "radio", "day": date.fromordinal(today.toordinal() - 1).isoformat(), "past_days": True},
             variant="radio-past", description="Stacje radiowe mające miniony dzień (krok 28).")
    radio_schedule = rec.call("get_schedule", {"kind": "radio", "source": jedynka, "day": today.isoformat()},
                              variant="radio", description="Ramówka stacji radiowej.")
    rec.call("get_details", {"kind": "radio", "item": radio_schedule["items"][0]}, variant="radio",
             description="Opis audycji.")
    rec.call("favorite_add", {"kind": "tv", "source": tvp1}, variant="tv", description="Dodanie stacji TV do ulubionych.")
    rec.call("favorite_add", {"kind": "radio", "source": jedynka}, variant="radio",
             description="Dodanie stacji radiowej do ulubionych.")
    rec.call("favorite_add", {"kind": "radio", "source": jedynka}, variant="unchanged",
             description="Stacja już była w ulubionych.")
    rec.call("favorite_add", {"kind": "favorites", "source": jedynka}, expect_ok=False,
             description="Dodawanie z zakładki Ulubione.")
    rec.call("favorites_list", description="Lista ulubionych.")
    favorites = rec.call("list_sources", {"kind": "favorites"}, variant="favorites",
                         description="Stacje zakładki Ulubione.")["sources"]
    rec.call("list_days", {"kind": "favorites"}, variant="favorites", description="Dni zakładki Ulubione.")
    rec.call("get_schedule", {"kind": "favorites", "source": favorites[1], "day": today.isoformat()},
             variant="favorites", description="Ramówka ulubionej stacji.")
    rec.call("favorite_remove", {"kind": "favorites", "source": favorites[0]},
             description="Usunięcie z zakładki Ulubione.")

    # --- ustawienia i udogodnienia ---------------------------------------------------
    rec.call("get_settings", description="Ustawienia użytkownika.")
    rec.call("a11y_index_status", variant="none", description="Analiza udogodnień jeszcze nie była uruchamiana.")
    rec.call("list_sources", {"kind": "tv_accessibility"}, expect_ok=False,
             description="Listy udogodnień przed analizą.")

    a11y_mod = sys.modules["fixturepack_a11y.entry"]
    gate = threading.Event()
    a11y_mod.GATE["event"] = gate
    started = rec.call("a11y_index_start", variant="running", description="Rozpoczęcie analizy udogodnień.")
    _wait_for(lambda: a11y_mod.CALLS["get_schedule"] >= 4)  # 4 wątki rozgrzewania czekają
    rec.call("a11y_index_status", {"job_id": started["job_id"]}, variant="running", description="Analiza w toku.")
    rec.call("a11y_index_cancel", {"job_id": started["job_id"]}, description="Anulowanie analizy.")
    gate.set()
    a11y_mod.GATE["event"] = None
    rec.call("a11y_index_status", {"job_id": started["job_id"], "wait_ms": 5000}, variant="cancelled",
             description="Analiza anulowana.")
    second = rec.call("a11y_index_start", description="Ponowne rozpoczęcie analizy.")
    rec.call("a11y_index_status", {"job_id": second["job_id"], "wait_ms": 5000},
             description="Analiza zakończona (z czekaniem do 5 s).")
    rec.call("a11y_index_status", {"job_id": "a11y_index-99"}, expect_ok=False, description="Nieznane zadanie.")
    rec.call("list_sources", {"kind": "tv_accessibility"}, variant="tv_accessibility",
             description="Stacje z udogodnieniami (według filtrów).")
    rec.call("list_days", {"kind": "tv_accessibility"}, variant="tv_accessibility",
             description="Dni z udogodnieniami.")
    a11y_source = {"provider_id": "tvp", "id": "tvp1", "name": "TVP 1"}
    rec.call("days_for_source", {"kind": "tv_accessibility", "source": a11y_source}, variant="tv_accessibility",
             description="Dni stacji z udogodnieniami.")
    rec.call("sources_for_day", {"kind": "tv_accessibility", "day": today.isoformat()}, variant="tv_accessibility",
             description="Stacje z udogodnieniami w danym dniu.")
    rec.call("get_schedule", {"kind": "tv_accessibility", "source": a11y_source, "day": today.isoformat()},
             variant="tv_accessibility", description="Ramówka po filtrach udogodnień.")
    rec.call("set_settings", {"tv_accessibility_filters": {"ad": True, "jm": False, "n": False}},
             description="Zapis filtrów udogodnień.")
    rec.call("get_schedule", {"kind": "tv_accessibility", "source": a11y_source, "day": today.isoformat()},
             variant="tv_accessibility-filtered", description="Żadna pozycja nie spełnia filtrów.")
    rec.call("set_settings", {"tv_accessibility_filters": {"ad": True, "jm": True, "n": True}},
             variant="restore", description="Przywrócenie filtrów.")

    # --- wyszukiwanie --------------------------------------------------------------
    hub = FakeHub(web, api_key=FAKE_API_KEY)
    hub.rows = [
        hub_row(5004, "tv", "teleman", "TVP-1", "TVP 1", today.isoformat(), "19:30", "Wiadomości",
                subtitle="magazyn informacyjny", details_ref="/tv/Wiadomosci-1001"),
        hub_row(5003, "tv_accessibility", "tvp", "tvp1", "TVP 1", today.isoformat(), "19:30", "Wiadomości",
                accessibility=("N", "JM")),
        hub_row(5002, "radio", "polskieradio", "jedynka", "Polskie Radio Jedynka", tomorrow.isoformat(), "07:00",
                "Wiadomości poranne", details_summary="Serwis informacyjny."),
        hub_row(5001, "archive", "fandom-archive", "TVP 1", "TVP 1", "1995-03-01", "19:30", "Wiadomości dawne"),
    ] + [
        hub_row(4000 - i, "tv", "teleman", "TVP-Info", "TVP Info", date.fromordinal(today.toordinal() + i % 2).isoformat(),
                f"{6 + i // 6 % 18:02d}:{i * 10 % 60:02d}", f"Wiadomości {i:03d}")
        for i in range(100)
    ]
    hub.details[("teleman", "/tv/Wiadomosci-1001")] = "Najważniejsze wydarzenia dnia w kraju i na świecie."
    rec.call("search", {"query": " "}, variant="empty-query", description="Pusta fraza: bez wyszukiwania.")
    found = rec.call("search", {"query": "wiadomości"}, description="Wyszukiwanie online, pierwsza strona.")
    rec.call("search_more", {"search_id": found["search_id"]}, description="Pokaż więcej (następna strona).")
    tv_result_source = next(s for s in found["sources"] if s["id"] == "TVP-1" and s["kind"] == "tv")
    pair = rec.call("search_schedule", {"search_id": found["search_id"], "source": tv_result_source,
                                        "day": today.isoformat()}, description="Wyniki dla stacji i dnia.")
    rec.call("search_details", {"item": pair["items"][0]}, description="Szczegóły wyniku z serwera.")
    a11y_result_source = next(s for s in found["sources"] if s["kind"] == "tv_accessibility")
    a11y_pair = rec.call("search_schedule", {"search_id": found["search_id"], "source": a11y_result_source,
                                             "day": today.isoformat()}, variant="a11y",
                         description="Wynik z udogodnieniami (bez skrótu i odnośnika).")
    rec.call("search_details", {"item": a11y_pair["items"][0]}, variant="local",
             description="Szczegóły bez tekstu z serwera: podtytuł i udogodnienia.")
    hub.search_error = requests.ConnectionError("brak sieci")
    rec.call("search", {"query": "wiadomości"}, variant="local", description="Błąd serwera: wyniki z lokalnego indeksu.")
    with mp.context() as m:
        def locked(*_a: Any, **_k: Any) -> Any:
            raise sqlite3.OperationalError("database is locked")

        m.setattr(bridge._runtime.search_index, "search", locked)  # noqa: SLF001
        rec.call("search", {"query": "wiadomości"}, expect_ok=False, description="Błąd lokalnej bazy indeksu.")
    rec.call("search_more", {"search_id": "search-99"}, expect_ok=False, description="Wyszukiwanie wygasło.")
    # Krok 18: wyniki ze stacją sportową (przełącznik „Pokaż tylko programy na żywo” w Szukaj).
    # Jutro 20:45 w TVP Sport to transmisja z `live_sport`; pozostałe pozycje nie są na tej liście.
    hub.search_error = None
    hub.rows = [
        hub_row(6003, "tv", "teleman", "TVP-Sport", "TVP Sport", tomorrow.isoformat(), "20:45",
                "Piłka nożna: Liga Mistrzów", subtitle="transmisja", details_ref="/tv/Liga-2002"),
        hub_row(6002, "tv", "teleman", "TVP-Sport", "TVP Sport", tomorrow.isoformat(), "23:00",
                "Magazyn Ligi Mistrzów", subtitle="magazyn sportowy"),
        hub_row(6001, "tv", "teleman", "TVP-Sport", "TVP Sport", today.isoformat(), "10:00",
                "Liga Mistrzów: skróty", subtitle="magazyn sportowy"),
        hub_row(6000, "tv", "teleman", "Polsat", "Polsat", tomorrow.isoformat(), "20:00",
                "Liga Mistrzów: studio", subtitle="magazyn sportowy"),
    ]
    sport = rec.call("search", {"query": "mistrzów"}, variant="sport",
                     description="Wyniki ze stacją sportową (krok 18, filtr na żywo w Szukaj).")
    sport_source = next(s for s in sport["sources"] if s["id"] == "TVP-Sport")
    rec.call("search_schedule", {"search_id": sport["search_id"], "source": sport_source,
                                 "day": tomorrow.isoformat()}, variant="sport-jutro",
             description="Wyniki stacji sportowej: transmisja na żywo i magazyn.")
    rec.call("search_schedule", {"search_id": sport["search_id"], "source": sport_source,
                                 "day": today.isoformat()}, variant="sport-dzis",
             description="Wyniki stacji sportowej bez transmisji na żywo.")

    # --- archiwum ------------------------------------------------------------------
    rec.call("archive_years", description="Lata archiwum i nazwy miesięcy.")
    rec.call("archive_days_in_month", {"year": 1995, "month": 3}, description="Dni archiwum w miesiącu.")
    archive_sources = rec.call("archive_sources_for_day", {"day": "1995-03-01"},
                               description="Stacje archiwum w danym dniu.")["sources"]
    rec.call("archive_schedule", {"source": archive_sources[0], "day": "1995-03-01"},
             description="Programy archiwalne z tytułem i szczegółami.")

    # --- zgłoszenia, logi i utrzymanie -----------------------------------------------
    mp.setattr(feedback, "collect", _example_diagnostics(feedback.collect))
    rec.call("diagnostics", description="Diagnostyka bez danych osobowych.")
    rec.call("feedback_prepare", {"kind": "bug", "title": "Brak ramówki Radia 357",
                                  "description": "Po wybraniu stacji lista programów jest pusta.",
                                  "email": "uzytkownik@example.com", "include_log": True},
             description="Zgłoszenie błędu z logiem do arkusza udostępniania.")
    rec.call("feedback_prepare", {"kind": "suggestion", "title": "", "description": "Opis"}, expect_ok=False,
             description="Pusty tytuł zgłoszenia.")
    rec.call("log_path", description="Pliki logów.")
    with mp.context() as m:
        def broken_status() -> Any:
            raise KeyError("kinds")

        m.setattr(bridge._runtime, "providers_status", broken_status)  # noqa: SLF001
        rec.call("providers_status", expect_ok=False, description="Nieoczekiwany błąd w kodzie mostu.")
    rec.call("clear_cache", description="Wyczyszczenie cache i lokalnego indeksu.")


def _rename_pack(release: Any, kind: str, package: str) -> None:
    """Paczki przykładów mają własne nazwy pakietów, żeby nie mieszać się z testami."""
    import hashlib
    import zipfile

    asset = release.root / f"{kind}_providers.zip"
    old_package = {"tv": "fakepack_tv", "radio": "fakepack_radio", "archive": "fakepack_archive",
                   "tv_accessibility": "fakepack_a11y"}[kind]
    with zipfile.ZipFile(asset) as zf:
        files = {name: zf.read(name) for name in zf.namelist()}
    renamed: dict[str, bytes] = {}
    for name, data in files.items():
        new_name = name.replace(old_package, package)
        if name.endswith("pack.json"):
            data = data.replace(old_package.encode(), package.encode())
        renamed[new_name] = data
    with zipfile.ZipFile(asset, "w") as zf:
        for name in sorted(renamed):
            info = zipfile.ZipInfo(name, date_time=(2026, 12, 8, 12, 0, 0))
            zf.writestr(info, renamed[name])
    latest = json.loads(release.latest_json)
    latest["packs"][kind]["sha256"] = hashlib.sha256(asset.read_bytes()).hexdigest()
    release.latest_json = json.dumps(latest)


def _wait_for(condition: Callable[[], bool], timeout: float = 10.0) -> None:
    deadline = time_module.monotonic() + timeout
    while not condition():
        if time_module.monotonic() > deadline:
            raise RuntimeError("Przekroczono czas oczekiwania w scenariuszu przykładów.")
        time_module.sleep(0.01)


def _example_diagnostics(original: Callable[[Any], dict[str, Any]]) -> Callable[[Any], dict[str, Any]]:
    def collect(rt: Any) -> dict[str, Any]:
        diag = original(rt)
        diag["os"] = dict(EXAMPLE_ENV["os"])
        diag["python"] = {"python_version": EXAMPLE_ENV["python_version"], "implementation": "CPython"}
        diag["locale"] = {"locale": ["pl_PL", "UTF-8"], "preferred_encoding": "UTF-8", "tzname": ["CET", "CEST"]}
        diag["libraries"] = {
            "bs4": EXAMPLE_ENV["bs4_version"],
            "requests": EXAMPLE_ENV["requests_version"],
            "lxml_shim_active": True,
        }
        return diag

    return collect


# --- porządkowanie odpowiedzi ---------------------------------------------------------

_LOG_NAME = re.compile(r"programista-\d{8}-\d{6}(?:-\d+)?\.log")
_REPORT_NAME = re.compile(r"zgloszenie-\d{8}-\d{6}(?:-\d+)?")
_FIXED_INTS = {"elapsed_ms": 1234, "size_bytes": 4096}


def _normalize(value: Any, work: Path, key: str | None = None) -> Any:
    if isinstance(value, dict):
        out = {}
        for k, v in value.items():
            if k == "details" and isinstance(v, str) and v.startswith("Traceback"):
                out[k] = TRACEBACK_PLACEHOLDER
            elif k in _FIXED_INTS and isinstance(v, (int, float)) and not isinstance(v, bool):
                # Czas i rozmiar zależą od maszyny; typ (całkowita / z ułamkiem) zostaje.
                out[k] = _FIXED_INTS[k] if isinstance(v, int) else _FIXED_INTS[k] / 10
            else:
                out[k] = _normalize(v, work, k)
        return out
    if isinstance(value, list):
        return [_normalize(v, work, key) for v in value]
    if isinstance(value, str):
        text = value
        prefixes = [str(work / "app"), str(work)]
        for prefix in prefixes:
            escaped = prefix.replace("\\", "\\\\")
            if escaped in text or prefix in text:
                target = APP_CONTAINER if prefix == str(work / "app") else APP_CONTAINER + "/tmp"
                text = text.replace(escaped, target).replace(prefix, target)
        if APP_CONTAINER in text:
            text = text.replace("\\\\", "/").replace("\\", "/")
        text = _LOG_NAME.sub("programista-20261208-120000.log", text)
        text = _REPORT_NAME.sub("zgloszenie-20261208-120000", text)
        return text
    return value


def _normalize_entry(name: str, entry: dict[str, Any], work: Path) -> dict[str, Any]:
    entry = _normalize(entry, work)
    response = entry["response"]
    if name == "ping":
        result = response["result"]
        for field in (
            "python_version", "python", "platform", "machine", "os", "sys_path", "ssl_cert_file",
            "bs4_version", "requests_version",
        ):
            result[field] = EXAMPLE_ENV[field]
        result["ssl_cert_file_set_by_bridge"] = True
        result["lxml_shim_active"] = True
        result["real_lxml_available"] = False
        result["dont_write_bytecode"] = False
        for module in result["modules"]:
            module["ok"] = True
            module["detail"] = EXAMPLE_ENV["modules"][module["name"]]
    if name == "feedback_prepare":
        log = response["result"]["log"]
        log["original_bytes"] = log["bytes"] = 2048
    return entry


def generate(out_dir: Path) -> list[str]:
    """Generuje komplet przykładów do `out_dir` (katalog jest tworzony od nowa)."""
    from programista_bridge import bridge

    saved_path = list(sys.path)
    rec = Recorder()
    with tempfile.TemporaryDirectory(prefix="programista-fixtures-") as tmp:
        work = Path(tmp).resolve()
        mp = pytest.MonkeyPatch()
        try:
            bridge._reset_for_tests()  # noqa: SLF001
            _freeze_dates(mp)
            _scenario(rec, work, mp)
        finally:
            bridge._reset_for_tests()  # noqa: SLF001
            mp.undo()
            sys.path[:] = saved_path
            for name in list(sys.modules):
                if name.split(".")[0] in FIXTURE_PACKAGES:
                    del sys.modules[name]
        normalized = {name: _normalize_entry(name, entry, work) for name, entry in rec.files.items()}

    if out_dir.exists():
        for path in out_dir.glob("*.json"):
            path.unlink()
    out_dir.mkdir(parents=True, exist_ok=True)
    written = []
    for name, entry in normalized.items():
        _write_json(out_dir / f"{name}.json", entry)
        written.append(f"{name}.json")
    index = {
        "bridge_api_version": bridge.BRIDGE_API_VERSION,
        "today": FIXED_TODAY.isoformat(),
        "generator": "ios/python/generate_fixtures.py",
        "fixtures": rec.entries,
    }
    _write_json(out_dir / INDEX_FILE, index)
    written.append(INDEX_FILE)
    return sorted(written)


def _write_json(path: Path, data: Any) -> None:
    text = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    path.write_text(text, encoding="utf-8", newline="\n")


def compare(expected_dir: Path, actual_dir: Path) -> list[str]:
    """Różnice między katalogami przykładów (pliki JSON, końce wierszy bez znaczenia)."""
    def files(directory: Path) -> dict[str, str]:
        return {
            p.name: p.read_text(encoding="utf-8").replace("\r\n", "\n")
            for p in sorted(directory.glob("*.json"))
        }

    expected, actual = files(expected_dir), files(actual_dir)
    problems = [f"brak pliku: {n}" for n in sorted(set(actual) - set(expected))]
    problems += [f"zbędny plik: {n}" for n in sorted(set(expected) - set(actual))]
    for name in sorted(set(expected) & set(actual)):
        if expected[name] != actual[name]:
            diff = difflib.unified_diff(
                expected[name].splitlines(), actual[name].splitlines(), "repozytorium", "teraz", lineterm="", n=1
            )
            problems.append(f"inna treść: {name}\n" + "\n".join(list(diff)[:20]))
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--out", type=Path, default=FIXTURES_DIR, help="katalog docelowy")
    parser.add_argument("--check", action="store_true", help="tylko porównaj z plikami w repozytorium")
    args = parser.parse_args(argv)
    if args.check:
        with tempfile.TemporaryDirectory(prefix="programista-fixtures-check-") as tmp:
            generate(Path(tmp))
            problems = compare(args.out, Path(tmp))
        for problem in problems:
            print(problem)
        print("Przykłady aktualne." if not problems else f"Różnic: {len(problems)}.")
        return 1 if problems else 0
    written = generate(args.out)
    print(f"Zapisano {len(written)} plików w {args.out}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
