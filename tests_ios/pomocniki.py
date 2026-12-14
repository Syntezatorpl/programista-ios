"""Pomocniki testów mostu: wywołanie `bridge.call` i daty względem dziś.

Przyrządy pytest (`clean_bridge`, `initialized`, `web` …) są w `conftest.py`.
"""

from __future__ import annotations

import json
from datetime import date, timedelta

from programista_bridge import bridge

TODAY = date.today()


def call_bridge(method: str, args: dict | None = None) -> dict:
    output = bridge.call(method, json.dumps(args) if args is not None else None)
    assert isinstance(output, str)
    return json.loads(output)


def ok(method: str, args: dict | None = None) -> dict:
    response = call_bridge(method, args)
    assert response["ok"] is True, response
    return response["result"]


def error(method: str, args: dict | None = None) -> dict:
    response = call_bridge(method, args)
    assert response["ok"] is False, response
    return response["error"]


def iso(offset: int) -> str:
    """Data `TODAY + offset` dni w zapisie ISO."""
    return (TODAY + timedelta(days=offset)).isoformat()
