"""Wejście mostu dla aplikacji iOS: `call(metoda, json_argumentów) -> json`.

Swift woła wyłącznie funkcję `call`. Odpowiedź jest zawsze poprawnym JSON-em:

- `{"ok": true, "result": …}` albo
- `{"ok": false, "error": {"code": …, "message": …, "type": …, "details": …}}`,
  gdzie `message` jest po polsku, a `details` zawiera ślad stosu (do logów).

Kontrakt (metody, kształty, kody błędów, współbieżność): `docs/ios/bridge-api.md`.
`call` można wołać równolegle z wielu wątków (zob. `concurrency.RuntimeGate`).

Import modułu włącza obejście `lxml` i — na iOS — kieruje `SSL_CERT_FILE`
na plik `certifi`.
"""

from __future__ import annotations

import json
import logging
import os
import platform
import sys
import time
import uuid
from datetime import date
from pathlib import Path
from typing import Any, Callable

from programista_bridge import lxml_shim

# Wersja kontraktu. Od wersji 3 (krok 4) kontrakt jest zamrożony: każda zmiana
# wymaga podniesienia wersji i nowych przykładowych odpowiedzi (`ios/ProgramistaKit/Fixtures`).
# 1 — krok 2 (szkic), 2 — krok 3, 3 — krok 4 (zamrożony), 4 — krok 11 (`update_providers`
# bez nowych paczek nie unieważnia list ani indeksu udogodnień), 5 — krok 20 (`full_day`),
# 6 — krok 28 (minione dni: `past_days`, `can_load_earlier`, `earlier_days`).
BRIDGE_API_VERSION = 6

# Domyślny adres dla `selftest_https`: ten sam plik, który pobiera aktualizacja dostawców.
DEFAULT_HTTPS_URL = (
    "https://github.com/michaldziwisz/programista-providers/releases/latest/download/latest.json"
)

_LOG = logging.getLogger("programista.bridge")
_runtime: Any = None  # programista_bridge.runtime.Runtime | None
_ssl_cert_file_configured: str | None = None


def configure_ssl_ca() -> str | None:
    """Ustawia `SSL_CERT_FILE` na `certifi` na iOS i tam, gdzie OpenSSL nie ma certyfikatów.

    Na iOS OpenSSL wbudowany w Pythona nie widzi systemowego magazynu certyfikatów.
    `requests` (używany przez rdzeń) i tak korzysta z `certifi`, ale paczki `rmf24`
    i `rmffm` wołają `urllib.request` z `ssl.create_default_context()`, które czyta
    właśnie `SSL_CERT_FILE`.

    Na iOS `certifi` jest używany zawsze, bez sprawdzania domyślnych ścieżek OpenSSL:
    symulator widzi system plików Maca (tam ścieżki istnieją), a iPhone nie, więc
    sprawdzanie dawałoby na symulatorze inną gałąź kodu niż na telefonie. Na Linuksie,
    macOS z certyfikatami i Windows nic nie zmienia.
    """
    global _ssl_cert_file_configured
    existing = os.environ.get("SSL_CERT_FILE")
    if existing:
        return existing
    if sys.platform == "win32":
        return None
    import ssl

    defaults = ssl.get_default_verify_paths()
    if sys.platform != "ios" and (
        (defaults.cafile and os.path.isfile(defaults.cafile))
        or (defaults.capath and os.path.isdir(defaults.capath))
    ):
        return None
    try:
        import certifi
    except ImportError:
        return None
    os.environ["SSL_CERT_FILE"] = certifi.where()
    _ssl_cert_file_configured = certifi.where()
    return _ssl_cert_file_configured


lxml_shim.install()
configure_ssl_ca()

# Import po obejściu lxml: moduły rdzenia importują bs4. Import modułów rejestruje metody.
from programista_bridge import a11y, archive, feedback, methods, search, television  # noqa: E402,F401
from programista_bridge.codec import bool_arg, parse_args, str_arg  # noqa: E402
from programista_bridge.concurrency import RuntimeGate  # noqa: E402
from programista_bridge.errors import (  # noqa: E402
    BAD_ARGS,
    NOT_INITIALIZED,
    SELFTEST_FAILED,
    UNKNOWN_METHOD,
    BridgeError,
    error_from_exception,
)
from programista_bridge.registry import METHODS, method  # noqa: E402

