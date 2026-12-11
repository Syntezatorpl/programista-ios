"""Korzeń kompozycji rdzenia `tvguide_app.core` dla aplikacji iOS.

Odtwarza `MainFrame.__init__` z `tvguide_app/gui/main_frame.py` bez wxPython
i bez `platformdirs`: katalogi danych, cache i logów podaje aplikacja (Swift),
bo na iOS wolno pisać tylko do kontenera aplikacji. Kolejność i parametry jak
na desktopie:

1. `SqliteCache` (`cache.sqlite3`) z usunięciem przeterminowanych wpisów;
2. `HttpClient` z własnym nagłówkiem User-Agent portu;
3. `SearchIndex` (`search.sqlite3` obok cache) z usunięciem wpisów starszych niż 90 dni;
4. dostawcy wbudowani jako zapas i `ProviderPackService` z paczkami z dysku;
5. `CachedScheduleProvider` / `CachedArchiveProvider` z tymi samymi czasami ważności
   (TV 6 h, udogodnienia i radio 24 h, archiwum 365 dni);
6. `FavoritesStore`, `FavoritesProvider`, `SettingsStore`;
7. `HubClient` (serwer wyszukiwania autora) z nagłówkiem User-Agent portu.

Desktop rejestruje klucz API serwera wyszukiwania zaraz po starcie
(`_ensure_hub_api_key`); most robi to dopiero przy pierwszym wyszukiwaniu
(`HubClient.search` sam woła `ensure_api_key`), bo `init` nie sięga do sieci.

Poza obiektami rdzenia środowisko ma stan, który na desktopie trzymają zakładki:
pamięć list (`listings`), indeks udogodnień (`a11y`), wyszukiwania (`search_sessions`)
i zadania w tle (`jobs`).
"""

from __future__ import annotations

import logging
import logging.handlers
import threading
from dataclasses import dataclass
from datetime import date, datetime
from pathlib import Path

from tvguide_app import __version__ as CORE_VERSION
from tvguide_app.core.cache import SqliteCache
from tvguide_app.core.favorites import FavoritesStore
from tvguide_app.core.http import HttpClient
from tvguide_app.core.hub_api import HubClient
from tvguide_app.core.provider_packs.loader import PackStore
from tvguide_app.core.provider_packs.service import ProviderPackService
from tvguide_app.core.provider_packs.wrappers import (
    CompositeArchiveProvider,
    CompositeScheduleProvider,
    EmptyScheduleProvider,
)
from tvguide_app.core.providers.base import ScheduleProvider
from tvguide_app.core.providers.favorites import FavoritesProvider
from tvguide_app.core.providers.fandom_archive import FandomArchiveProvider
from tvguide_app.core.providers.polskieradio import PolskieRadioProvider
from tvguide_app.core.providers.teleman import TelemanProvider
from tvguide_app.core.schedule_cache import CachedArchiveProvider, CachedScheduleProvider
from tvguide_app.core.search_index import SearchIndex
from tvguide_app.core.settings import SettingsStore

from programista_bridge.a11y import A11yState
from programista_bridge.jobs import JobRegistry
from programista_bridge.listings import ListingMemo
from programista_bridge.search import SearchSessions

# Ten sam adres co w aplikacji desktop (`gui/main_frame.py`).
PROVIDERS_BASE_URL = (
    "https://github.com/michaldziwisz/programista-providers/releases/latest/download/"
)

# Rodzaje ramówek dostawców (reguły metod mostu: `programista_bridge.kinds`).
SCHEDULE_KINDS = ("tv", "tv_accessibility", "radio", "favorites")
PACK_KINDS = ("tv", "tv_accessibility", "radio", "archive")

# Czasy ważności cache ramówek — jak w `MainFrame.__init__`.
TTL_TV = 6 * 3600
TTL_TV_ACCESSIBILITY = 24 * 3600
TTL_RADIO = 24 * 3600
TTL_ARCHIVE = 365 * 24 * 3600

# Nagłówek HttpClient na desktopie: "programista/0.1 (+desktop)".
USER_AGENT_TEMPLATE = "programista-ios/{version} (+ios)"

