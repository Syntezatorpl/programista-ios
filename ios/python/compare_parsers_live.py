"""Porównanie parserów na żywych stronach: prawdziwy `lxml` kontra obejście (`html.parser`).

Dla każdego dostawcy z aktualnych paczek (TV, TV z udogodnieniami, radio,
archiwum) oraz dostawców wbudowanych w rdzeń wykonuje małą próbkę — lista
stacji, lista dni, jedna ramówka (na dziś, gdy jest) i jedne szczegóły — raz
z prawdziwym `lxml` (przebieg A) i raz z obejściem (przebieg B), a potem
wypisuje różnice jako tekst.

Grzecznie wobec serwisów:

- zapytania idą po kolei, z odstępem `--delay` sekund przed każdym wyjściem do sieci;
- każda odpowiedź trafia do nagrania (`<work>/nagranie.json`); przebieg B oraz
  kolejne uruchomienia skryptu czytają z nagrania zamiast pytać serwis ponownie,
  więc oba parsery dostają identyczne dane wejściowe;
- `--offline` w ogóle nie sięga do sieci (tylko nagranie).

Każdy przebieg ładuje paczkę od nowa (świeże moduły i obiekty dostawców) i ma
własną, pustą bazę cache — wyniki parsowania z przebiegu A nie mogą przeciec
do przebiegu B. Dodatkowo przebieg A sprawdza, czy szczegóły pozycji po
podróży przez JSON mostu (`item_to_json` → `item_from_json`) są takie same jak
dla oryginalnej pozycji.

Uruchamia go cotygodniowe zadanie CI `.github/workflows/ios-providers-live.yml`
(z `--summary-json`; ocenę względem znanych usterek robi `providers_live_check.py`).
Uruchomienie ręczne (PowerShell, z katalogu głównego repozytorium):

    uv run --no-project --python 3.13 --with-requirements ios/python/requirements-dev.txt `
        --env-file ios/python/pytest.env python ios/python/compare_parsers_live.py `
        --work $env:TEMP\\programista-porownanie --report $env:TEMP\\programista-porownanie\\raport.txt
"""

from __future__ import annotations

import argparse
import base64
import difflib
import json
import sys
import time
import traceback
import urllib.error
import urllib.request
from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path
from typing import Any

import requests

USER_AGENT = "programista-ios/porownanie-parserow (+ios)"
KINDS = ("tv", "tv_accessibility", "radio", "archive")
PREFERRED_SOURCE_IDS = ("TVP-1", "tvp1", "TVP1")
ARCHIVE_SAMPLE_MONTHS = ((1995, 3), (1990, 1), (2000, 1))


# --- nagranie zapytań -----------------------------------------------------------


@dataclass
class Recorder:
    path: Path
    delay: float
    offline: bool
    entries: dict[str, dict[str, Any]] = field(default_factory=dict)
    network_requests: int = 0
    replayed: int = 0
    pass_name: str = "A"
    misses_in_b: list[str] = field(default_factory=list)

    def load(self) -> None:
        if self.path.is_file():
            self.entries = json.loads(self.path.read_text(encoding="utf-8"))

    def save(self) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.path.write_text(json.dumps(self.entries, ensure_ascii=False, indent=1), encoding="utf-8")

    def fetch(self, key: list[Any], do_request: Callable[[], dict[str, Any]]) -> dict[str, Any]:
        k = json.dumps(key, ensure_ascii=False, sort_keys=True)
        if k in self.entries:
            self.replayed += 1
            return self.entries[k]
        if self.pass_name == "B":
            self.misses_in_b.append(k)
        if self.offline:
            return {"error_type": "ConnectionError", "error": f"brak w nagraniu (--offline): {k}"}
        time.sleep(self.delay)
        self.network_requests += 1
        print(f"  sieć: {key[0]} {key[1]}", flush=True)
        try:
            entry = do_request()
        except requests.HTTPError as e:
            status = e.response.status_code if e.response is not None else 0
            entry = {"error_type": "HTTPError", "status": status, "error": str(e)}
        except Exception as e:  # noqa: BLE001 - nagrywamy każdy błąd sieci
            entry = {"error_type": type(e).__name__, "error": str(e)}
        self.entries[k] = entry
        self.save()
        return entry


