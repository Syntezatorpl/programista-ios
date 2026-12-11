"""Atrapy dla testów mostu: sieć bez sieci i „wydanie” paczek dostawców.

- `FakeWeb` podstawia `requests.Session.get/post`, więc działa cała logika
  `HttpClient` rdzenia (klucze cache, czasy ważności, `force_refresh`, nagłówki),
  a testy liczą prawdziwe zapytania i widzą wysłany User-Agent.
- `FakeRelease` buduje w katalogu tymczasowym paczki ZIP w formacie wydań
  `michaldziwisz/programista-providers` (`latest.json` + ZIP z `pack.json`).
- `FakeHub` udaje serwer wyszukiwania autora (`/register`, `/search`, `/details`)
  na trasach `FakeWeb` — testy nigdy nie łączą się z prawdziwym serwerem.
"""

from __future__ import annotations

import hashlib
import json
import shutil
import zipfile
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import pytest
import requests

from tvguide_app.core.http import HttpClient
from tvguide_app.core.provider_packs.updater import ProviderPackUpdater

REPO_ROOT = Path(__file__).resolve().parents[1]
AUTHOR_FIXTURES = REPO_ROOT / "tests" / "fixtures"  # próbki autora: tylko do odczytu

TELEMAN = "https://www.teleman.pl"
PR_MULTISCHEDULE = (
    "https://www.polskieradio.pl/Portal/Schedule/AjaxPages/AjaxGetMultiScheduleView.aspx"
)
PR_DETAILS = "https://www.polskieradio.pl/Portal/Schedule/AjaxPages/AjaxGetProgrammeDetails.aspx"

FAKE_PACKAGES = ("fakepack_tv", "fakepack_radio", "fakepack_archive", "fakepack_a11y")

Body = str | Exception | Callable[[str, dict[str, Any] | None], "str | Exception"]


@dataclass
class Request:
    method: str
    url: str
    data: dict[str, Any] | None
    user_agent: str | None
    json: Any = None
    headers: dict[str, str] = field(default_factory=dict)


@dataclass
class FakeWeb:
    routes: dict[tuple[str, str], tuple[int, Body]] = field(default_factory=dict)
    requests: list[Request] = field(default_factory=list)

    def route(self, url: str, body: Body, *, method: str = "GET", status: int = 200) -> None:
        self.routes[(method, url)] = (status, body)

    def install(self, monkeypatch: pytest.MonkeyPatch) -> FakeWeb:
        web = self

        def fake_get(session, url, **kwargs):  # noqa: ARG001 - sygnatura requests
            return web._respond(session, "GET", url, None, headers=kwargs.get("headers"))

        def fake_post(session, url, data=None, **kwargs):
            return web._respond(
                session, "POST", url, data, json_body=kwargs.get("json"), headers=kwargs.get("headers")
            )

        monkeypatch.setattr(requests.Session, "get", fake_get)
        monkeypatch.setattr(requests.Session, "post", fake_post)
        return self

    def count(self, url_part: str, *, method: str | None = None) -> int:
        return sum(
            1
            for r in self.requests
            if url_part in r.url and (method is None or r.method == method)
        )

    def _respond(
        self,
        session,
        method: str,
        url: str,
        data: dict[str, Any] | None,
        *,
        json_body: Any = None,
        headers: dict[str, str] | None = None,
    ):
        self.requests.append(
            Request(
                method,
                url,
                dict(data) if data else None,
                session.headers.get("User-Agent"),
                json=json_body,
                headers=dict(headers or {}),
            )
        )
        entry = self.routes.get((method, url))
        if entry is None:
            raise requests.ConnectionError(f"brak trasy w testach: {method} {url}")
        status, body = entry
        if callable(body):
            body = body(url, json_body if json_body is not None else data)
        if isinstance(body, tuple):  # trasa wyliczana może zmienić kod odpowiedzi
            status, body = body
        if isinstance(body, Exception):
            raise body
        if isinstance(body, (dict, list)):
            body = json.dumps(body, ensure_ascii=False)
        response = requests.Response()
        response.status_code = status
        response.reason = "OK" if status < 400 else "Błąd"
        response.url = url
        response._content = body.encode("utf-8")  # noqa: SLF001 - odpowiedź z treścią
        response.headers["Content-Type"] = "text/html; charset=utf-8"
        response.encoding = "utf-8"
        return response


