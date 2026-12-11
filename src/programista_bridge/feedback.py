"""Zgłoszenia błędów i sugestii: diagnostyka i treść zgłoszenia do udostępnienia.

Wzór: `gui/feedback_dialog.py` (formularz: kategoria, tytuł, opis, e-mail, „Dołącz
log”) i `sygnalista_reporter` (diagnostyka w `collect_diagnostics`, przygotowanie
logu w `prepare_log_file`). Port **niczego nie wysyła**: Sygnalista zakłada
zgłoszenia w repozytorium autora wersji desktop, a port nie ma na to zgody
(PLAN.md, sekcja 5, „Pomoc i pozostałe”). Most przygotowuje tekst i pliki, a Swift
przekazuje je do systemowego arkusza udostępniania (krok 10).

Diagnostyka nie zawiera danych osobowych: bez ścieżek plików, identyfikatora
instalacji i klucza serwera wyszukiwania, nazw ulubionych stacji ani e-maila.
"""

from __future__ import annotations

import json
import locale
import logging
import platform
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any

from programista_bridge.codec import bool_arg, str_arg
from programista_bridge.errors import BAD_ARGS, INVALID_INPUT, BridgeError
from programista_bridge.registry import method

_LOG = logging.getLogger("programista.bridge")

# Kategorie formularza desktopu (pole „Kategoria”: Błąd, Sugestia).
REPORT_KINDS = {"bug": "Błąd", "suggestion": "Sugestia"}
REPORTS_DIR_NAME = "reports"
KEEP_REPORTS = 5
# Log w zgłoszeniu: końcówka pliku, jak `prepare_log_file` (tam 5 MB przed kompresją).
MAX_LOG_BYTES = 2_000_000
APP_NAME = "Programista iOS"


def _bridge_api_version() -> int:
    from programista_bridge.bridge import BRIDGE_API_VERSION

    return BRIDGE_API_VERSION


def _os_info() -> dict[str, Any]:
    info: dict[str, Any] = {
        "system": platform.system(),
        "release": platform.release(),
        "machine": platform.machine(),
    }
    ios_ver = getattr(platform, "ios_ver", None)
    if callable(ios_ver) and sys.platform == "ios":
        try:
            ios = ios_ver()
            info.update(
                {"system": ios.system, "release": ios.release, "model": ios.model, "is_simulator": ios.is_simulator}
            )
        except Exception as e:  # noqa: BLE001 - diagnostyka nie może przerwać metody
            info["ios_ver_error"] = f"{type(e).__name__}: {e}"
    return info


def collect(rt: Any) -> dict[str, Any]:
    """Diagnostyka do zgłoszenia (układ zbliżony do `sygnalista_reporter.collect_diagnostics`)."""
    import bs4
    import requests

    from tvguide_app import __version__ as core_version

    from programista_bridge import lxml_shim

    status = rt.providers_status()
    favorites = rt.favorites_store.list_entries()
    a11y_filters = rt.settings_store.get_tv_accessibility_filters()
    search_filters = rt.settings_store.get_search_kind_filters()
    try:
        lang = locale.getlocale()
    except (ValueError, TypeError):  # pragma: no cover - zależne od platformy
        lang = (None, None)
    return {
        "app": {
            "name": APP_NAME,
            "version": rt.app_version,
            "user_agent": rt.user_agent,
            "bridge_api_version": _bridge_api_version(),
            "core_version": core_version,
        },
        "os": _os_info(),
        "python": {
            "python_version": platform.python_version(),
            "implementation": platform.python_implementation(),
        },
        "locale": {
            "locale": list(lang),
            "preferred_encoding": locale.getpreferredencoding(False),
            "tzname": list(time.tzname),
        },
        "libraries": {
            "bs4": bs4.__version__,
            "requests": requests.__version__,
            "lxml_shim_active": lxml_shim.is_active(),
        },
        "providers": [
            {
                "kind": k["kind"],
                "source": k["source"],
                "active_version": k["active_version"],
                "provider_count": k["provider_count"],
                "load_error": k["load_error"],
            }
            for k in status["kinds"]
        ],
        "settings": {
            "tv_accessibility_filters": {k: getattr(a11y_filters, k) for k in ("ad", "jm", "n")},
            "search_kind_filters": {
                k: getattr(search_filters, k) for k in ("tv", "radio", "tv_accessibility", "archive")
            },
            "favorites_count": len(favorites),
            "search_server_registered": rt.settings_store.get_hub_api_key() is not None,
        },
    }


@method("diagnostics", summary="Wersje aplikacji, rdzenia, paczek i systemu (bez danych osobowych).")
def diagnostics(rt: Any, args: dict[str, Any]) -> dict[str, Any]:  # noqa: ARG001
    return collect(rt)