def _raise_recorded(entry: dict[str, Any], url: str) -> None:
    error_type = entry.get("error_type")
    if not error_type:
        return
    message = entry.get("error", "")
    if error_type == "HTTPError":
        response = requests.Response()
        response.status_code = int(entry.get("status") or 0)
        response.url = url
        raise requests.HTTPError(message, response=response)
    if "Timeout" in error_type:
        raise requests.Timeout(message)
    raise requests.ConnectionError(message)


def make_http_class(recorder: Recorder):
    from tvguide_app.core.http import HttpClient

    class RecordingHttp(HttpClient):
        """HttpClient bez cache odpowiedzi HTTP, z nagraniem zamiast powtórnych zapytań."""

        def get_text(self, url, *, cache_key=None, ttl_seconds=None, force_refresh=False, timeout_seconds=15.0):  # noqa: ARG002
            entry = recorder.fetch(
                ["GET", url, None],
                lambda: {"text": HttpClient.get_text(self, url, timeout_seconds=timeout_seconds)},
            )
            _raise_recorded(entry, url)
            return entry["text"]

        def post_form_text(self, url, data, *, cache_key=None, ttl_seconds=None, force_refresh=False, timeout_seconds=15.0):  # noqa: ARG002
            entry = recorder.fetch(
                ["POST", url, sorted((str(k), str(v)) for k, v in data.items())],
                lambda: {"text": HttpClient.post_form_text(self, url, data, timeout_seconds=timeout_seconds)},
            )
            _raise_recorded(entry, url)
            return entry["text"]

    return RecordingHttp


class _RecordedResponse:
    def __init__(self, body: bytes, charset: str | None, status: int) -> None:
        self._body = body
        self.status = status
        self.headers = self

        self._charset = charset

    def get_content_charset(self) -> str | None:
        return self._charset

    def read(self) -> bytes:
        return self._body

    def __enter__(self):
        return self

    def __exit__(self, *exc) -> bool:
        return False


def install_urllib_recorder(recorder: Recorder) -> None:
    """Paczki `rmf24` i `rmffm` wołają `urllib.request.urlopen` bezpośrednio."""
    real_urlopen = urllib.request.urlopen

    def recorded_urlopen(request, timeout=None, **kwargs):  # noqa: ARG001
        url = request.full_url if isinstance(request, urllib.request.Request) else str(request)

        def do_request() -> dict[str, Any]:
            with real_urlopen(request, timeout=timeout) as response:
                body = response.read()
                return {
                    "body_b64": base64.b64encode(body).decode("ascii"),
                    "charset": response.headers.get_content_charset(),
                    "status": response.status,
                }

        entry = recorder.fetch(["URLLIB", url, None], do_request)
        if entry.get("error_type"):
            raise urllib.error.URLError(entry.get("error", ""))
        return _RecordedResponse(base64.b64decode(entry["body_b64"]), entry.get("charset"), entry["status"])

    urllib.request.urlopen = recorded_urlopen


# --- próbka jednego dostawcy ----------------------------------------------------


def _err(exc: BaseException) -> dict[str, str]:
    return {"błąd": f"{type(exc).__name__}: {exc}"}


def _pick_day(days: list[date]) -> date:
    today = date.today()
    if today in days:
        return today
    future = [d for d in days if d >= today]
    if future:
        return min(future)
    return days[-1] if days else today


def _pick_source(sources: list[Any]) -> Any:
    for source in sources:
        if str(source.id) in PREFERRED_SOURCE_IDS:
            return source
    return sources[0]


def _pick_item(items: list[Any]) -> Any:
    for item in items:
        if item.details_ref:
            return item
    return items[0]