# --- strony Teleman i Polskiego Radia (format jak w testach autora) -------------


def teleman_station_html(rows: list[tuple[str, str, str, str | None]]) -> str:
    """`rows`: (godzina, tytuł, href, opis) → strona stacji Teleman."""
    items = []
    for i, (start, title, href, summary) in enumerate(rows, start=1):
        desc = f"<p>{summary}</p>" if summary else ""
        items.append(
            f'<li id="prog{i}"><em>{start}</em><div class="detail">'
            f'<a href="{href}">{title}</a><p class="genre">serial</p>{desc}</div></li>'
        )
    return f'<html><body><ul class="stationItems">{"".join(items)}</ul></body></html>'


def teleman_show_html(description: str, episode: str | None = None) -> str:
    parts = [f'<div class="section"><h2>Opis</h2><p>{description}</p></div>']
    if episode:
        parts.append(f'<div class="section"><h2>W tym odcinku</h2><p>{episode}</p></div>')
    return f"<html><body>{''.join(parts)}</body></html>"


def pr_multischedule_html(day_iso: str, channels: list[list[tuple[str, str, str]]]) -> str:
    """Kanały w kolejności `PR_CHANNELS`; pozycja: (godzina, tytuł, id programu)."""
    containers = []
    for idx, items in enumerate(channels, start=1):
        lis = "".join(
            f"<li class='programmeLi'><a onclick=\"showProgrammeDetails('{idx}','{pid}','{start}','{day_iso}')\">"
            f'<span class="sTime">{start}</span><span class="desc">{title}</span></a></li>'
            for start, title, pid in items
        )
        containers.append(f'<div class="scheduleViewContainer"><ul class="scheduleView">{lis}</ul></div>')
    return f"<html><body>{''.join(containers)}</body></html>"


def pr_details_html(start: str, title: str, lead: str, description: str) -> str:
    return f"""
    <div class="popupScheduleContent">
      <span id="programmeDetails_lblProgrammeStartTime">{start}</span>
      <span id="programmeDetails_lblProgrammeTitle">{title}</span>
      <span id="programmeDetails_lblProgrammeLead">{lead}</span>
      <span id="programmeDetails_lblProgrammeDescription"><p>{description}</p></span>
    </div>
    """


# --- paczki dostawców -----------------------------------------------------------

RADIO_MODULE = '''
from datetime import date, timedelta

from tvguide_app.core.models import ProviderId, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider


class FakeRadio(ScheduleProvider):
    def __init__(self, http, pid, names):
        self._http = http
        self._pid = pid
        self._names = names

    @property
    def provider_id(self):
        return self._pid

    @property
    def display_name(self):
        return "Radio testowe"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId(self._pid), SourceId(n), n) for n in self._names]

    def list_days(self, *, force_refresh=False):
        today = date.today()
        return [today - timedelta(days=1), today, today + timedelta(days=1)]

    def get_schedule(self, source, day, *, force_refresh=False):
        return []

    def get_item_details(self, item, *, force_refresh=False):
        return ""


def get_providers(http):
    return [
        FakeRadio(http, "fake-a", ["Stacja A1", "Stacja A2", "Stacja A3", "Stacja A4"]),
        FakeRadio(http, "fake-b", ["Stacja B1", "Stacja B2", "Stacja B3", "Stacja B4"]),
    ]
'''