# Logi: jeden plik na uruchomienie (jak `app._configure_logging` na desktopie),
# ale z limitem — zostaje tyle najnowszych plików, a każdy ma ograniczony rozmiar.
LOG_FILE_PREFIX = "programista-"
LOG_KEEP_FILES = 5
LOG_MAX_BYTES = 1_000_000
LOG_BACKUPS_PER_FILE = 1

BRIDGE_LOGGER = "programista"
_log_lock = threading.Lock()
_log_handler: logging.Handler | None = None
_log_file: Path | None = None
_last_session: tuple[str, int] | None = None


def user_agent_for(app_version: str) -> str:
    return USER_AGENT_TEMPLATE.format(version=app_version)


@dataclass(frozen=True)
class RuntimePaths:
    """Katalogi aplikacji. Na iOS: dane w Application Support, cache i logi w Caches."""

    data_dir: Path
    cache_dir: Path
    log_dir: Path

    @property
    def cache_db(self) -> Path:
        return self.cache_dir / "cache.sqlite3"

    @property
    def search_db(self) -> Path:
        # Na desktopie: `cache_path.with_name("search.sqlite3")`.
        return self.cache_dir / "search.sqlite3"

    @property
    def providers_dir(self) -> Path:
        return self.data_dir / "providers"

    @property
    def favorites_file(self) -> Path:
        return self.data_dir / "favorites.json"

    @property
    def settings_file(self) -> Path:
        return self.data_dir / "settings.json"

    def as_dict(self) -> dict[str, str]:
        # Same teksty: Swift dekoduje `paths` jako [String: String].
        data = {
            "data_dir": str(self.data_dir),
            "cache_dir": str(self.cache_dir),
            "log_dir": str(self.log_dir),
            "cache_db": str(self.cache_db),
            "search_db": str(self.search_db),
            "providers_dir": str(self.providers_dir),
            "favorites_file": str(self.favorites_file),
            "settings_file": str(self.settings_file),
        }
        log_file = current_log_file()
        if log_file is not None:
            data["log_file"] = str(log_file)
        return data


# --- logi -----------------------------------------------------------------------


def _session_base(path: Path) -> str:
    # "programista-20261208-101500-2.log.1" → "programista-20261208-101500-2"
    return path.name.split(".log", 1)[0]


def _session_sort_key(path: Path) -> tuple[str, int, str]:
    # Znacznik czasu, potem licznik uruchomień z tej samej sekundy ("-2", "-3", …),
    # potem pełna nazwa (plik główny przed kopiami rotacji ".log.1").
    stamp = _session_base(path)[len(LOG_FILE_PREFIX) :]
    parts = stamp.split("-")
    counter = int(parts[2]) if len(parts) > 2 and parts[2].isdigit() else 1
    return ("-".join(parts[:2]), counter, path.name)


def list_log_files(log_dir: Path) -> list[Path]:
    """Pliki logów mostu w katalogu, od najnowszego uruchomienia."""
    if not log_dir.is_dir():
        return []
    files = [
        p
        for p in log_dir.iterdir()
        if p.is_file() and p.name.startswith(LOG_FILE_PREFIX) and ".log" in p.name
    ]
    newest_first = sorted(files, key=_session_sort_key, reverse=True)
    # W obrębie jednego uruchomienia: plik główny przed kopią rotacji.
    by_session: dict[str, list[Path]] = {}
    for path in newest_first:
        by_session.setdefault(_session_base(path), []).append(path)
    return [p for paths in by_session.values() for p in sorted(paths, key=lambda q: q.name)]


def prune_log_files(log_dir: Path, *, keep: int = LOG_KEEP_FILES) -> list[Path]:
    """Usuwa pliki starszych uruchomień, zostawiając `keep` najnowszych (z kopiami rotacji).

    Plik bieżącego uruchomienia nie jest usuwany nigdy.
    """
    sessions: list[str] = []
    for path in list_log_files(log_dir):
        base = _session_base(path)
        if base not in sessions:
            sessions.append(base)
    stale = set(sessions[max(keep, 1) :])
    current = current_log_file()
    if current is not None:
        stale.discard(_session_base(current))
    removed: list[Path] = []
    for path in list_log_files(log_dir):
        if _session_base(path) in stale:
            try:
                path.unlink()
                removed.append(path)
            except OSError:
                pass
    return removed


