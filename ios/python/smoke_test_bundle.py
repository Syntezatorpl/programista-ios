"""Test dymny złożonego katalogu Pythona aplikacji (`ios/build/python-app`).

Uruchamia most tak, jak zrobi to aplikacja iOS: interpreter izolowany
(bez site-packages systemu), na ścieżce tylko biblioteka standardowa,
`app/`, a `app_packages/` dodane przez `site.addsitedir`. Dzięki temu wykrywa
brakujące zależności w paczce aplikacji przed budowaniem aplikacji na macOS.

Wywołuje tę samą sekwencję co test na symulatorze, z prawdziwą siecią:
ping, init, selftest_cache, selftest_https, list_sources/list_days dla radia,
update_providers (prawdziwe paczki z programista-providers), providers_status
i ponownie list_sources (oczekiwane więcej stacji niż 6 wbudowanych).

Użycie (z katalogu głównego repozytorium):
    uv run --no-project --python 3.13 python -I -S ios/python/smoke_test_bundle.py \
        --bundle ios/build/python-app --work ios/build/smoke
"""

from __future__ import annotations

import argparse
import json
import site
import sys
import time
from pathlib import Path

BUILTIN_RADIO_STATIONS = 6


def _print(label: str, response: dict, elapsed: float) -> None:
    shown = json.loads(json.dumps(response))
    error = shown.get("error")
    if isinstance(error, dict) and error.get("details"):
        print(error["details"])
        error["details"] = "(wyżej)"
    if label == "ping":
        shown["result"]["sys_path"] = f"({len(shown['result']['sys_path'])} pozycji)"
    print(f"=== {label} ({elapsed * 1000:.0f} ms) ===")
    print(json.dumps(shown, ensure_ascii=False, indent=2)[:6000], flush=True)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--bundle", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--offline", action="store_true", help="pomiń kroki wymagające sieci")
    args = parser.parse_args()

    if sys.flags.no_site == 0 or sys.flags.isolated == 0:
        print("Uruchom z -I -S (interpreter izolowany, bez site-packages).", file=sys.stderr)
        return 2

    bundle = args.bundle.resolve()
    sys.path.insert(0, str(bundle / "app"))
    site.addsitedir(str(bundle / "app_packages"))

    failures: list[str] = []

    t0 = time.perf_counter()
    from programista_bridge.bridge import call  # noqa: E402 - ścieżki ustawione wyżej

    print(f"Import mostu: {(time.perf_counter() - t0) * 1000:.0f} ms")

    def step(method: str, call_args: dict | None = None, *, label: str | None = None) -> dict:
        started = time.perf_counter()
        response = json.loads(call(method, json.dumps(call_args or {})))
        _print(label or method, response, time.perf_counter() - started)
        if not response.get("ok"):
            failures.append(f"{label or method}: {response.get('error', {}).get('message')}")
        return response

    ping = step("ping")
    if ping.get("ok"):
        result = ping["result"]
        for module in result["modules"]:
            if not module["ok"]:
                failures.append(f"moduł {module['name']}: {module['detail']}")
        if not result["lxml_shim_active"]:
            failures.append("obejście lxml nieaktywne (w paczce aplikacji nie ma lxml)")
        import bs4
        import requests

        for module in (bs4, requests):
            if not str(Path(module.__file__).resolve()).startswith(str(bundle)):
                failures.append(f"{module.__name__} spoza paczki aplikacji: {module.__file__}")

    work = args.work.resolve()
    step("init", {
        "data_dir": str(work / "Application Support" / "Programista"),
        "cache_dir": str(work / "Caches" / "Programista"),
        "app_version": "smoke",
        "reinit": True,
    })
    step("selftest_cache")
    before = step("list_sources", {"kind": "radio"}, label="list_sources (przed aktualizacją)")
    step("list_days", {"kind": "radio"}, label="list_days (przed aktualizacją)")

    if not args.offline:
        https = step("selftest_https")
        if https.get("ok") and not https["result"]["urllib"]["ok"]:
            failures.append(f"urllib: {https['result']['urllib']['error']}")
        update = step("update_providers", {"force_check": True})
        if update.get("ok") and update["result"]["load_errors"]:
            failures.append(f"błędy ładowania paczek: {update['result']['load_errors']}")
        step("providers_status")
        after = step("list_sources", {"kind": "radio"}, label="list_sources (po aktualizacji)")
        step("list_days", {"kind": "radio"}, label="list_days (po aktualizacji)")
        if after.get("ok"):
            count = after["result"]["count"]
            print(f"Stacje radiowe: przed {before.get('result', {}).get('count')}, po {count}")
            if count <= BUILTIN_RADIO_STATIONS:
                failures.append(f"po aktualizacji tylko {count} stacji radiowych")

    if failures:
        print("NIEPOWODZENIA:\n- " + "\n- ".join(failures))
        return 1
    print("Test dymny paczki aplikacji: OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