# Radio z różnymi dniami u różnych dostawców (reguły dni per dostawca i „od dziś”).
# Liczniki wywołań są w module, bo `load_installed` tworzy nowe obiekty dostawców.
RADIO_DAYS_MODULE = '''
from datetime import date, time, timedelta

from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider

CALLS = {"list_days": 0, "get_schedule": 0, "get_item_details": 0}
FORCE = []  # (metoda, force_refresh) — sprawdzenie, że most przekazuje flagę
SEEN_DETAILS = []


class DaysRadio(ScheduleProvider):
    def __init__(self, http, pid, names, offsets):
        self._http = http
        self._pid = pid
        self._names = names
        self._offsets = offsets

    @property
    def provider_id(self):
        return self._pid

    @property
    def display_name(self):
        return f"Radio {self._pid}"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId(self._pid), SourceId(f"{self._pid}:{n}"), n) for n in self._names]

    def list_days(self, *, force_refresh=False):
        CALLS["list_days"] += 1
        FORCE.append(("list_days", force_refresh))
        today = date.today()
        return [today + timedelta(days=o) for o in self._offsets]

    def get_schedule(self, source, day, *, force_refresh=False):
        CALLS["get_schedule"] += 1
        FORCE.append(("get_schedule", force_refresh))
        if self._pid == "radio-zepsute":
            raise RuntimeError("Serwis stacji zmienił układ strony.")
        return [
            ScheduleItem(
                provider_id=ProviderId(self._pid),
                source=source,
                day=day,
                start_time=time(6, 0),
                end_time=time(9, 0),
                title=f"Poranek w {source.name}",
                subtitle="magazyn",
                details_ref=f"{source.id}|{day.isoformat()}|0600",
                details_summary="Krótki opis.",
                accessibility=(),
            ),
            ScheduleItem(
                provider_id=ProviderId(self._pid),
                source=source,
                day=day,
                start_time=time(9, 0),
                end_time=None,
                title="Muzyka nocą",
                subtitle=None,
                details_ref=None,
                details_summary=None,
                accessibility=(),
            ),
        ]

    def get_item_details(self, item, *, force_refresh=False):
        CALLS["get_item_details"] += 1
        FORCE.append(("get_item_details", force_refresh))
        SEEN_DETAILS.append(item)
        return f"Pełny opis: {item.title} ({item.source.name}, {item.day.isoformat()}, {item.details_ref})"


def get_providers(http):
    return [
        DaysRadio(http, "radio-przeszle", ["Wczorajsza"], [-3, -2, -1]),
        DaysRadio(http, "radio-a", ["Alfa", "Beta"], [-1, 0, 1]),
        DaysRadio(http, "radio-b", ["Gamma"], [2, 3]),
        DaysRadio(http, "radio-zepsute", ["Zepsuta"], [0]),
    ]
'''

# Radio, które ma tylko dni z przeszłości: lista dni radia ma wtedy sam dzień dzisiejszy.
RADIO_PAST_ONLY_MODULE = RADIO_DAYS_MODULE.replace(
    'DaysRadio(http, "radio-a", ["Alfa", "Beta"], [-1, 0, 1]),', ""
).replace('DaysRadio(http, "radio-b", ["Gamma"], [2, 3]),', "").replace(
    'DaysRadio(http, "radio-zepsute", ["Zepsuta"], [0]),', ""
)

TV_MODULE = '''
from tvguide_app.core.models import ProviderId, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider


class FakeTv(ScheduleProvider):
    def __init__(self, http):
        self._http = http

    @property
    def provider_id(self):
        return "fake-tv"

    @property
    def display_name(self):
        return "TV testowa"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId("fake-tv"), SourceId("t1"), "Kanał testowy")]

    def list_days(self, *, force_refresh=False):
        return []

    def get_schedule(self, source, day, *, force_refresh=False):
        return []

    def get_item_details(self, item, *, force_refresh=False):
        return ""


def get_providers(http):
    return [FakeTv(http)]
'''

# TV z udogodnieniami w pozycjach (kształt pola `accessibility`).
TV_A11Y_ITEMS_MODULE = '''
from datetime import date, time, timedelta

from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider


class A11yTv(ScheduleProvider):
    def __init__(self, http):
        self._http = http

    @property
    def provider_id(self):
        return "tv-udogodnienia"

    @property
    def display_name(self):
        return "TV z udogodnieniami"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId("tv-udogodnienia"), SourceId("k1"), "Kanał z napisami")]

    def list_days(self, *, force_refresh=False):
        today = date.today()
        return [today + timedelta(days=i) for i in range(3)]

    def get_schedule(self, source, day, *, force_refresh=False):
        return [
            ScheduleItem(
                provider_id=ProviderId("tv-udogodnienia"),
                source=source,
                day=day,
                start_time=time(19, 30),
                end_time=time(20, 5, 30),
                title="Wiadomości",
                subtitle="magazyn informacyjny",
                details_ref="w-1930",
                details_summary=None,
                accessibility=("AD", "JM", "N"),
            )
        ]

    def get_item_details(self, item, *, force_refresh=False):
        return f"{item.title}: {','.join(item.accessibility)} {item.start_time} {item.end_time}"


def get_providers(http):
    return [A11yTv(http)]
'''