def _new_log_path(log_dir: Path) -> Path:
    """Nazwa z czasem uruchomienia; kolejne uruchomienia w tej samej sekundzie dostają
    rosnący licznik (także gdy starszy plik z tej sekundy został już usunięty)."""
    global _last_session
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    counter = 1
    for path in list_log_files(log_dir):
        other_stamp, other_counter, _name = _session_sort_key(path)
        if other_stamp == stamp:
            counter = max(counter, other_counter + 1)
    if _last_session is not None and _last_session[0] == stamp:
        counter = max(counter, _last_session[1] + 1)
    _last_session = (stamp, counter)
    suffix = "" if counter == 1 else f"-{counter}"
    return log_dir / f"{LOG_FILE_PREFIX}{stamp}{suffix}.log"


def configure_logging(log_dir: Path, *, keep: int = LOG_KEEP_FILES) -> Path:
    """Nowy plik logu dla tego uruchomienia i usunięcie najstarszych.

    Obsługa pliku wisi na głównym loggerze (jak na desktopie), więc trafiają do
    niego także ostrzeżenia rdzenia i paczek dostawców; komunikaty mostu
    (logger `programista`) od poziomu INFO.
    """
    global _log_handler, _log_file
    with _log_lock:
        _close_logging_locked()
        log_dir.mkdir(parents=True, exist_ok=True)
        path = _new_log_path(log_dir)
        handler = logging.handlers.RotatingFileHandler(
            path, maxBytes=LOG_MAX_BYTES, backupCount=LOG_BACKUPS_PER_FILE, encoding="utf-8"
        )
        handler.setLevel(logging.INFO)
        handler.setFormatter(
            logging.Formatter("%(asctime)s [%(levelname)s] %(threadName)s %(name)s: %(message)s")
        )
        logging.getLogger().addHandler(handler)
        logging.getLogger(BRIDGE_LOGGER).setLevel(logging.INFO)
        _log_handler = handler
        _log_file = path
    prune_log_files(log_dir, keep=keep)
    return path


def _close_logging_locked() -> None:
    global _log_handler, _log_file
    if _log_handler is not None:
        logging.getLogger().removeHandler(_log_handler)
        _log_handler.close()
    _log_handler = None
    _log_file = None


def close_logging() -> None:
    with _log_lock:
        _close_logging_locked()


def current_log_file() -> Path | None:
    return _log_file


# --- środowisko -----------------------------------------------------------------


