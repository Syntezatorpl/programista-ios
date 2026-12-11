"""Wybiera (albo tworzy) symulator do testów w CI i wypisuje listę dostępnych.

Preferowany jest „iPhone SE (3rd generation)” z najnowszym środowiskiem iOS —
ten sam rozmiar ekranu (375 pt) co urządzenie testowe właściciela. Obrazy
GitHub Actions z Xcode 26 nie mają go gotowego, więc w razie potrzeby skrypt
go tworzy (`xcrun simctl create`). Gdy typu urządzenia nie ma, bierze
najmniejszy dostępny iPhone i wyraźnie to wypisuje.

Wynik: wiersze `udid=…`, `name=…`, `runtime=…` dopisane do $GITHUB_OUTPUT.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys

NAME = os.environ.get("SIMULATOR_NAME", "iPhone SE (3rd generation)")
TYPE = os.environ.get("SIMULATOR_TYPE", "com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation")
# Najmniejsze ekrany najpierw, gdy SE nie da się utworzyć.
FALLBACK_ORDER = ("iPhone 17e", "iPhone 16e", "iPhone 17", "iPhone 16")


def simctl(*args: str) -> str:
    return subprocess.run(["xcrun", "simctl", *args], check=True, capture_output=True, text=True).stdout


def version_key(runtime: dict) -> tuple[int, ...]:
    return tuple(int(part) for part in runtime.get("version", "0").split(".") if part.isdigit())


def main() -> int:
    data = json.loads(simctl("list", "-j", "devices", "runtimes", "devicetypes"))
    runtimes = [
        r for r in data["runtimes"]
        if r.get("isAvailable") and r.get("platform", "iOS") == "iOS" and "iOS" in r.get("identifier", "")
    ]
    if not runtimes:
        print("Brak dostępnych środowisk iOS w symulatorze.", file=sys.stderr)
        return 1
    runtimes.sort(key=version_key, reverse=True)
    print("Środowiska iOS: " + ", ".join(f"{r['name']} ({r['identifier']})" for r in runtimes))
    runtime = runtimes[0]

    devices = [d for d in data["devices"].get(runtime["identifier"], []) if d.get("isAvailable")]
    print(f"Urządzenia w {runtime['name']}: " + ", ".join(d["name"] for d in devices))
    supported = {t.get("identifier") for t in runtime.get("supportedDeviceTypes", [])}
    known_types = {t["identifier"] for t in data["devicetypes"]}

    chosen = next((d for d in devices if d["name"] == NAME), None)
    if chosen is not None:
        udid, name = chosen["udid"], chosen["name"]
        print(f"Używam istniejącego symulatora {name}")
    elif TYPE in known_types and (not supported or TYPE in supported):
        udid = simctl("create", NAME, TYPE, runtime["identifier"]).strip()
        name = NAME
        print(f"Utworzono symulator {name} w {runtime['name']}")
    else:
        fallback = next(
            (d for wanted in FALLBACK_ORDER for d in devices if d["name"] == wanted),
            next((d for d in devices if d["name"].startswith("iPhone")), None),
        )
        if fallback is None:
            print("Brak jakiegokolwiek symulatora iPhone.", file=sys.stderr)
            return 1
        udid, name = fallback["udid"], fallback["name"]
        print(f"UWAGA: typ {TYPE} niedostępny w {runtime['name']}; zastępczo {name}")

    print(f"Symulator: {name}, {runtime['name']}, {udid}")
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as f:
            f.write(f"udid={udid}\nname={name}\nruntime={runtime['name']}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