_gate = RuntimeGate()


# --- pomocnicze -----------------------------------------------------------------


def _json_default(value: object) -> object:
    if isinstance(value, date):
        return value.isoformat()
    if isinstance(value, Path):
        return str(value)
    if isinstance(value, (set, frozenset, tuple)):
        return list(value)
    return repr(value)


def _check(name: str, fn: Callable[[], str]) -> dict[str, Any]:
    try:
        return {"name": name, "ok": True, "detail": fn()}
    except Exception as e:  # noqa: BLE001 - diagnostyka ma zebrać każdy błąd
        return {"name": name, "ok": False, "detail": f"{type(e).__name__}: {e}"}


def _check_ssl() -> str:
    import ssl

    context = ssl.create_default_context()
    ca_count = context.cert_store_stats().get("x509_ca", 0)
    return f"{ssl.OPENSSL_VERSION}; certyfikaty CA w kontekście domyślnym: {ca_count}"


def _check_hashlib() -> str:
    import hashlib

    digest = hashlib.sha256(b"programista").hexdigest()
    return f"sha256 działa ({digest[:12]}…)"


def _check_sqlite3() -> str:
    import sqlite3

    conn = sqlite3.connect(":memory:")
    try:
        conn.execute("CREATE TABLE t (v TEXT)")
        conn.execute("INSERT INTO t VALUES (?)", ("zażółć",))
        (value,) = conn.execute("SELECT v FROM t").fetchone()
    finally:
        conn.close()
    if value != "zażółć":
        raise RuntimeError("odczyt nie zgadza się z zapisem")
    return f"SQLite {sqlite3.sqlite_version}"


def _check_zlib() -> str:
    import zlib

    data = ("gęślą jaźń " * 100).encode("utf-8")
    if zlib.decompress(zlib.compress(data)) != data:
        raise RuntimeError("dekompresja nie zgadza się z danymi")
    return f"zlib {zlib.ZLIB_RUNTIME_VERSION}"


def _check_etree() -> str:
    import xml.etree.ElementTree as ET

    root = ET.fromstring("<a><b>ok</b></a>")
    if root.findtext("b") != "ok":
        raise RuntimeError("niepoprawny wynik parsowania")
    return "parsowanie XML działa"


def _check_bs4_lxml_name() -> str:
    from bs4 import BeautifulSoup

    soup = BeautifulSoup("<p class='t'>Zażółć</p>", "lxml")
    text = soup.find("p", class_="t").get_text()
    if text != "Zażółć":
        raise RuntimeError("niepoprawny wynik parsowania")
    return f"parser „lxml”: {type(soup.builder).__name__}"


def _os_description() -> dict[str, Any]:
    info: dict[str, Any] = {"system": platform.system(), "release": platform.release()}
    ios_ver = getattr(platform, "ios_ver", None)
    if callable(ios_ver) and sys.platform == "ios":
        try:
            ios = ios_ver()
            info.update(
                {
                    "system": ios.system,
                    "release": ios.release,
                    "model": ios.model,
                    "is_simulator": ios.is_simulator,
                }
            )
        except Exception as e:  # noqa: BLE001 - diagnostyka nie może przerwać ping
            info["ios_ver_error"] = f"{type(e).__name__}: {e}"
    return info


# --- metody bez środowiska ------------------------------------------------------