def sample_schedule_provider(provider: Any, choice: dict[str, Any] | None) -> tuple[dict[str, Any], dict[str, Any]]:
    """Próbka `ScheduleProvider`. `choice` z przebiegu A wymusza tę samą stację i dzień w B."""
    from programista_bridge.codec import item_from_json, item_to_json, source_to_json

    result: dict[str, Any] = {}
    choice = dict(choice or {})
    try:
        sources = provider.list_sources()
        result["stacje"] = [source_to_json(s) for s in sources]
    except Exception as e:  # noqa: BLE001
        result["stacje"] = _err(e)
        sources = []
    try:
        days = provider.list_days()
        result["dni"] = [d.isoformat() for d in days]
    except Exception as e:  # noqa: BLE001
        result["dni"] = _err(e)
        days = []

    if "źródło" not in choice:
        if not sources:
            return result, choice
        source = _pick_source(sources)
        choice["źródło"] = source_to_json(source)
        choice["dzień"] = _pick_day(days).isoformat()
    from programista_bridge.codec import source_from_json

    source = source_from_json(choice["źródło"])
    day = date.fromisoformat(choice["dzień"])
    result["próbka"] = {"stacja": choice["źródło"], "dzień": choice["dzień"]}
    try:
        items = provider.get_schedule(source, day)
        result["ramówka"] = [item_to_json(i) for i in items]
    except Exception as e:  # noqa: BLE001
        result["ramówka"] = _err(e)
        items = []
    if not items:
        return result, choice
    item = _pick_item(items)
    result["pozycja_szczegółów"] = item_to_json(item)
    try:
        result["szczegóły"] = provider.get_item_details(item)
    except Exception as e:  # noqa: BLE001
        result["szczegóły"] = _err(e)
    try:
        roundtrip = provider.get_item_details(item_from_json(item_to_json(item)))
        result["szczegóły_po_json"] = roundtrip
    except Exception as e:  # noqa: BLE001
        result["szczegóły_po_json"] = _err(e)
    return result, choice


def sample_archive_provider(provider: Any, choice: dict[str, Any] | None) -> tuple[dict[str, Any], dict[str, Any]]:
    from programista_bridge.codec import item_to_json, source_from_json, source_to_json

    result: dict[str, Any] = {}
    choice = dict(choice or {})
    try:
        years = provider.list_years()
        result["lata"] = [min(years), max(years), len(years)] if years else []
    except Exception as e:  # noqa: BLE001
        result["lata"] = _err(e)
    if "miesiąc" not in choice:
        for year, month in ARCHIVE_SAMPLE_MONTHS:
            choice["miesiąc"] = [year, month]
            try:
                if provider.list_days_in_month(year, month):
                    break
            except Exception:  # noqa: BLE001
                continue
    year, month = choice["miesiąc"]
    try:
        days = provider.list_days_in_month(year, month)
        result["dni_miesiąca"] = [d.isoformat() for d in days]
    except Exception as e:  # noqa: BLE001
        result["dni_miesiąca"] = _err(e)
        days = []
    if "dzień" not in choice:
        if not days:
            return result, choice
        choice["dzień"] = days[0].isoformat()
    day = date.fromisoformat(choice["dzień"])
    try:
        sources = provider.list_sources_for_day(day)
        result["stacje_dnia"] = [source_to_json(s) for s in sources]
    except Exception as e:  # noqa: BLE001
        result["stacje_dnia"] = _err(e)
        sources = []
    if "źródło" not in choice:
        if not sources:
            return result, choice
        choice["źródło"] = source_to_json(_pick_source(sources))
    source = source_from_json(choice["źródło"])
    result["próbka"] = {"stacja": choice["źródło"], "dzień": choice["dzień"]}
    try:
        items = provider.get_schedule(source, day)
        result["ramówka"] = [item_to_json(i) for i in items]
    except Exception as e:  # noqa: BLE001
        result["ramówka"] = _err(e)
        items = []
    if items and callable(getattr(provider, "get_item_details", None)):
        try:
            result["szczegóły"] = provider.get_item_details(items[0])
        except Exception as e:  # noqa: BLE001
            result["szczegóły"] = _err(e)
    return result, choice


# --- przebiegi ------------------------------------------------------------------


def use_parser(variant: str) -> None:
    from programista_bridge import lxml_shim

    if variant == "lxml":
        lxml_shim.uninstall()
        assert not lxml_shim.is_active(), "obejście nadal aktywne"
    else:
        lxml_shim.install(force=True)
        assert lxml_shim.is_active(), "obejście nieaktywne"


def load_providers(kind: str, http: Any, packs_dir: Path) -> tuple[list[Any], str]:
    from tvguide_app import __version__ as core_version
    from tvguide_app.core.provider_packs.loader import PackLoader, PackStore

    loaded = PackLoader(PackStore(packs_dir), app_version=core_version).load_kind(kind, http)
    if loaded is None:
        return [], "brak paczki"
    return list(loaded.providers), loaded.version