def _log_file_arg(rt: Any, args: dict[str, Any]) -> Path | None:
    from programista_bridge.runtime import current_log_file, list_log_files

    value = str_arg(args, "log_file", required=False)
    if value is None:
        # Jak `_detect_log_path` na desktopie: plik logu bieżącego uruchomienia.
        return current_log_file()
    allowed = {str(p) for p in list_log_files(rt.paths.log_dir)}
    if value not in allowed:
        raise BridgeError(BAD_ARGS, "Argument „log_file” musi wskazywać plik z listy „log_path”.")
    return Path(value)


def _copy_log_tail(source: Path, dest: Path) -> dict[str, Any]:
    size = source.stat().st_size
    with source.open("rb") as f:
        if size > MAX_LOG_BYTES:
            f.seek(size - MAX_LOG_BYTES)
        data = f.read()
    dest.write_bytes(data)
    return {
        "path": str(dest),
        "name": dest.name,
        "source_name": source.name,
        "original_bytes": size,
        "bytes": len(data),
        "truncated": size > MAX_LOG_BYTES,
    }


def _prune_reports(directory: Path) -> None:
    sessions = sorted({p.name.split(".", 1)[0] for p in directory.iterdir() if p.is_file()}, reverse=True)
    for stale in sessions[KEEP_REPORTS:]:
        for path in directory.glob(f"{stale}.*"):
            try:
                path.unlink()
            except OSError:
                pass


def _report_text(
    *, kind_label: str, title: str, description: str, email: str | None, diag: dict[str, Any], log: dict[str, Any] | None
) -> str:
    app, os_info = diag["app"], diag["os"]
    system = " ".join(str(os_info.get(k) or "") for k in ("system", "release")).strip()
    if os_info.get("model"):
        system += f" ({os_info['model']})"
    lines = [
        f"Kategoria: {kind_label}",
        f"Tytuł: {title}",
        "",
        "Opis:",
        description,
        "",
    ]
    if email:
        lines += [f"E-mail: {email}", ""]
    lines += [
        f"Aplikacja: {app['name']} {app['version']} (rdzeń {app['core_version']}, most {app['bridge_api_version']})",
        f"System: {system}",
        "Paczki dostawców: "
        + ", ".join(f"{p['kind']}={p['active_version'] or 'wbudowane'}" for p in diag["providers"]),
        f"Log: {log['name'] if log else 'nie dołączono'}",
        "",
        "Diagnostyka:",
        json.dumps(diag, ensure_ascii=False, indent=2),
    ]
    return "\n".join(lines) + "\n"


@method("feedback_prepare", summary="Treść zgłoszenia i pliki do udostępnienia (bez wysyłki).")
def feedback_prepare(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    kind = str_arg(args, "kind", required=False) or "bug"
    if kind not in REPORT_KINDS:
        raise BridgeError(BAD_ARGS, f"Nieznana kategoria „{kind}”. Dozwolone: bug, suggestion.")
    title = (str_arg(args, "title", required=False) or "").strip()
    description = (str_arg(args, "description", required=False) or "").strip()
    # Te same komunikaty i ta sama kolejność sprawdzania co w `FeedbackDialog._on_send`.
    if not title:
        raise BridgeError(INVALID_INPUT, "Tytuł jest wymagany.")
    if not description:
        raise BridgeError(INVALID_INPUT, "Opis jest wymagany.")
    email = (str_arg(args, "email", required=False) or "").strip() or None
    include_log = bool_arg(args, "include_log", True)
    log_source = _log_file_arg(rt, args) if include_log else None

    directory = rt.paths.cache_dir / REPORTS_DIR_NAME
    directory.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    base = f"zgloszenie-{stamp}"
    counter = 2
    while any(directory.glob(f"{base}.*")):
        base = f"zgloszenie-{stamp}-{counter}"
        counter += 1

    diag = collect(rt)
    log = None
    if log_source is not None and log_source.is_file():
        log = _copy_log_tail(log_source, directory / f"{base}.log.txt")
    kind_label = REPORT_KINDS[kind]
    text = _report_text(
        kind_label=kind_label, title=title, description=description, email=email, diag=diag, log=log
    )
    report_file = directory / f"{base}.txt"
    report_file.write_text(text, encoding="utf-8")
    _prune_reports(directory)
    _LOG.info("Przygotowano zgłoszenie (%s, log: %s)", kind, "tak" if log else "nie")
    return {
        "kind": kind,
        "kind_label": kind_label,
        "subject": f"{APP_NAME}: {kind_label.lower()} — {title}",
        "text": text,
        "report_file": str(report_file),
        "log": log,
        "attachments": [str(report_file)] + ([log["path"]] if log else []),
        "diagnostics": diag,
    }