ARCHIVE_MODULE = '''
from datetime import date, time

from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.archive_base import ArchiveProvider

CALLS = {"list_days_in_month": 0, "list_sources_for_day": 0, "get_schedule": 0}


class FakeArchive(ArchiveProvider):
    def __init__(self, http):
        self._http = http

    @property
    def provider_id(self):
        return "fake-archive"

    @property
    def display_name(self):
        return "Archiwum testowe"

    def list_years(self):
        return [1995, 1996]

    def list_days_in_month(self, year, month, *, force_refresh=False):
        CALLS["list_days_in_month"] += 1
        if (year, month) == (1995, 3):
            return [date(1995, 3, 1), date(1995, 3, 2)]
        return []

    def list_sources_for_day(self, day, *, force_refresh=False):
        CALLS["list_sources_for_day"] += 1
        if day.year == 1990:
            raise RuntimeError("Nie znaleziono strony dnia w archiwum.")
        return [
            Source(ProviderId("fake-archive"), SourceId("TVP 1"), "TVP 1"),
            Source(ProviderId("fake-archive"), SourceId("TVP 2"), "TVP 2"),
        ]

    def get_schedule(self, source, day, *, force_refresh=False):
        CALLS["get_schedule"] += 1
        rows = [
            (time(16, 0), "Teleranek", "program dla dzieci", "program dla dzieci"),
            (time(19, 30), "Dziennik Telewizyjny", None, "Wydanie główne."),
            (time(20, 0), "Teatr Telewizji", "spektakl", "Na podstawie powieści."),
            (None, "Zakończenie programu", None, None),
            (None, "", None, None),
        ]
        return [
            ScheduleItem(
                provider_id=ProviderId("fake-archive"),
                source=source,
                day=day,
                start_time=start,
                end_time=None,
                title=title,
                subtitle=subtitle,
                details_ref=None,
                details_summary=summary,
            )
            for start, title, subtitle, summary in rows
        ]


def get_providers(http):
    return [FakeArchive(http)]
'''

# TV z udogodnieniami: dwóch dostawców z różnymi dniami (dni per dostawca) i różnymi
# udogodnieniami w parach stacja×dzień. Dni liczone od `clock.today()` (generator
# przykładowych odpowiedzi ustala stałą datę). `FAIL` — pary, w których dostawca
# zgłasza błąd (para „nieznana”), `GATE` — wstrzymanie pobierania (test anulowania).
A11Y_MODULE = '''
import threading
from datetime import time, timedelta

from programista_bridge import clock
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider

CALLS = {"list_days": 0, "get_schedule": 0, "get_item_details": 0}
SCHEDULE_THREADS = set()
FAIL = set()  # (id stacji, przesunięcie dnia)
GATE = {"event": None, "started": threading.Event()}

SCHEDULES = {
    "tvp1": {
        0: [("19:30", "Wiadomości", ("N", "JM")), ("20:05", "Pogoda", ())],
        1: [("20:00", "Film fabularny", ("AD", "N"))],
        2: [("08:00", "Teleranek", ())],
    },
    "tvp2": {
        0: [("21:00", "Serial obyczajowy", ("AD",))],
        1: [("09:00", "Pytanie na śniadanie", ())],
        2: [("10:00", "Koncert", ("N",))],
    },
    "polsat": {
        1: [("18:50", "Wydarzenia", ("JM",))],
        2: [("20:00", "Kabaret", ())],
        3: [("12:00", "Magazyn", ("N",))],
    },
}


class A11yProvider(ScheduleProvider):
    def __init__(self, http, pid, name, sources, offsets):
        self._http = http
        self._pid = pid
        self._name = name
        self._sources = sources
        self._offsets = offsets

    @property
    def provider_id(self):
        return self._pid

    @property
    def display_name(self):
        return self._name

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId(self._pid), SourceId(sid), name) for sid, name in self._sources]

    def list_days(self, *, force_refresh=False):
        CALLS["list_days"] += 1
        today = clock.today()
        return [today + timedelta(days=o) for o in self._offsets]

    def get_schedule(self, source, day, *, force_refresh=False):
        CALLS["get_schedule"] += 1
        SCHEDULE_THREADS.add(threading.current_thread().name)
        GATE["started"].set()
        gate = GATE["event"]
        if gate is not None:
            gate.wait(10)
        offset = (day - clock.today()).days
        if (str(source.id), offset) in FAIL:
            raise RuntimeError("Serwis stacji nie odpowiada.")
        rows = SCHEDULES.get(str(source.id), {}).get(offset, [])
        out = []
        for start, title, features in rows:
            hh, mm = start.split(":")
            out.append(
                ScheduleItem(
                    provider_id=ProviderId(self._pid),
                    source=source,
                    day=day,
                    start_time=time(int(hh), int(mm)),
                    end_time=None,
                    title=title,
                    subtitle="program",
                    details_ref=f"{source.id}/{day.isoformat()}/{start}",
                    details_summary=None,
                    accessibility=tuple(features),
                )
            )
        return out

    def get_item_details(self, item, *, force_refresh=False):
        CALLS["get_item_details"] += 1
        return f"Opis programu „{item.title}”."


def get_providers(http):
    return [
        A11yProvider(http, "tvp", "TVP", [("tvp1", "TVP 1"), ("tvp2", "TVP 2")], [0, 1, 2]),
        A11yProvider(http, "polsat", "Polsat", [("polsat", "Polsat")], [1, 2, 3]),
    ]
'''