def builtin_providers(http: Any) -> list[tuple[str, Any]]:
    from tvguide_app.core.providers.fandom_archive import FandomArchiveProvider
    from tvguide_app.core.providers.polskieradio import PolskieRadioProvider
    from tvguide_app.core.providers.teleman import TelemanProvider

    return [
        ("tv", TelemanProvider(http)),
        ("radio", PolskieRadioProvider(http)),
        ("archive", FandomArchiveProvider(http, year=date.today().year)),
    ]


def run_pass(
    variant: str,
    pass_name: str,
    recorder: Recorder,
    work: Path,
    packs_dir: Path,
    choices: dict[str, dict[str, Any]],
) -> dict[str, dict[str, Any]]:
    from tvguide_app.core.cache import SqliteCache

    use_parser(variant)
    recorder.pass_name = pass_name
    cache_path = work / f"cache-{pass_name}.sqlite3"
    for suffix in ("", "-wal", "-shm"):
        Path(str(cache_path) + suffix).unlink(missing_ok=True)
    cache = SqliteCache(cache_path)
    http = make_http_class(recorder)(cache, user_agent=USER_AGENT)
    results: dict[str, dict[str, Any]] = {}

    groups: list[tuple[str, str, list[Any]]] = []
    for kind in KINDS:
        try:
            providers, version = load_providers(kind, http, packs_dir)
        except Exception as e:  # noqa: BLE001
            results[f"{kind}/(paczka)"] = {"meta": {"rodzaj": kind}, "ładowanie": _err(e)}
            continue
        groups.append((kind, f"paczka {version}", providers))
    groups.append(("wbudowani", "rdzeń", [p for _k, p in builtin_providers(http)]))

    for kind, origin, providers in groups:
        for provider in providers:
            key = f"{kind}/{provider.provider_id}"
            started = time.perf_counter()
            print(f"[{pass_name} {variant}] {key}", flush=True)
            is_archive = hasattr(provider, "list_days_in_month")
            sampler = sample_archive_provider if is_archive else sample_schedule_provider
            try:
                data, choice = sampler(provider, choices.get(key))
            except Exception as e:  # noqa: BLE001 - próbka nie może przerwać porównania
                data, choice = {"próbka": _err(e), "ślad": traceback.format_exc()}, choices.get(key, {})
            choices.setdefault(key, choice)
            data["meta"] = {
                "rodzaj": kind,
                "pochodzenie": origin,
                "nazwa": getattr(provider, "display_name", ""),
                "czas_s": round(time.perf_counter() - started, 2),
            }
            results[key] = data
    cache.close()
    return results


# --- raport ---------------------------------------------------------------------

SECTIONS = ("stacje", "dni", "lata", "dni_miesiąca", "stacje_dnia", "ramówka", "szczegóły")


def _is_error(value: Any) -> bool:
    return isinstance(value, dict) and "błąd" in value


def _diff(a: Any, b: Any, limit: int = 40) -> list[str]:
    left = json.dumps(a, ensure_ascii=False, indent=1, sort_keys=True).splitlines()
    right = json.dumps(b, ensure_ascii=False, indent=1, sort_keys=True).splitlines()
    lines = list(difflib.unified_diff(left, right, "lxml", "obejście", n=1, lineterm=""))
    if len(lines) > limit:
        lines = lines[:limit] + [f"… (jeszcze {len(lines) - limit} linii)"]
    return lines


def problems_with_lxml(data: dict[str, Any]) -> list[str]:
    problems = []
    for section in ("ładowanie", "próbka", *SECTIONS):
        if _is_error(data.get(section)):
            problems.append(f"{section}: {data[section]['błąd']}")
    if data.get("stacje") == [] or data.get("stacje_dnia") == []:
        problems.append("pusta lista stacji")
    if "ramówka" in data and data["ramówka"] == []:
        problems.append(f"pusta ramówka dla próbki {data.get('próbka')}")
    if "próbka" not in data and not problems:
        problems.append("brak próbki (brak stacji albo dni)")
    days = data.get("dni")
    if isinstance(days, list) and days and max(days) < date.today().isoformat():
        # Np. TV Puls w kroku 3: dni tylko do 2026-02-19, więc ramówka „działa”, ale na dawny dzień.
        problems.append(f"dane nieaktualne: brak dni od dziś, ostatni dzień {max(days)}")
    return problems


