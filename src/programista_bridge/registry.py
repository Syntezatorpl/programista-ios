"""Rejestr metod mostu.

Każda metoda jest zwykłą funkcją Pythona zarejestrowaną dekoratorem `@method`.
Metody z `runtime=True` dostają środowisko (`Runtime`) i biegną pod blokadą
współdzieloną (`concurrency.RuntimeGate.shared`); pozostałe tylko argumenty.
"""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass
from typing import Any

# Wersja kontraktu (`docs/ios/bridge-api.md`). Kontrakt jest zamrożony: każda zmiana metod,
# argumentów, kształtów odpowiedzi albo kodów błędów podnosi wersję i wymaga przegenerowania
# przykładowych odpowiedzi (`ios/ProgramistaKit/Fixtures`).
BRIDGE_API_VERSION = 6


@dataclass(frozen=True)
class MethodSpec:
    name: str
    handler: Callable[..., Any]
    needs_runtime: bool
    # Czy wywołanie może sięgnąć do sieci (wtedy interfejs traktuje je jako długie).
    network: bool
    summary: str


METHODS: dict[str, MethodSpec] = {}


def method(
    name: str, *, runtime: bool = True, network: bool = False, summary: str = ""
) -> Callable[[Callable[..., Any]], Callable[..., Any]]:
    def register(fn: Callable[..., Any]) -> Callable[..., Any]:
        if name in METHODS:
            raise RuntimeError(f"Metoda „{name}” jest już zarejestrowana.")
        METHODS[name] = MethodSpec(
            name=name, handler=fn, needs_runtime=runtime, network=network, summary=summary
        )
        return fn

    return register