BROKEN_MODULE = '''
raise RuntimeError("celowo zepsuta paczka")
'''


def _build_pack(root: Path, kind: str, version: str, package: str, module_source: str) -> Path:
    pack_dir = root / f"{kind}-src" / f"{package}-{version}"
    (pack_dir / package).mkdir(parents=True)
    (pack_dir / package / "__init__.py").write_text("", encoding="utf-8")
    (pack_dir / package / "entry.py").write_text(module_source, encoding="utf-8")
    manifest = {
        "schema": 1,
        "kind": kind,
        "version": version,
        "package": package,
        "entrypoint": f"{package}.entry:get_providers",
        "provider_api_version": 1,
        "min_app_version": "0.1.0",
    }
    (pack_dir / "pack.json").write_text(json.dumps(manifest), encoding="utf-8")
    zip_path = root / f"{kind}_providers.zip"
    with zipfile.ZipFile(zip_path, "w") as zf:
        for file in sorted(pack_dir.rglob("*")):
            zf.write(file, file.relative_to(pack_dir.parent))
    return zip_path


class FakeRelease:
    """Lokalne „wydanie” paczek dostawców podstawione pod HttpClient i ProviderPackUpdater."""

    def __init__(
        self,
        root: Path,
        *,
        radio_module: str = RADIO_MODULE,
        tv_module: str = TV_MODULE,
        a11y_module: str | None = None,
        archive_module: str = ARCHIVE_MODULE,
        version: str = "9.9.1",
    ) -> None:
        self.root = root
        self.downloads: list[str] = []
        root.mkdir(parents=True, exist_ok=True)
        assets = {
            "tv": _build_pack(root, "tv", version, "fakepack_tv", tv_module),
            "radio": _build_pack(root, "radio", version, "fakepack_radio", radio_module),
            "archive": _build_pack(root, "archive", version, "fakepack_archive", archive_module),
        }
        if a11y_module is not None:
            assets["tv_accessibility"] = _build_pack(
                root, "tv_accessibility", version, "fakepack_a11y", a11y_module
            )
        packs = {
            kind: {
                "version": version,
                "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                "asset": path.name,
            }
            for kind, path in assets.items()
        }
        self.latest_json = json.dumps({"schema": 1, "provider_api_version": 1, "packs": packs})

    def install(self, monkeypatch: pytest.MonkeyPatch, web: FakeWeb | None = None) -> None:
        """Bez `web`: podstawia `HttpClient.get_text` (tylko `latest.json`, reszta to brak sieci).

        Z `web`: `latest.json` jest trasą w `FakeWeb`, a pozostałe zapytania obsługuje `web`.
        """
        release = self

        def fake_download(self, url, dest):  # noqa: ARG001
            release.downloads.append(url)
            shutil.copyfile(release.root / url.rsplit("/", 1)[-1], dest)

        monkeypatch.setattr(ProviderPackUpdater, "_download", fake_download)
        if web is not None:
            web.route(
                "https://github.com/michaldziwisz/programista-providers/releases/latest/download/latest.json",
                lambda _url, _data: release.latest_json,
            )
            return

        def fake_get_text(self, url, **kwargs):  # noqa: ARG001 - sygnatura jak w rdzeniu
            if url.endswith("/latest.json"):
                return release.latest_json
            raise requests.ConnectionError(f"brak sieci w testach: {url}")

        monkeypatch.setattr(HttpClient, "get_text", fake_get_text)