def summary_json(
    a: dict[str, Any], b: dict[str, Any], recorder: Recorder, versions: dict[str, Any], summary: dict[str, Any]
) -> dict[str, Any]:
    """Wynik w postaci do oceny przez `providers_live_check.py` (cotygodniowe zadanie CI)."""
    providers: dict[str, Any] = {}
    for key in sorted(set(a) | set(b)):
        da, db = a.get(key, {}), b.get(key, {})
        meta = da.get("meta", {})
        providers[key] = {
            "nazwa": meta.get("nazwa", ""),
            "rodzaj": meta.get("rodzaj", ""),
            "pochodzenie": meta.get("pochodzenie", ""),
            "czas_s": meta.get("czas_s"),
            "problemy": problems_with_lxml(da),
            "różnice": [s for s in ("ładowanie", "próbka", *SECTIONS) if da.get(s) != db.get(s)],
            "różne_po_json": key in summary["różnice_po_json"],
        }
    return {
        "data": date.today().isoformat(),
        "paczki": versions,
        "zapytania_do_sieci": recorder.network_requests,
        "odczyty_z_nagrania": recorder.replayed,
        "zapytania_tylko_w_b": list(recorder.misses_in_b),
        "podsumowanie": summary,
        "dostawcy": providers,
    }


def build_report(a: dict[str, Any], b: dict[str, Any], recorder: Recorder, versions: dict[str, Any]) -> tuple[str, dict[str, Any]]:
    lines: list[str] = []
    summary = {"bez_różnic": [], "z_różnicami": [], "nie_działa_z_lxml": [], "różnice_po_json": []}
    for key in sorted(set(a) | set(b)):
        da, db = a.get(key, {}), b.get(key, {})
        meta = da.get("meta", {})
        header = f"{key} — {meta.get('nazwa', '')} ({meta.get('pochodzenie', '')}, A {meta.get('czas_s', '?')} s)"
        differences = [s for s in ("ładowanie", "próbka", *SECTIONS) if da.get(s) != db.get(s)]
        broken = problems_with_lxml(da)
        if broken:
            summary["nie_działa_z_lxml"].append(key)
        if differences:
            summary["z_różnicami"].append(key)
        elif not broken:
            summary["bez_różnic"].append(key)
        if "szczegóły_po_json" in da and da.get("szczegóły_po_json") != da.get("szczegóły"):
            summary["różnice_po_json"].append(key)

        status = []
        if broken:
            status.append("NIE DZIAŁA Z LXML")
        status.append("RÓŻNICE: " + ", ".join(differences) if differences else "bez różnic")
        lines.append(f"## {header}: {'; '.join(status)}")
        counts = []
        for section in ("stacje", "dni", "dni_miesiąca", "stacje_dnia", "ramówka"):
            if isinstance(da.get(section), list):
                counts.append(f"{section} {len(da[section])}")
        if counts:
            lines.append("   " + ", ".join(counts) + (f"; próbka {da['próbka']}" if "próbka" in da else ""))
        for problem in broken:
            lines.append(f"   problem z lxml: {problem}")
        if key in summary["różnice_po_json"]:
            lines.append("   SZCZEGÓŁY PO PODRÓŻY PRZEZ JSON RÓŻNE:")
            lines.extend("   " + line for line in _diff(da.get("szczegóły"), da.get("szczegóły_po_json")))
        for section in differences:
            lines.append(f"   różnica w „{section}”:")
            lines.extend("   " + line for line in _diff(da.get(section), db.get(section)))
        lines.append("")

    head = [
        "# Porównanie parserów na żywych stronach: lxml (A) i obejście html.parser (B)",
        f"Data: {date.today().isoformat()}; paczki: {versions}",
        f"Zapytania do sieci w tym uruchomieniu: {recorder.network_requests}; "
        f"odczyty z nagrania: {recorder.replayed}; zapytania tylko w przebiegu B: {len(recorder.misses_in_b)}",
        f"Dostawcy: {len(set(a) | set(b))}; bez różnic: {len(summary['bez_różnic'])}; "
        f"z różnicami: {len(summary['z_różnicami'])}; nie działa z lxml: {len(summary['nie_działa_z_lxml'])}; "
        f"szczegóły różne po podróży przez JSON: {len(summary['różnice_po_json'])}",
        "",
    ]
    for name in ("z_różnicami", "nie_działa_z_lxml", "różnice_po_json"):
        if summary[name]:
            head.append(f"{name}: {', '.join(summary[name])}")
    for miss in recorder.misses_in_b:
        head.append(f"zapytanie tylko w B: {miss}")
    head.append("")
    return "\n".join(head + lines), summary


