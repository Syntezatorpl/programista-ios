"""Bieżąca data dla metod mostu — jedno miejsce, które testy i generator przykładowych
odpowiedzi mogą podmienić (`ios/python/generate_fixtures.py` ustala stałą datę).

„Dziś” to lokalna data urządzenia w chwili wywołania (zob. `docs/ios/bridge-api.md`).
"""

from __future__ import annotations

from datetime import date


def today() -> date:
    return date.today()