# --- serwer wyszukiwania autora (atrapa) -----------------------------------------

HUB = "https://tyflo.eu.org/programista/api"
HUB_KEY_HEADER = "X-Programista-Key"


def hub_row(
    item_id: int,
    kind: str,
    provider_id: str,
    source_id: str,
    source_name: str,
    day: str,
    start: str,
    title: str,
    *,
    subtitle: str | None = None,
    details_ref: str | None = None,
    details_summary: str | None = None,
    accessibility: tuple[str, ...] = (),
) -> dict[str, Any]:
    """Wiersz odpowiedzi `/search` w formacie serwera (godzina jako `GG:MM:SS`)."""
    return {
        "item_id": item_id,
        "kind": kind,
        "provider_id": provider_id,
        "source_id": source_id,
        "source_name": source_name,
        "day": day,
        "start_time": f"{start}:00" if start else "",
        "title": title,
        "subtitle": subtitle,
        "details_ref": details_ref,
        "details_summary": details_summary,
        "accessibility": list(accessibility),
    }


class FakeHub:
    """Serwer wyszukiwania na trasach `FakeWeb`: rejestracja, wyszukiwanie z kursorem, szczegóły.

    Wyszukiwanie: wiersze pasujące do frazy (w tytule) i typów, z `item_id` mniejszym
    niż kursor, od największego `item_id`, najwyżej `limit` — stronicowanie jak na serwerze.
    """

    def __init__(self, web: FakeWeb, *, api_key: str = "klucz-testowy-0001") -> None:
        self.web = web
        self.api_key = api_key
        self.rows: list[dict[str, Any]] = []
        self.details: dict[tuple[str, str], str] = {}
        self.registrations: list[dict[str, Any]] = []
        self.search_payloads: list[dict[str, Any]] = []
        self.search_error: Exception | int | None = None
        self.search_error_after: int = 0  # ile wyszukiwań ma się udać przed błędem
        self.revoked_keys: set[str] = set()
        web.route(f"{HUB}/register", self._register, method="POST")
        web.route(f"{HUB}/search", self._search, method="POST")
        web.route(f"{HUB}/details", self._details, method="POST")

    def _key_ok(self) -> bool:
        key = self.web.requests[-1].headers.get(HUB_KEY_HEADER)
        return key == self.api_key and key not in self.revoked_keys

    def _register(self, _url: str, payload: Any) -> Any:
        self.registrations.append(dict(payload or {}))
        return {"api_key": self.api_key, "header": HUB_KEY_HEADER}

    def _search(self, _url: str, payload: Any) -> Any:
        self.search_payloads.append(dict(payload or {}))
        if not self._key_ok():
            return (401, {"error": "unauthorized"})
        if self.search_error is not None and len(self.search_payloads) > self.search_error_after:
            if isinstance(self.search_error, int):
                return (self.search_error, {"error": "server"})
            return self.search_error
        query = str(payload.get("query", "")).casefold()
        kinds = set(payload.get("kinds") or [])
        cursor = payload.get("cursor")
        limit = int(payload.get("limit", 200))
        rows = [
            r
            for r in self.rows
            if query in r["title"].casefold()
            and r["kind"] in kinds
            and (cursor is None or r["item_id"] < cursor)
        ]
        rows.sort(key=lambda r: r["item_id"], reverse=True)
        return rows[:limit]

    def _details(self, _url: str, payload: Any) -> Any:
        if not self._key_ok():
            return (401, {"error": "unauthorized"})
        key = (str(payload.get("provider_id")), str(payload.get("details_ref")))
        if key not in self.details:
            return (404, {"error": "not found"})
        return {"text": self.details[key]}
