"""Most z wiersza poleceń: ręczne próby i nagrywanie przykładowych odpowiedzi.

Użycie (z katalogu głównego repozytorium; polecenia `uv`: docs/ios/budowanie-i-testy.md):

    python -m programista_bridge call <metoda> ['<json argumentów>']
    python -m programista_bridge call <metoda> klucz=wartość [klucz=wartość …]
    python -m programista_bridge methods

Przed każdą metodą poza `ping` i `init` narzędzie samo wywołuje `init`
z katalogami w `--home` (domyślnie zmienna `PROGRAMISTA_BRIDGE_HOME` albo
`~/.programista-ios-cli`), więc pobrane paczki dostawców, cache, ulubione
i ustawienia zostają między uruchomieniami.

Wartość w postaci `klucz=wartość` jest czytana jako JSON, a gdy się nie da —
jako tekst (`kind=radio`, `force_refresh=true`, `source={"provider_id": …}`).
Ta postać omija kłopoty z cudzysłowami w PowerShell.

Kod wyjścia: 0 — `ok: true`, 1 — błąd zwrócony przez most, 2 — złe użycie.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
from pathlib import Path
from typing import Any

HOME_ENV_VAR = "PROGRAMISTA_BRIDGE_HOME"
NO_AUTO_INIT = frozenset({"ping", "init"})


def default_home() -> Path:
    value = os.environ.get(HOME_ENV_VAR, "").strip()
    return Path(value) if value else Path.home() / ".programista-ios-cli"


def home_init_args(home: Path, app_version: str) -> dict[str, Any]:
    return {
        "data_dir": str(home / "data"),
        "cache_dir": str(home / "cache"),
        "log_dir": str(home / "logs"),
        "app_version": app_version,
    }


class UsageError(Exception):
    pass


def parse_call_arguments(tokens: list[str]) -> dict[str, Any]:
    """`['{"kind": "radio"}']` albo `['kind=radio', 'force_refresh=true']` → słownik."""
    if not tokens:
        return {}
    if len(tokens) == 1 and tokens[0].lstrip().startswith("{"):
        try:
            value = json.loads(tokens[0])
        except json.JSONDecodeError as e:
            raise UsageError(f"Argumenty nie są poprawnym JSON-em: {e}") from e
        if not isinstance(value, dict):
            raise UsageError("Argumenty JSON muszą być obiektem.")
        return value
    args: dict[str, Any] = {}
    for token in tokens:
        key, sep, raw = token.partition("=")
        if not sep or not key.strip():
            raise UsageError(f"Oczekiwano „klucz=wartość”, jest „{token}”.")
        try:
            args[key.strip()] = json.loads(raw)
        except json.JSONDecodeError:
            args[key.strip()] = raw
    return args


def _configure_stdout() -> None:
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                reconfigure(encoding="utf-8")
            except (OSError, ValueError):
                pass


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="python -m programista_bridge",
        description="Wywołania mostu Programisty iOS z wiersza poleceń.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    call_parser = sub.add_parser("call", help="wywołaj metodę mostu")
    call_parser.add_argument("method", help="nazwa metody, np. list_days")
    call_parser.add_argument(
        "arguments", nargs="*", help="obiekt JSON albo pary klucz=wartość"
    )
    call_parser.add_argument("--home", type=Path, default=None, help="katalog danych narzędzia")
    call_parser.add_argument("--app-version", default="cli", help="wersja w nagłówku User-Agent")
    call_parser.add_argument("--no-init", action="store_true", help="nie wołaj init automatycznie")
    call_parser.add_argument("--compact", action="store_true", help="JSON w jednej linii")
    call_parser.add_argument("--output", type=Path, default=None, help="zapisz odpowiedź do pliku (UTF-8)")
    call_parser.add_argument("--timing", action="store_true", help="czas wywołania na stderr")

    sub.add_parser("methods", help="lista metod mostu")
    return parser


def _format(response: dict[str, Any], *, compact: bool) -> str:
    if compact:
        return json.dumps(response, ensure_ascii=False, separators=(",", ":"))
    return json.dumps(response, ensure_ascii=False, indent=2)


def main(argv: list[str] | None = None) -> int:
    _configure_stdout()
    parser = _build_parser()
    try:
        options = parser.parse_args(sys.argv[1:] if argv is None else argv)
    except SystemExit as e:
        return int(e.code or 0) if e.code in (0, None) else 2

    from programista_bridge.bridge import call
    from programista_bridge.registry import METHODS

    if options.command == "methods":
        for name in sorted(METHODS):
            spec = METHODS[name]
            flags = []
            if not spec.needs_runtime:
                flags.append("bez init")
            if spec.network:
                flags.append("sieć")
            suffix = f" [{', '.join(flags)}]" if flags else ""
            print(f"{name}{suffix} — {spec.summary}")
        return 0

    try:
        args = parse_call_arguments(options.arguments)
    except UsageError as e:
        print(f"Błąd: {e}", file=sys.stderr)
        return 2

    home = options.home or default_home()
    if options.method not in NO_AUTO_INIT and not options.no_init:
        init_response = json.loads(call("init", json.dumps(home_init_args(home, options.app_version))))
        if not init_response.get("ok"):
            print(_format(init_response, compact=options.compact))
            return 1

    started = time.perf_counter()
    raw = call(options.method, json.dumps(args, ensure_ascii=False))
    elapsed = time.perf_counter() - started
    response = json.loads(raw)
    text = _format(response, compact=options.compact)
    if options.output is not None:
        options.output.parent.mkdir(parents=True, exist_ok=True)
        options.output.write_text(text + "\n", encoding="utf-8")
    else:
        print(text)
    error = response.get("error") if isinstance(response, dict) else None
    if isinstance(error, dict) and error.get("details"):
        print(error["details"], file=sys.stderr)
    if options.timing:
        print(f"{options.method}: {elapsed * 1000:.0f} ms", file=sys.stderr)
    return 0 if response.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main())
