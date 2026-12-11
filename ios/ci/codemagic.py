"""Pomocnik Codemagic: przebiegi macOS tej aplikacji uruchamiane i czytane z Windows.

Wywołanie (Git Bash, z katalogu repozytorium):

    bash ios/ci/codemagic.sh <polecenie> [opcje]

Polecenia:
    aplikacje                 aplikacje konta Codemagic; która jest tego repozytorium i czy
                              należy do konta osobistego (darmowe minuty) czy do zespołu
    start [opcje]             start przebiegu; domyślnie workflow ios-build z bieżącej gałęzi
                              --galaz G, --workflow ios-build|ios-diagnostyka,
                              --transkrypty porownaj|nagraj, --tylko-testy "Cel/Klasa …",
                              --zestaw zmiany [--od REF]: tylko klasy testów zmienionych
                              ekranów (tańszy przebieg poprawek; pełny na koniec kroku),
                              --bez-testow: sama kompilacja (aplikacja i kod testów na
                              symulator, urządzenie, IPA) bez uruchamiania testów
    stan [ID]                 stan przebiegu, czasy, szacowane minuty, artefakty
    czekaj [ID]               czeka na koniec i wypisuje zakończone kroki (--co S, --limit MIN)
    kroki [ID]                kroki przebiegu z wynikami i czasami
    pobierz [ID]              pobiera artefakty do ios/build/codemagic/<ID>/ i rozpakowuje logi
                              (--do KATALOG); wypisuje wynik i ścieżkę podsumowania
    anuluj ID                 anuluje przebieg
    przebiegi [--ile N]       ostatnie przebiegi aplikacji
    zuzycie                   minuty tej aplikacji w bieżącym miesiącu (szacunek)

ID można pominąć: wtedy brany jest ostatni przebieg uruchomiony poleceniem `start`
(ios/build/codemagic/ostatni-przebieg.txt).

Kody wyjścia: 0 — sukces; 1 — przebieg nieudany, anulowany albo przekroczył limit czasu;
2 — błąd użycia, API albo sieci; 3 — `czekaj` przerwane po własnym limicie.

Token API: zmienna środowiskowa użytkownika `CM_API_TOKEN`, czytana na Windows zawsze na
świeżo z rejestru (HKCU\\Environment), bo procesy mogą mieć stare środowisko; poza Windows
ze środowiska. Token trafia wyłącznie do nagłówka `x-auth-token` żądań do codemagic.io
(nigdy do adresu URL, logu ani pliku) i nie jest przekazywany przy przekierowaniach.

Pomocnik tylko czyta aplikacje i przebiegi, startuje i anuluje przebiegi tej aplikacji oraz
pobiera ich artefakty. Nie zmienia ustawień konta, aplikacji, zmiennych ani rozliczeń
i nie tworzy publicznych linków do artefaktów.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable

API = "https://codemagic.io/api/v3"
REPO_SLUG = "syntezatorpl/programista-ios"
REPO_ROOT = Path(__file__).resolve().parents[2]
STATE_DIR = REPO_ROOT / "ios" / "build" / "codemagic"
LAST_BUILD_FILE = STATE_DIR / "ostatni-przebieg.txt"
APP_FILE = STATE_DIR / "aplikacja.txt"
WORKFLOWS = ("ios-build", "ios-diagnostyka")
TRANSCRIPT_MODES = ("porownaj", "nagraj")
TESTS_PATTERN = re.compile(r"^[A-Za-z0-9_/. -]*$")
TRUSTED_HOSTS = ("codemagic.io", "api.codemagic.io")
SETS = ("zmiany",)
USER_AGENT = "programista-ios-ci"
TIMEOUT = 60

STATUS_PL = {
    "initializing": "inicjalizacja",
    "queued": "w kolejce",
    "waiting": "czeka na maszynę",
    "preparing": "przygotowanie maszyny",
    "fetching": "pobieranie kodu",
    "testing": "testy",
    "building": "budowanie",
    "publishing": "publikowanie",
    "finishing": "kończenie",
    "finished": "zakończony powodzeniem",
    "failed": "nieudany",
    "canceled": "anulowany",
    "timeout": "przekroczony limit czasu",
    "skipped": "pominięty",
}
FINAL_STATUSES = {"finished", "failed", "canceled", "timeout", "skipped"}
ACTION_STATUS_PL = {"success": "sukces", "failed": "błąd", "skipped": "pominięty", "canceled": "anulowany"}


class CodemagicError(Exception):
    """Błąd użycia, API albo sieci (kod wyjścia 2)."""


# --- token i HTTP ----------------------------------------------------------------------------


def read_token() -> str:
    """Token z rejestru (Windows, zawsze na świeżo) albo ze środowiska. Nigdy nie wypisywany."""
    value = ""
    if sys.platform == "win32":
        import winreg

        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as key:
                value, _ = winreg.QueryValueEx(key, "CM_API_TOKEN")
        except OSError:
            value = ""
    if not value:
        value = os.environ.get("CM_API_TOKEN", "")
    value = clean_token(str(value))
    if not value:
        raise CodemagicError(
            "Brak tokenu Codemagic: zmienna środowiskowa użytkownika CM_API_TOKEN jest pusta. "
            "Zapisuje ją właściciel (docs/ios/codemagic.md, część „Token API”)."
        )
    return value


def clean_token(value: str) -> str:
    """Usuwa białe znaki i znaki sterujące (np. ^V po wklejeniu Ctrl+V w polu `Read-Host`).

    Token Codemagic nigdy ich nie zawiera, a z nimi bramka przed API odpowiada „400 Bad Request”.
    Ostrzeżenie podaje tylko liczbę usuniętych znaków, nigdy wartość tokenu.
    """
    stripped = value.strip()
    cleaned = "".join(char for char in stripped if ord(char) >= 32 and ord(char) != 127)
    removed = len(stripped) - len(cleaned)
    if removed:
        print(
            f"Uwaga: token w CM_API_TOKEN zawiera {removed} znak(i) sterujące (np. po wklejeniu Ctrl+V) — "
            "pominięto je. Warto zapisać token ponownie (docs/ios/codemagic.md, „Token API”).",
            file=sys.stderr,
        )
    return cleaned


def is_trusted(url: str) -> bool:
    parts = urllib.parse.urlsplit(url)
    return parts.scheme == "https" and (parts.hostname or "").lower() in TRUSTED_HOSTS


@dataclass
class Response:
    status: int
    body: bytes

    def json(self) -> Any:
        return json.loads(self.body.decode("utf-8")) if self.body else None


Transport = Callable[[urllib.request.Request], Response]


def urllib_transport(request: urllib.request.Request) -> Response:
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
            return Response(response.status, response.read())
    except urllib.error.HTTPError as error:
        return Response(error.code, error.read() or b"")


class Client:
    def __init__(self, token: str, transport: Transport = urllib_transport) -> None:
        self._token = token
        self._transport = transport

    def _request(self, method: str, url: str, payload: Any = None, auth: bool = True) -> Response:
        data = json.dumps(payload).encode("utf-8") if payload is not None else None
        request = urllib.request.Request(url, data=data, method=method)
        request.add_header("User-Agent", USER_AGENT)
        request.add_header("Accept", "application/json")
        if data is not None:
            request.add_header("Content-Type", "application/json")
        if auth:
            if not is_trusted(url):
                raise CodemagicError(f"Odmowa: token tylko dla codemagic.io, a adres to {urllib.parse.urlsplit(url).hostname}.")
            # Nagłówek „unredirected”: urllib nie przenosi go przy przekierowaniu na inny adres.
            request.add_unredirected_header("x-auth-token", self._token)
        try:
            return self._transport(request)
        except urllib.error.URLError as error:
            raise CodemagicError(f"Błąd sieci przy {method} {_safe_path(url)}: {error.reason}") from None
        except TimeoutError:
            raise CodemagicError(f"Przekroczony czas odpowiedzi przy {method} {_safe_path(url)}.") from None

    def call(self, method: str, path: str, payload: Any = None, ok: tuple[int, ...] = (200,)) -> Any:
        response = self._request(method, API + path, payload)
        if response.status not in ok:
            raise CodemagicError(describe_http_error(method, path, response))
        return response.json()

    def get(self, path: str) -> Any:
        return self.call("GET", path)

    def pages(self, path: str, key: str = "data") -> list[dict[str, Any]]:
        """Wszystkie strony wyniku ze stronicowaniem page/total_pages."""
        items: list[dict[str, Any]] = []
        page = 1
        separator = "&" if "?" in path else "?"
        while True:
            data = self.get(f"{path}{separator}page_size=100&page={page}")
            items.extend(data.get(key, []))
            if page >= int(data.get("total_pages", 1) or 1):
                return items
            page += 1

    def download(self, url: str, target: Path) -> int:
        """Pobiera plik; token dokłada tylko dla codemagic.io i tylko, gdy bez niego odmowa."""
        response = self._request("GET", url, auth=False)
        if response.status in (401, 403) and is_trusted(url):
            response = self._request("GET", url, auth=True)
        if response.status != 200:
            raise CodemagicError(f"Pobieranie {target.name} nie powiodło się: HTTP {response.status}.")
        target.write_bytes(response.body)
        return len(response.body)


def _safe_path(url: str) -> str:
    parts = urllib.parse.urlsplit(url)
    return f"{parts.hostname}{parts.path}"


def describe_http_error(method: str, path: str, response: Response) -> str:
    hints = {
        400: "żądanie odrzucone (sprawdź gałąź, workflow i wejścia)",
        401: "token nieprawidłowy albo wygasł",
        402: "brak darmowych minut i włączonych rozliczeń — przebiegi wrócą po odnowieniu limitu 1. dnia miesiąca",
        403: "brak uprawnień",
        404: "nie znaleziono (zaraz po starcie przebieg bywa jeszcze niewidoczny)",
        409: "przebieg już się zakończył",
        429: "przekroczony limit zapytań API (5000 na godzinę)",
    }
    detail = ""
    try:
        data = response.json()
        if isinstance(data, dict):
            detail = str(data.get("detail") or data.get("message") or data.get("error") or "")[:300]
    except (ValueError, UnicodeDecodeError):
        detail = ""
    hint = hints.get(response.status, "nieoczekiwana odpowiedź")
    return f"{method} {path}: HTTP {response.status} — {hint}" + (f". Szczegóły: {detail}" if detail else ".")


# --- formatowanie ---------------------------------------------------------------------------


def parse_time(value: str | None) -> datetime | None:
    if not value:
        return None
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def format_duration(seconds: float) -> str:
    seconds = int(round(seconds))
    minutes, rest = divmod(seconds, 60)
    if minutes and rest:
        return f"{minutes} min {rest} s"
    if minutes:
        return f"{minutes} min"
    return f"{rest} s"


def build_seconds(build: dict[str, Any], now: datetime | None = None) -> float | None:
    started = parse_time(build.get("started_at"))
    if not started:
        return None
    finished = parse_time(build.get("finished_at")) or now or datetime.now(timezone.utc)
    return max(0.0, (finished - started).total_seconds())


def billed_minutes(seconds: float | None) -> int:
    """Szacunek: czas od startu do końca zaokrąglony w górę do pełnej minuty."""
    return math.ceil(seconds / 60) if seconds else 0


def format_size(size: int) -> str:
    if size >= 1024 * 1024:
        return f"{size / 1048576:.1f} MiB"
    if size >= 1024:
        return f"{size / 1024:.0f} KiB"
    return f"{size} B"


def clock(value: str | None) -> str:
    moment = parse_time(value)
    return moment.strftime("%Y-%m-%d %H:%M UTC") if moment else "—"


def status_text(status: str) -> str:
    return STATUS_PL.get(status, status)


def describe_build(build: dict[str, Any], now: datetime | None = None) -> list[str]:
    workflow = build.get("workflow") or {}
    commit = build.get("commit") or {}
    lines = [f"Przebieg {build['id']}: {status_text(build.get('status', '?'))}."]
    where = build.get("branch") or build.get("tag") or "?"
    lines.append(f"Workflow {workflow.get('id', '?')} (numer {build.get('index', '?')}), gałąź {where}.")
    if commit.get("hash"):
        message = (commit.get("message") or "").splitlines()[0][:100] if commit.get("message") else ""
        lines.append(f"Commit {commit['hash'][:7]}" + (f": {message}" if message else "") + ".")
    inputs = build.get("build_inputs") or {}
    if inputs:
        lines.append("Wejścia: " + ", ".join(f"{key}={value if value != '' else '(puste)'}" for key, value in sorted(inputs.items())) + ".")
    config = build.get("config") or {}
    machine = build.get("instance_type") or "?"
    lines.append(f"Maszyna {machine}, Xcode {config.get('xcode_version') or '?'}.")
    seconds = build_seconds(build, now)
    times = f"Utworzony {clock(build.get('created_at'))}, start {clock(build.get('started_at'))}, koniec {clock(build.get('finished_at'))}."
    lines.append(times)
    if seconds is not None:
        running = "" if build.get("finished_at") else " (trwa)"
        lines.append(f"Czas{running}: {format_duration(seconds)}; rozliczone około {billed_minutes(seconds)} min.")
    artifacts = build.get("artifacts") or []
    if artifacts:
        lines.append(f"Artefakty: {len(artifacts)}.")
        lines.extend(f"- {item.get('name')}, {format_size(int(item.get('size_in_bytes') or 0))}" for item in artifacts)
    lines.append(f"Strona przebiegu: https://codemagic.io/app/{build.get('app_id', '?')}/build/{build['id']}")
    return lines


def action_seconds(action: dict[str, Any]) -> float | None:
    started, finished = parse_time(action.get("started_at")), parse_time(action.get("finished_at"))
    if started and finished:
        return max(0.0, (finished - started).total_seconds())
    return None


def describe_action(number: int, action: dict[str, Any]) -> str:
    status = action.get("status")
    state = ACTION_STATUS_PL.get(status, status) if status else "w toku"
    seconds = action_seconds(action)
    duration = f", {format_duration(seconds)}" if seconds is not None else ""
    return f"{number}. {action.get('name', '?')}: {state}{duration}"


# --- repozytorium i aplikacja ---------------------------------------------------------------


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=REPO_ROOT, capture_output=True, text=True, check=True)
    return result.stdout.strip()


def normalize_repo_url(url: str) -> str:
    text = url.strip().lower()
    text = re.sub(r"^(https?://|ssh://|git@)", "", text)
    text = text.replace("github.com:", "github.com/")
    text = re.sub(r"\.git$", "", text).rstrip("/")
    return text


def is_this_repo(url: str) -> bool:
    return normalize_repo_url(url).endswith("github.com/" + REPO_SLUG)


def find_app(client: Client) -> dict[str, Any]:
    app_id = os.environ.get("CM_APP_ID", "").strip()
    if not app_id and APP_FILE.is_file():
        app_id = APP_FILE.read_text(encoding="utf-8").strip()
    if app_id:
        app = client.get(f"/apps/{app_id}")["data"]
        if is_this_repo(app.get("repository", {}).get("url", "")):
            return app
    for summary in client.pages("/user/apps"):
        if summary.get("archived"):
            continue
        app = client.get(f"/apps/{summary['id']}")["data"]
        if is_this_repo(app.get("repository", {}).get("url", "")):
            STATE_DIR.mkdir(parents=True, exist_ok=True)
            APP_FILE.write_text(app["id"] + "\n", encoding="utf-8")
            return app
    raise CodemagicError(f"Nie znaleziono aplikacji Codemagic dla repozytorium {REPO_SLUG} (polecenie `aplikacje`).")


def personal_team_ids(client: Client) -> set[str]:
    return {team["id"] for team in client.pages("/user/teams") if team.get("personal")}


def require_personal(client: Client, app: dict[str, Any]) -> None:
    if app.get("team_id") not in personal_team_ids(client):
        raise CodemagicError(
            f"Aplikacja {app.get('name')} należy do zespołu (Team), a nie do konta osobistego: darmowe "
            "minuty jej nie obejmują i przebiegi mogą być płatne. Nic nie uruchomiono — decyzja właściciela."
        )


def resolve_build_id(value: str | None) -> str:
    if value:
        return value.strip()
    if LAST_BUILD_FILE.is_file():
        stored = LAST_BUILD_FILE.read_text(encoding="utf-8").strip()
        if stored:
            return stored
    raise CodemagicError("Podaj identyfikator przebiegu (brak zapisanego ostatniego przebiegu).")


def get_build(client: Client, build_id: str) -> dict[str, Any]:
    return client.get(f"/builds/{build_id}")["data"]


def get_actions(client: Client, build_id: str) -> list[dict[str, Any]]:
    return client.pages(f"/builds/{build_id}/actions")


# --- polecenia -------------------------------------------------------------------------------


def cmd_aplikacje(client: Client, args: argparse.Namespace) -> int:
    personal = personal_team_ids(client)
    apps = client.pages("/user/apps")
    if not apps:
        print("Brak aplikacji na koncie.")
        return 0
    for summary in apps:
        app = client.get(f"/apps/{summary['id']}")["data"]
        owner = "konto osobiste" if app.get("team_id") in personal else "ZESPÓŁ (Team)"
        mark = " — to repozytorium" if is_this_repo(app.get("repository", {}).get("url", "")) else ""
        archived = ", zarchiwizowana" if app.get("archived") else ""
        print(f"{app['name']}{mark}: id {app['id']}, {owner}, konfiguracja {app.get('settings_source')}{archived}.")
        print(f"  Repozytorium: {app.get('repository', {}).get('url')}")
    return 0


def check_branch_pushed(branch: str) -> None:
    try:
        remote = git("ls-remote", "origin", f"refs/heads/{branch}")
    except (subprocess.CalledProcessError, FileNotFoundError):
        print("Uwaga: nie udało się sprawdzić gałęzi na GitHubie (git ls-remote).")
        return
    if not remote:
        raise CodemagicError(f"Gałęzi {branch} nie ma na GitHubie: najpierw git push -u origin {branch}.")
    remote_sha = remote.split()[0]
    try:
        current = git("rev-parse", "--abbrev-ref", "HEAD")
        local_sha = git("rev-parse", "HEAD")
    except (subprocess.CalledProcessError, FileNotFoundError):
        return
    if current == branch and local_sha != remote_sha:
        print(f"Uwaga: Codemagic zbuduje commit {remote_sha[:7]} z GitHuba, a lokalnie jest {local_sha[:7]} (niewypchnięte zmiany?).")


# --- tańszy zestaw testów do poprawek (krok 11) ----------------------------------------------

UI = "ProgramistaUITests/"
IT = "ProgramistaTests/"
# Pliki ekranów i ich klasy testów. Zmiana w pliku spoza tej listy, który trafia do aplikacji
# albo testów (wspólne widoki, nawigacja, pakiet, most, konfiguracja CI), oznacza pełny zestaw.
SCREEN_TESTS: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("ios/Programista/Features/Television/", (UI + "TelevisionScreensTests", UI + "AccessibilitySettingsTests")),
    ("ios/Programista/Features/Radio/", (UI + "RadioScreensTests",)),
    ("ios/Programista/Features/Favorites/", (UI + "FavoritesScreensTests", IT + "TvFavoritesScreensIntegrationTests")),
    ("ios/Programista/Features/NowTv/", (UI + "NowTvScreensTests",)),
    ("ios/Programista/Features/Categories/", (UI + "CategoryScreensTests",)),
    ("ios/Programista/Features/Accessibility/", (UI + "AccessibilityTabScreensTests", IT + "AccessibilitySearchIntegrationTests")),
    ("ios/Programista/Features/Search/", (UI + "SearchScreensTests", IT + "AccessibilitySearchIntegrationTests")),
    ("ios/Programista/Features/Archive/", (UI + "ArchiveScreensTests", IT + "ArchiveMaintenanceIntegrationTests")),
    ("ios/Programista/Features/DataMenu/", (UI + "DataHelpScreensTests", IT + "ArchiveMaintenanceIntegrationTests")),
    ("ios/Programista/Features/Help/", (UI + "DataHelpScreensTests",)),
    # Krok 16b: przypomnienia o emisji (ekrany, arkusz, adapter powiadomień, zadanie w tle).
    ("ios/Programista/Features/Reminders/", (UI + "RemindersScreensTests", IT + "RemindersSystemTests")),
)
# Wzorce transkryptów (prefiks nazwy ekranu) i klasy, które je nagrywają.
TRANSCRIPT_TESTS: tuple[tuple[str, str], ...] = (
    ("tv-", UI + "TelevisionScreensTests"),
    ("radio-", UI + "RadioScreensTests"),
    ("ulubione-", UI + "FavoritesScreensTests"),
    ("teraz-w-tv", UI + "NowTvScreensTests"),
    ("kategorie-", UI + "CategoryScreensTests"),
    ("udogodnienia-", UI + "AccessibilityTabScreensTests"),
    ("szukaj-", UI + "SearchScreensTests"),
    ("archiwum-", UI + "ArchiveScreensTests"),
    ("menu-wiecej", UI + "SkeletonScreensTests"),
    ("o-programie", UI + "DataHelpScreensTests"),
    ("zglos-blad", UI + "DataHelpScreensTests"),
    ("aktualizuj-dostawcow", UI + "DataHelpScreensTests"),
    ("wyczysc-cache", UI + "DataHelpScreensTests"),
    ("przypomnienia-", UI + "RemindersScreensTests"),
)
# Klasy w pliku o innej nazwie.
TEST_FILE_CLASSES = {"FavoritesNowTvIntegrationTests": "TvFavoritesScreensIntegrationTests"}
# Pliki, które nie trafiają do przebiegu macOS (dokumenty, testy Linuksa, inne workflow).
NO_MACOS_PREFIXES = ("docs/", "tests_ios/", "tests/", ".github/", "ios/linux-checks/", "README", "CLAUDE.md")
NO_MACOS_FILES = ("ios/ci/codemagic.py", "ios/ci/codemagic.sh", "ios/ci/test_ci.py", "ios/ci/check_codemagic_yaml.py", "ios/ci/test-macos-ci.sh")


def tests_for_changes(paths: list[str]) -> list[str] | None:
    """Klasy testów dla zmienionych plików: `None` — pełny zestaw, pusta lista — bez macOS."""
    selected: list[str] = []

    def add(*names: str) -> None:
        for name in names:
            if name not in selected:
                selected.append(name)

    for raw in paths:
        path = raw.strip().replace("\\", "/")
        if not path:
            continue
        if path.startswith(NO_MACOS_PREFIXES) or path in NO_MACOS_FILES:
            continue
        screen = next((tests for prefix, tests in SCREEN_TESTS if path.startswith(prefix)), None)
        if screen is not None:
            add(*screen)
            continue
        name = Path(path).stem
        if path.startswith("ios/ProgramistaUITests/Transkrypty/"):
            match = next((test for prefix, test in TRANSCRIPT_TESTS if name.startswith(prefix)), None)
            if match is None:
                return None
            add(match)
            continue
        if path.startswith("ios/ProgramistaUITests/") and "/Support/" not in path and path.endswith("Tests.swift"):
            add(UI + name)
            continue
        if path.startswith("ios/ProgramistaTests/") and path.endswith("Tests.swift"):
            add(IT + TEST_FILE_CLASSES.get(name, name))
            continue
        return None  # plik wspólny: wspólne widoki, pakiet, most, projekt, CI macOS
    return selected


def cmd_start(client: Client, args: argparse.Namespace) -> int:
    branch = args.galaz
    if not branch:
        branch = git("rev-parse", "--abbrev-ref", "HEAD")
        if branch == "HEAD":
            raise CodemagicError("Odłączony HEAD: podaj --galaz.")
    if args.transkrypty not in TRANSCRIPT_MODES:
        raise CodemagicError(f"--transkrypty: {args.transkrypty} (dozwolone: {', '.join(TRANSCRIPT_MODES)}).")
    tests = " ".join(args.tylko_testy.split())
    if args.bez_testow:
        # Krok 21: sama kompilacja i IPA — wejście `testy=pomin` (codemagic.yaml).
        if args.workflow != "ios-build":
            raise CodemagicError("--bez-testow dotyczy tylko workflow ios-build.")
        if tests or args.zestaw:
            raise CodemagicError("--bez-testow wyklucza --tylko-testy i --zestaw.")
        if args.transkrypty != "porownaj":
            raise CodemagicError("--bez-testow wyklucza --transkrypty nagraj (bez testów nie ma transkryptów).")
    if args.zestaw:
        if tests:
            raise CodemagicError("--zestaw i --tylko-testy wykluczają się.")
        paths = git("diff", "--name-only", f"{args.od}...HEAD").splitlines()
        selection = tests_for_changes(paths)
        if selection is None:
            print(f"Zestaw „zmiany”: zmienione pliki wspólne (względem {args.od}) — wszystkie testy.")
        elif not selection:
            raise CodemagicError(f"Zestaw „zmiany”: zmiany względem {args.od} nie trafiają do przebiegu macOS.")
        else:
            tests = " ".join(selection)
            print(f"Zestaw „zmiany” (względem {args.od}): {tests}")
    if not TESTS_PATTERN.match(tests):
        raise CodemagicError("--tylko-testy: dozwolone litery, cyfry, _ / . - i spacje.")
    check_branch_pushed(branch)
    app = find_app(client)
    require_personal(client, app)
    running = client.get(f"/teams/{app['team_id']}/builds?app_id={app['id']}&status=building&page_size=10").get("data", [])
    for build in running:
        print(f"Uwaga: w toku jest przebieg {build['id']} ({status_text(build.get('status', '?'))}); nowy poczeka w kolejce.")
    body: dict[str, Any] = {"workflow_id": args.workflow, "branch": branch}
    if args.workflow == "ios-build":
        body["inputs"] = {"transkrypty": args.transkrypty, "tylko_testy": tests}
        if args.bez_testow:
            # Tylko przy --bez-testow: bez tej wartości Codemagic bierze domyślne „uruchom”.
            body["inputs"]["testy"] = "pomin"
    data = client.call("POST", f"/apps/{app['id']}/builds", body, ok=(200, 201, 202))
    build_id = data["data"]["id"]
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    LAST_BUILD_FILE.write_text(build_id + "\n", encoding="utf-8")
    settings = ""
    if args.workflow == "ios-build" and args.bez_testow:
        settings = ", sama kompilacja i IPA — bez testów"
    elif args.workflow == "ios-build":
        settings = f", transkrypty {args.transkrypty}, testy: {tests or 'wszystkie'}"
    print(f"Przyjęto przebieg {build_id}: workflow {args.workflow}, gałąź {branch}{settings}.")
    print(f"Strona przebiegu: https://codemagic.io/app/{app['id']}/build/{build_id}")
    return 0


def cmd_stan(client: Client, args: argparse.Namespace) -> int:
    build = get_build(client, resolve_build_id(args.id))
    print("\n".join(describe_build(build)))
    status = build.get("status")
    return 0 if status not in FINAL_STATUSES or status == "finished" else 1


def cmd_kroki(client: Client, args: argparse.Namespace) -> int:
    build_id = resolve_build_id(args.id)
    actions = get_actions(client, build_id)
    if not actions:
        print("Brak kroków (przebieg jeszcze się nie zaczął?).")
        return 0
    for number, action in enumerate(actions, 1):
        print(describe_action(number, action))
    return 0


def cmd_czekaj(client: Client, args: argparse.Namespace, sleep: Callable[[float], None] = time.sleep) -> int:
    build_id = resolve_build_id(args.id)
    deadline = time.monotonic() + args.limit * 60
    last_status = None
    reported: set[str] = set()
    errors = 0
    print(f"Czekam na przebieg {build_id} (sprawdzanie co {args.co} s, najwyżej {args.limit} min).", flush=True)
    while True:
        try:
            build = get_build(client, build_id)
            actions = get_actions(client, build_id) if build.get("started_at") else []
            errors = 0
        except CodemagicError as error:
            errors += 1
            print(f"Nie udało się odczytać stanu ({errors}/5): {error}", flush=True)
            if errors >= 5:
                raise
            sleep(args.co)
            continue
        # Najpierw zakończone kroki, potem zmiana stanu — w kolejności, w jakiej się wydarzyły.
        for number, action in enumerate(actions, 1):
            if action.get("status") and action.get("id") not in reported:
                reported.add(action.get("id"))
                print("Krok " + describe_action(number, action), flush=True)
        status = build.get("status", "?")
        if status != last_status:
            print(f"Stan: {status_text(status)}.", flush=True)
            last_status = status
        if status in FINAL_STATUSES:
            print("\n".join(describe_build(build)), flush=True)
            return 0 if status == "finished" else 1
        if time.monotonic() >= deadline:
            print(f"Przerwano czekanie po {args.limit} min; przebieg nadal trwa (stan: {status_text(status)}).", flush=True)
            return 3
        sleep(args.co)


def safe_extract(archive: Path, target: Path) -> int:
    """Rozpakowuje ZIP, odrzucając ścieżki wychodzące poza katalog docelowy."""
    root = target.resolve()
    count = 0
    with zipfile.ZipFile(archive) as zf:
        for member in zf.infolist():
            destination = (root / member.filename).resolve()
            if destination != root and root not in destination.parents:
                raise CodemagicError(f"Odrzucono podejrzaną ścieżkę w archiwum: {member.filename}")
            if member.is_dir():
                destination.mkdir(parents=True, exist_ok=True)
                continue
            destination.parent.mkdir(parents=True, exist_ok=True)
            with zf.open(member) as source, open(destination, "wb") as out:
                out.write(source.read())
            count += 1
    return count


def extract_flat(archive: Path, target: Path) -> int:
    """Rozpakowuje same pliki ZIP do jednego katalogu (bez ścieżek z archiwum).

    Codemagic pakuje artefakty nierozpoznanego rodzaju (tu podsumowanie.txt i wynik.txt)
    do zbiorczego `<projekt>_<numer>_artifacts.zip` z pełnymi ścieżkami ios/build/artefakty/.
    """
    count = 0
    with zipfile.ZipFile(archive) as zf:
        for member in zf.infolist():
            name = Path(member.filename.replace("\\", "/")).name
            if member.is_dir() or not name or name in (".", ".."):
                continue
            with zf.open(member) as source, open(target / name, "wb") as out:
                out.write(source.read())
            count += 1
    return count


def cmd_pobierz(client: Client, args: argparse.Namespace) -> int:
    build_id = resolve_build_id(args.id)
    build = get_build(client, build_id)
    target = Path(args.do) if args.do else STATE_DIR / build_id
    target.mkdir(parents=True, exist_ok=True)
    artifacts = build.get("artifacts") or []
    if not artifacts:
        print(f"Przebieg {build_id} ({status_text(build.get('status', '?'))}) nie ma artefaktów.")
        return 1
    for item in artifacts:
        name = Path(str(item.get("name", "artefakt"))).name
        size = client.download(item["short_lived_download_url"], target / name)
        print(f"Pobrano {name}, {format_size(size)}.")
        if name == "logi.zip":
            count = safe_extract(target / name, target / "logi")
            print(f"Rozpakowano {count} plików do {target / 'logi'}.")
        elif name.endswith("_artifacts.zip"):
            count = extract_flat(target / name, target)
            print(f"Rozpakowano {count} plików (podsumowanie, wynik) do {target}.")
    print(f"Katalog: {target}")
    result = target / "wynik.txt"
    summary = target / "podsumowanie.txt"
    if result.is_file():
        print(result.read_text(encoding="utf-8").strip())
    if summary.is_file():
        print(f"Podsumowanie: {summary}")
    status = build.get("status")
    return 0 if status == "finished" else 1


def cmd_anuluj(client: Client, args: argparse.Namespace) -> int:
    client.call("POST", f"/builds/{args.id}/cancel", ok=(200, 202, 204))
    print(f"Anulowano przebieg {args.id}.")
    return 0


def list_builds(client: Client, app: dict[str, Any], count: int) -> list[dict[str, Any]]:
    """Najnowsze przebiegi aplikacji (stronicowanie kursorem: pole `cursor` odpowiedzi)."""
    builds: list[dict[str, Any]] = []
    cursor = None
    seen: set[str] = set()
    while len(builds) < count:
        path = f"/teams/{app['team_id']}/builds?app_id={app['id']}&page_size={min(100, count)}"
        if cursor:
            path += "&cursor=" + urllib.parse.quote(str(cursor))
        data = client.get(path)
        page = data.get("data", [])
        builds.extend(page)
        cursor = data.get("cursor")
        if not page or not cursor or str(cursor) in seen:
            break
        seen.add(str(cursor))
    return builds[:count]


def cmd_przebiegi(client: Client, args: argparse.Namespace) -> int:
    app = find_app(client)
    builds = list_builds(client, app, args.ile)
    if not builds:
        print("Brak przebiegów.")
        return 0
    for build in builds:
        seconds = build_seconds(build)
        duration = f", {format_duration(seconds)}" if seconds is not None else ""
        where = build.get("branch") or build.get("tag") or "?"
        workflow = (build.get("workflow") or {}).get("id", "?")
        print(f"{build['id']}: {workflow}, {where}, {status_text(build.get('status', '?'))}, {clock(build.get('created_at'))}{duration}")
    return 0


def cmd_zuzycie(client: Client, args: argparse.Namespace) -> int:
    app = find_app(client)
    now = datetime.now(timezone.utc)
    month_start = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    total = 0
    count = 0
    for build in list_builds(client, app, 500):
        created = parse_time(build.get("created_at"))
        if not created or created < month_start:
            continue
        minutes = billed_minutes(build_seconds(build, now))
        total += minutes
        count += 1
    print(f"{now:%Y-%m}: {count} przebiegów tej aplikacji, około {total} min z 500 darmowych na mac_mini_m2.")
    print("Szacunek: czas każdego przebiegu zaokrąglony w górę do minuty; dokładny stan w Codemagic (Billing).")
    return 0


# --- wejście --------------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="codemagic.sh",
        description="Przebiegi macOS tej aplikacji w Codemagic (opis: docs/ios/codemagic.md).",
    )
    sub = parser.add_subparsers(dest="polecenie", required=True)
    sub.add_parser("aplikacje", help="aplikacje konta i ich właściciel")
    start = sub.add_parser("start", help="start przebiegu")
    start.add_argument("--galaz", help="gałąź (domyślnie bieżąca)")
    start.add_argument("--workflow", choices=WORKFLOWS, default="ios-build")
    start.add_argument("--transkrypty", choices=TRANSCRIPT_MODES, default="porownaj")
    start.add_argument("--tylko-testy", default="", help="np. \"ProgramistaUITests/FavoritesScreensTests\"")
    start.add_argument("--zestaw", choices=SETS, help="zmiany: klasy testów zmienionych ekranów (tańszy przebieg poprawek)")
    start.add_argument("--od", default="origin/main", help="punkt odniesienia zestawu „zmiany” (domyślnie origin/main)")
    start.add_argument(
        "--bez-testow", action="store_true",
        help="sama kompilacja (aplikacja i kod testów na symulator, urządzenie, IPA) bez uruchamiania testów",
    )
    for name, text in (("stan", "stan przebiegu"), ("kroki", "kroki przebiegu"), ("czekaj", "czekanie na koniec")):
        command = sub.add_parser(name, help=text)
        command.add_argument("id", nargs="?")
        if name == "czekaj":
            command.add_argument("--co", type=int, default=60, help="sekundy między sprawdzeniami (domyślnie 60)")
            command.add_argument("--limit", type=int, default=90, help="najdłuższe czekanie w minutach (domyślnie 90)")
    download = sub.add_parser("pobierz", help="pobranie artefaktów")
    download.add_argument("id", nargs="?")
    download.add_argument("--do", help="katalog docelowy (domyślnie ios/build/codemagic/<ID>)")
    cancel = sub.add_parser("anuluj", help="anulowanie przebiegu")
    cancel.add_argument("id")
    builds = sub.add_parser("przebiegi", help="ostatnie przebiegi")
    builds.add_argument("--ile", type=int, default=10)
    sub.add_parser("zuzycie", help="minuty w bieżącym miesiącu (szacunek)")
    return parser


COMMANDS: dict[str, Callable[[Client, argparse.Namespace], int]] = {
    "aplikacje": cmd_aplikacje,
    "start": cmd_start,
    "stan": cmd_stan,
    "kroki": cmd_kroki,
    "czekaj": cmd_czekaj,
    "pobierz": cmd_pobierz,
    "anuluj": cmd_anuluj,
    "przebiegi": cmd_przebiegi,
    "zuzycie": cmd_zuzycie,
}


def main(argv: list[str] | None = None, transport: Transport = urllib_transport) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    args = build_parser().parse_args(argv)
    try:
        client = Client(read_token(), transport)
        return COMMANDS[args.polecenie](client, args)
    except CodemagicError as error:
        print(f"Błąd: {error}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print("Przerwano.", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