@method("ping", runtime=False, summary="Wersje i stan modułów; działa bez init.")
def _ping(_args: dict[str, Any]) -> dict[str, Any]:
    import bs4
    import requests

    from tvguide_app import __version__ as core_version

    return {
        "bridge_api_version": BRIDGE_API_VERSION,
        "python_version": platform.python_version(),
        "python": sys.version,
        "platform": sys.platform,
        "machine": platform.machine(),
        "os": _os_description(),
        "core_version": core_version,
        "bs4_version": bs4.__version__,
        "requests_version": requests.__version__,
        "lxml_shim_active": lxml_shim.is_active(),
        "real_lxml_available": lxml_shim.lxml_available(),
        "ssl_cert_file": os.environ.get("SSL_CERT_FILE"),
        "ssl_cert_file_set_by_bridge": _ssl_cert_file_configured is not None,
        "dont_write_bytecode": sys.dont_write_bytecode,
        "initialized": _runtime is not None,
        "methods": sorted(METHODS),
        "modules": [
            _check("ssl", _check_ssl),
            _check("hashlib", _check_hashlib),
            _check("sqlite3", _check_sqlite3),
            _check("zlib", _check_zlib),
            _check("xml.etree.ElementTree", _check_etree),
            _check("bs4", _check_bs4_lxml_name),
        ],
        "sys_path": list(sys.path),
    }


def _init_result(runtime: Any, *, reused: bool) -> dict[str, Any]:
    from tvguide_app import __version__ as core_version

    return {
        "reused": reused,
        "bridge_api_version": BRIDGE_API_VERSION,
        "paths": runtime.paths.as_dict(),
        "core_version": core_version,
        "app_version": runtime.app_version,
        "user_agent": runtime.user_agent,
        "pruned": {
            "cache_entries": runtime.pruned_cache_entries,
            "search_items": runtime.pruned_search_items,
        },
        "kinds": methods.kinds_json(),
        "providers": runtime.providers_status(),
    }


@method("init", runtime=False, summary="Tworzy środowisko rdzenia w podanych katalogach.")
def _init(args: dict[str, Any]) -> dict[str, Any]:
    global _runtime
    from programista_bridge.runtime import Runtime, RuntimePaths, configure_logging

    from tvguide_app import __version__ as core_version

    data_dir = Path(str_arg(args, "data_dir"))
    cache_dir = Path(str_arg(args, "cache_dir"))
    log_dir_arg = str_arg(args, "log_dir", required=False)
    log_dir = Path(log_dir_arg) if log_dir_arg else cache_dir / "logs"
    app_version = str_arg(args, "app_version", required=False) or "0.0.0"
    reinit = bool_arg(args, "reinit", False)
    paths = RuntimePaths(data_dir=data_dir, cache_dir=cache_dir, log_dir=log_dir)

    def reusable(runtime: Any) -> bool:
        return (
            runtime is not None
            and not reinit
            and runtime.paths == paths
            and runtime.app_version == app_version
        )

    # Szybka ścieżka bez wyłączności: aplikacja woła init przy każdym starcie widoku.
    with _gate.shared():
        if reusable(_runtime):
            return _init_result(_runtime, reused=True)

    with _gate.exclusive():
        if reusable(_runtime):
            return _init_result(_runtime, reused=True)
        if _runtime is not None:
            _runtime.close()
            _runtime = None
        log_file = configure_logging(paths.log_dir)
        runtime = Runtime(paths, app_version=app_version)
        _runtime = runtime
        _LOG.info(
            "init: Python %s, rdzeń %s, aplikacja %s, most %s, parser lxml: %s, log %s",
            platform.python_version(),
            core_version,
            app_version,
            BRIDGE_API_VERSION,
            "obejście" if lxml_shim.is_active() else "lxml",
            log_file,
        )
        _LOG.info(
            "init: usunięto przeterminowane wpisy cache: %s, indeksu wyszukiwania: %s",
            runtime.pruned_cache_entries,
            runtime.pruned_search_items,
        )
        return _init_result(runtime, reused=False)


# --- testy własne (bramka kroku 2) ----------------------------------------------


@method("selftest_cache", summary="Zapis i odczyt w pliku cache SQLite.")
def _selftest_cache(runtime: Any, _args: dict[str, Any]) -> dict[str, Any]:
    """Zapis i odczyt w prawdziwym pliku cache SQLite (także wpis kompresowany zlib)."""
    key = f"programista-ios:selftest:{uuid.uuid4().hex}"
    payload = {"tekst": "Zażółć gęślą jaźń", "liczba": 42}
    big_text = "Programista " * 20_000  # ponad 200 000 znaków: rdzeń kompresuje taki wpis
    runtime.cache.set_json(key, payload, ttl_seconds=600)
    runtime.cache.set_text(key + ":duzy", big_text, ttl_seconds=600)
    json_ok = runtime.cache.get_json(key) == payload
    big_ok = runtime.cache.get_text(key + ":duzy") == big_text
    if not (json_ok and big_ok):
        raise BridgeError(SELFTEST_FAILED, "Odczyt z cache SQLite nie zgadza się z zapisem.")
    return {
        "path": str(runtime.paths.cache_db),
        "size_bytes": runtime.paths.cache_db.stat().st_size,
        "json_roundtrip": json_ok,
        "compressed_roundtrip": big_ok,
    }


