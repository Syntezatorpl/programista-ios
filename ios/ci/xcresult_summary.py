"""Krótki tekstowy opis wyników testów z pakietu .xcresult (Xcode 16 i nowsze).

Wejście: JSON z `xcrun xcresulttool get test-results summary --path <pakiet>` i opcjonalnie
JSON z `xcrun xcresulttool get test-results tests --path <pakiet>`. Wyjście: liczby testów,
liczby w każdej klasie testów, lista niezaliczonych z komunikatami — zwięźle, do czytania
czytnikiem ekranu.

    python3 ios/ci/xcresult_summary.py summary.json [tests.json]

Działa na Pythonie 3.9+ (systemowy python3 na maszynach Codemagic), bez zależności.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any, Iterator

RESULT_PL = {
    "Passed": "zaliczony",
    "Failed": "niezaliczony",
    "Skipped": "pominięty",
    "Expected Failure": "oczekiwany błąd",
    "unknown": "nieznany",
}
MAX_FAILURE_TEXT = 400


def _number(data: dict[str, Any], key: str) -> int:
    value = data.get(key, 0)
    return value if isinstance(value, int) else 0


def describe_summary(summary: dict[str, Any]) -> list[str]:
    result = summary.get("result", "nieznany")
    lines = [
        f"Wynik testów: {RESULT_PL.get(result, result)}; "
        f"wszystkich {_number(summary, 'totalTestCount')}, "
        f"zaliczonych {_number(summary, 'passedTests')}, "
        f"niezaliczonych {_number(summary, 'failedTests')}, "
        f"pominiętych {_number(summary, 'skippedTests')}, "
        f"oczekiwanych błędów {_number(summary, 'expectedFailures')}."
    ]
    for device in summary.get("devicesAndConfigurations", []) or []:
        info = device.get("device", {}) if isinstance(device, dict) else {}
        name = info.get("deviceName") or info.get("modelName")
        if name:
            lines.append(f"Urządzenie: {name}, {info.get('platform', '')} {info.get('osVersion', '')}".rstrip())
    failures = summary.get("testFailures", []) or []
    if failures:
        lines.append("Niezaliczone:")
        for failure in failures:
            name = failure.get("testIdentifierString") or failure.get("testName") or "?"
            target = failure.get("targetName")
            text = " ".join(str(failure.get("failureText", "")).split())
            if len(text) > MAX_FAILURE_TEXT:
                text = text[: MAX_FAILURE_TEXT - 1] + "…"
            where = f" ({target})" if target else ""
            lines.append(f"- {name}{where}: {text}")
    return lines


def _walk(nodes: list[dict[str, Any]], suite: str | None = None) -> Iterator[tuple[str | None, dict[str, Any]]]:
    for node in nodes or []:
        kind = node.get("nodeType")
        if kind == "Test Case":
            yield suite, node
            continue
        next_suite = node.get("name") if kind == "Test Suite" else suite
        yield from _walk(node.get("children", []) or [], next_suite)


def describe_tests(tests: dict[str, Any]) -> list[str]:
    per_suite: dict[str, dict[str, int]] = {}
    slow: list[tuple[float, str]] = []
    for suite, case in _walk(tests.get("testNodes", []) or []):
        name = suite or "bez klasy"
        counts = per_suite.setdefault(name, {})
        result = case.get("result", "unknown")
        counts[result] = counts.get(result, 0) + 1
        seconds = case.get("durationInSeconds")
        if isinstance(seconds, (int, float)):
            slow.append((float(seconds), f"{name}/{case.get('name', '?')}"))
    if not per_suite:
        return []
    lines = ["Klasy testów:"]
    for name in sorted(per_suite):
        counts = per_suite[name]
        parts = [f"{RESULT_PL.get(result, result)} {count}" for result, count in sorted(counts.items())]
        lines.append(f"- {name}: {', '.join(parts)}")
    if slow:
        slow.sort(reverse=True)
        lines.append("Najdłuższe testy:")
        lines.extend(f"- {name}: {seconds:.0f} s" for seconds, name in slow[:5])
    return lines


def main(argv: list[str]) -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if not argv:
        print("Użycie: xcresult_summary.py summary.json [tests.json]", file=sys.stderr)
        return 2
    summary = json.loads(Path(argv[0]).read_text(encoding="utf-8"))
    lines = describe_summary(summary)
    if len(argv) > 1 and Path(argv[1]).is_file():
        try:
            lines.extend(describe_tests(json.loads(Path(argv[1]).read_text(encoding="utf-8"))))
        except (ValueError, AttributeError) as error:
            lines.append(f"Nie udało się odczytać listy testów: {error}")
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