# --- wejście --------------------------------------------------------------------


def ensure_packs(work: Path, offline: bool) -> tuple[Path, dict[str, Any]]:
    """Paczki dostawców przez most (to samo, co robi aplikacja): `init` + `update_providers`."""
    from programista_bridge import bridge

    init_args = {
        "data_dir": str(work / "dane"),
        "cache_dir": str(work / "cache-mostu"),
        "app_version": "porownanie-parserow",
    }
    init = json.loads(bridge.call("init", json.dumps(init_args)))
    if not init["ok"]:
        raise SystemExit(f"init: {init['error']}")
    if not offline:
        # Bez wymuszenia: latest.json z cache (12 h), paczki pobierane tylko przy nowej wersji.
        update = json.loads(bridge.call("update_providers", json.dumps({"force_check": False})))
        if not update["ok"]:
            raise SystemExit(f"update_providers: {update['error']}")
        print(f"Paczki: {update['result']['message']}")
    status = json.loads(bridge.call("providers_status"))["result"]
    versions = {k["kind"]: k["active_version"] for k in status["kinds"]}
    packs_dir = Path(status["providers_dir"])
    bridge._reset_for_tests()  # zamyka cache mostu; dalej pracujemy na samych paczkach
    return packs_dir, versions


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n", 1)[0])
    parser.add_argument("--work", type=Path, required=True, help="katalog roboczy (paczki, nagranie, wyniki)")
    parser.add_argument("--delay", type=float, default=1.5, help="odstęp przed każdym zapytaniem do sieci [s]")
    parser.add_argument("--offline", action="store_true", help="tylko nagranie, bez sieci")
    parser.add_argument("--report", type=Path, default=None, help="plik raportu (UTF-8)")
    parser.add_argument("--summary-json", type=Path, default=None, help="wynik do oceny automatycznej (JSON)")
    options = parser.parse_args(argv)

    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")

    from programista_bridge import lxml_shim

    if not lxml_shim.lxml_available():
        print("Ten skrypt wymaga prawdziwego lxml (ios/python/requirements-dev.txt).", file=sys.stderr)
        return 2

    work = options.work.resolve()
    work.mkdir(parents=True, exist_ok=True)
    packs_dir, versions = ensure_packs(work, options.offline)
    recorder = Recorder(work / "nagranie.json", delay=options.delay, offline=options.offline)
    recorder.load()
    install_urllib_recorder(recorder)

    choices: dict[str, dict[str, Any]] = {}
    started = time.perf_counter()
    results_a = run_pass("lxml", "A", recorder, work, packs_dir, choices)
    results_b = run_pass("obejście", "B", recorder, work, packs_dir, choices)
    elapsed = time.perf_counter() - started

    (work / "wyniki.json").write_text(
        json.dumps({"A_lxml": results_a, "B_obejscie": results_b, "wybory": choices}, ensure_ascii=False, indent=1),
        encoding="utf-8",
    )
    report, summary = build_report(results_a, results_b, recorder, versions)
    report += f"\nCzas obu przebiegów: {elapsed:.0f} s\n"
    print(report)
    if options.report:
        options.report.parent.mkdir(parents=True, exist_ok=True)
        options.report.write_text(report, encoding="utf-8")
    if options.summary_json:
        data = summary_json(results_a, results_b, recorder, versions, summary)
        data["czas_obu_przebiegów_s"] = round(elapsed)
        options.summary_json.parent.mkdir(parents=True, exist_ok=True)
        text = json.dumps(data, ensure_ascii=False, indent=1) + "\n"
        options.summary_json.write_text(text, encoding="utf-8")
    return 0 if not summary["z_różnicami"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