class Runtime:
    """Obiekty rdzenia złożone tak jak w `MainFrame.__init__` aplikacji desktop."""

    def __init__(self, paths: RuntimePaths, *, app_version: str) -> None:
        self.paths = paths
        self.app_version = app_version
        self.user_agent = user_agent_for(app_version)
        for directory in (paths.data_dir, paths.cache_dir, paths.log_dir, paths.providers_dir):
            directory.mkdir(parents=True, exist_ok=True)

        self.cache = SqliteCache(paths.cache_db)
        self.pruned_cache_entries = self.cache.prune_expired()

        # Port przedstawia się własnym nagłówkiem (PLAN.md, 6.4). Nagłówki wpisane na stałe
        # w kodzie autora (aktualizator paczek, moduły rmf24/rmffm) opisuje bridge-api.md.
        self.http = HttpClient(self.cache, user_agent=self.user_agent)
        self.search_index = SearchIndex(paths.search_db)
        self.pruned_search_items = self.search_index.prune()
        self.teleman_provider = TelemanProvider(self.http)

        self.providers = ProviderPackService(
            self.http,
            base_url=PROVIDERS_BASE_URL,
            store=PackStore(paths.providers_dir),
            # Paczki sprawdzają `min_app_version` względem wersji rdzenia, jak na desktopie.
            app_version=CORE_VERSION,
            fallback_tv=self.teleman_provider,
            fallback_tv_accessibility=EmptyScheduleProvider(),
            fallback_radio=PolskieRadioProvider(self.http),
            fallback_archive=FandomArchiveProvider(self.http, year=date.today().year),
        )
        self.providers.load_installed()
        # Jedna aktualizacja paczek naraz (desktop też nie uruchamia dwóch równocześnie).
        self.update_lock = threading.Lock()

        self.tv_provider = CachedScheduleProvider(
            self.providers.runtime.tv, self.cache, kind="tv", ttl_seconds=TTL_TV
        )
        self.tv_accessibility_provider = CachedScheduleProvider(
            self.providers.runtime.tv_accessibility,
            self.cache,
            kind="tv_accessibility",
            ttl_seconds=TTL_TV_ACCESSIBILITY,
        )
        self.radio_provider = CachedScheduleProvider(
            self.providers.runtime.radio, self.cache, kind="radio", ttl_seconds=TTL_RADIO
        )
        self.archive_provider = CachedArchiveProvider(
            self.providers.runtime.archive, self.cache, ttl_seconds=TTL_ARCHIVE
        )

        self.favorites_store = FavoritesStore(paths.favorites_file)
        self.favorites_provider = FavoritesProvider(
            self.favorites_store, tv=self.tv_provider, radio=self.radio_provider
        )
        self.settings_store = SettingsStore(paths.settings_file)
        # Serwer wyszukiwania autora; desktop: `HubClient(settings, app_version, user_agent)`.
        self.hub = HubClient(
            self.settings_store, app_version=app_version, user_agent=self.user_agent
        )
        # Ostatnie listy stacji i dni rodzajów (odpowiednik stanu zakładek desktopu).
        self.listings = ListingMemo()
        self.jobs = JobRegistry()
        self.a11y = A11yState()
        self.search_sessions = SearchSessions()

    def schedule_provider(self, kind: str) -> ScheduleProvider:
        providers: dict[str, ScheduleProvider] = {
            "tv": self.tv_provider,
            "tv_accessibility": self.tv_accessibility_provider,
            "radio": self.radio_provider,
            "favorites": self.favorites_provider,
        }
        return providers[kind]

    def _reloadables(self) -> dict[str, object]:
        return {
            "tv": self.providers.runtime.tv,
            "tv_accessibility": self.providers.runtime.tv_accessibility,
            "radio": self.providers.runtime.radio,
            "archive": self.providers.runtime.archive,
        }

    def inner_providers(self, kind: str) -> list[object]:
        """Aktualni dostawcy danego rodzaju paczki (bez opakowań)."""
        delegate = self._reloadables()[kind]._get()  # noqa: SLF001 - aktualny delegat
        inner = getattr(delegate, "_providers", None)
        return list(inner) if isinstance(inner, list) else [delegate]

    def providers_status(self) -> dict[str, object]:
        """Stan paczek dostawców: wersje aktywne i zainstalowane, źródło delegata, błędy."""
        store = self.providers._store  # noqa: SLF001 - tylko odczyt, rdzeń nie ma publicznego gettera
        active = store.active_versions()
        reloadables = self._reloadables()
        kinds: list[dict[str, object]] = []
        for kind in PACK_KINDS:
            delegate = reloadables[kind]._get()  # noqa: SLF001 - aktualny delegat
            from_pack = isinstance(delegate, (CompositeScheduleProvider, CompositeArchiveProvider))
            inner = self.inner_providers(kind)
            kinds.append(
                {
                    "kind": kind,
                    "source": "pack" if from_pack else "builtin",
                    "provider_id": delegate.provider_id,
                    "provider_class": type(delegate).__name__,
                    "provider_count": len(inner),
                    "providers": [
                        {
                            "provider_id": str(getattr(p, "provider_id", "")),
                            "display_name": str(getattr(p, "display_name", "")),
                        }
                        for p in inner
                    ],
                    "active_version": active.get(kind),
                    "installed_versions": store.list_installed_versions(kind),
                    "load_error": self.providers.last_load_errors.get(kind),
                }
            )
        return {
            "base_url": PROVIDERS_BASE_URL,
            "providers_dir": str(store.root),
            "user_agent": self.user_agent,
            "kinds": kinds,
        }

    def close(self) -> None:
        # Najpierw zadania w tle (korzystają z baz), potem bazy.
        self.jobs.close()
        self.cache.close()
        self.search_index.close()