@method("selftest_https", network=True, summary="Jedno zapytanie HTTPS przez requests i urllib.")
def _selftest_https(runtime: Any, args: dict[str, Any]) -> dict[str, Any]:
    """Jedno prawdziwe zapytanie HTTPS: klientem rdzenia (requests) i przez urllib."""
    url = str_arg(args, "url", required=False) or DEFAULT_HTTPS_URL
    if not url.startswith("https://"):
        raise BridgeError(BAD_ARGS, "Adres musi zaczynać się od https://.")

    started = time.perf_counter()
    text = runtime.http.get_text(url, timeout_seconds=20.0)
    result: dict[str, Any] = {
        "url": url,
        "requests": {
            "ok": True,
            "chars": len(text),
            "elapsed_ms": round((time.perf_counter() - started) * 1000, 1),
        },
    }

    import urllib.request

    started = time.perf_counter()
    try:
        request = urllib.request.Request(url, headers={"User-Agent": runtime.user_agent})
        with urllib.request.urlopen(request, timeout=20) as response:  # noqa: S310 - stały https
            body = response.read()
            status = response.status
        result["urllib"] = {
            "ok": True,
            "status": status,
            "bytes": len(body),
            "elapsed_ms": round((time.perf_counter() - started) * 1000, 1),
        }
    except Exception as e:  # noqa: BLE001 - wynik diagnostyczny, nie przerywa metody
        result["urllib"] = {"ok": False, "error": f"{type(e).__name__}: {e}"}
    return result


# --- wejście --------------------------------------------------------------------


def _dispatch(method_name: str, args: dict[str, Any]) -> Any:
    spec = METHODS.get(method_name)
    if spec is None:
        raise BridgeError(UNKNOWN_METHOD, f"Nieznana metoda mostu: „{method_name}”.")
    if not spec.needs_runtime:
        return spec.handler(args)
    with _gate.shared():
        runtime = _runtime
        if runtime is None:
            raise BridgeError(
                NOT_INITIALIZED, "Most nie jest zainicjowany. Najpierw wywołaj „init”."
            )
        return spec.handler(runtime, args)


def call(method: str, args_json: str | None = None) -> str:
    """Wywołuje metodę mostu. Nigdy nie rzuca wyjątku: błąd wraca jako JSON.

    Bezpieczna wątkowo: wiele wywołań może biec naraz (zob. `docs/ios/bridge-api.md`).
    """
    started = time.perf_counter()
    try:
        args = parse_args(args_json)
        response: dict[str, Any] = {"ok": True, "result": _dispatch(method, args)}
    except BridgeError as e:
        response = {"ok": False, "error": {"code": e.code, "message": e.message}}
    except Exception as e:  # noqa: BLE001 - każdy błąd ma wrócić do Swifta jako JSON
        response = {"ok": False, "error": error_from_exception(e)}
    elapsed_ms = (time.perf_counter() - started) * 1000
    if response["ok"]:
        _LOG.info("%s: ok (%.0f ms)", method, elapsed_ms)
    else:
        error = response["error"]
        _LOG.warning("%s: %s %s (%.0f ms)", method, error["code"], error["message"], elapsed_ms)
        if "details" in error:
            _LOG.warning("%s", error["details"])
    return json.dumps(response, ensure_ascii=False, default=_json_default)


def _reset_for_tests() -> None:
    """Zamyka środowisko uruchomieniowe (tylko testy i narzędzia)."""
    global _runtime
    from programista_bridge.runtime import close_logging

    with _gate.exclusive():
        if _runtime is not None:
            _runtime.close()
        _runtime = None
        close_logging()
