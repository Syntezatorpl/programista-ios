"""Testy skryptów przebiegu na Macu (bez sieci i bez Xcode): podsumowanie wyników
`ios/ci/xcresult_summary.py`, krok `narzedzia` i limity czasu w `ios/ci/macos-ci.sh`
i `ios/ci/lokalnie.sh`.

    uv run --no-project --python 3.13 python -m unittest discover -s ios/ci -p "test_*.py" -v
"""

from __future__ import annotations

import contextlib
import io
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import xcresult_summary as xs  # noqa: E402


class XcresultSummaryTests(unittest.TestCase):
    def test_summary_with_failure(self) -> None:
        summary = {
            "result": "Failed",
            "totalTestCount": 38,
            "passedTests": 37,
            "failedTests": 1,
            "skippedTests": 0,
            "expectedFailures": 0,
            "devicesAndConfigurations": [
                {"device": {"deviceName": "iPhone SE (3rd generation)", "platform": "iOS Simulator", "osVersion": "26.5"}}
            ],
            "testFailures": [
                {
                    "testIdentifierString": "TelevisionScreensTests/test06_stationListErrorThenRetry()",
                    "targetName": "ProgramistaUITests",
                    "failureText": "Audyt   dostępności\nDynamic Type",
                }
            ],
        }
        lines = xs.describe_summary(summary)
        self.assertEqual(
            lines[0],
            "Wynik testów: niezaliczony; wszystkich 38, zaliczonych 37, niezaliczonych 1, pominiętych 0, oczekiwanych błędów 0.",
        )
        self.assertIn("Urządzenie: iPhone SE (3rd generation), iOS Simulator 26.5", lines)
        self.assertIn(
            "- TelevisionScreensTests/test06_stationListErrorThenRetry() (ProgramistaUITests): Audyt dostępności Dynamic Type",
            lines,
        )

    def test_tests_tree(self) -> None:
        tests = {
            "testNodes": [
                {
                    "nodeType": "Test Plan",
                    "name": "Programista",
                    "children": [
                        {
                            "nodeType": "UI test bundle",
                            "name": "ProgramistaUITests",
                            "children": [
                                {
                                    "nodeType": "Test Suite",
                                    "name": "TelevisionScreensTests",
                                    "children": [
                                        {"nodeType": "Test Case", "name": "test01()", "result": "Passed", "durationInSeconds": 40.2},
                                        {"nodeType": "Test Case", "name": "test06()", "result": "Failed", "durationInSeconds": 61},
                                    ],
                                }
                            ],
                        }
                    ],
                }
            ]
        }
        lines = xs.describe_tests(tests)
        self.assertIn("- TelevisionScreensTests: niezaliczony 1, zaliczony 1", lines)
        self.assertEqual(lines[-2:], ["- TelevisionScreensTests/test06(): 61 s", "- TelevisionScreensTests/test01(): 40 s"])

    def test_main_reads_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            summary = Path(tmp) / "s.json"
            summary.write_text(json.dumps({"result": "Passed", "totalTestCount": 2, "passedTests": 2}), encoding="utf-8")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = xs.main([str(summary), str(Path(tmp) / "brak.json")])
        self.assertEqual(code, 0)
        self.assertIn("Wynik testów: zaliczony; wszystkich 2, zaliczonych 2", out.getvalue())



class ToolsStepTests(unittest.TestCase):
    """Krok `narzedzia` pobiera uv dla Maca z procesorem Apple (arm64) i Intel (x86_64)."""

    REPO = Path(__file__).resolve().parents[2]

    def setUp(self) -> None:
        self.script = (self.REPO / "ios/ci/macos-ci.sh").read_text(encoding="utf-8")

    def test_uv_pinned_for_both_architectures(self) -> None:
        sums = dict(re.findall(r'^UV_SHA256_(ARM64|X86_64)="([0-9a-f]{64})"', self.script, flags=re.MULTILINE))
        self.assertEqual(set(sums), {"ARM64", "X86_64"})
        self.assertNotEqual(sums["ARM64"], sums["X86_64"])
        self.assertNotIn('UV_SHA256="', self.script)

    def test_tools_step_picks_archive_by_architecture(self) -> None:
        self.assertIn('uv_cel="aarch64-apple-darwin"', self.script)
        self.assertIn('uv_cel="x86_64-apple-darwin"', self.script)
        self.assertIn('uv_sha="$UV_SHA256_ARM64"', self.script)
        self.assertIn('uv_sha="$UV_SHA256_X86_64"', self.script)
        self.assertIn("/uv-${uv_cel}.tar.gz", self.script)
        self.assertIn('echo "${uv_sha}  $tmp/uv.tar.gz" | shasum -a 256 -c -', self.script)
        # Krok nie przerywa się na Macu z procesorem Intel.
        self.assertNotIn('if [ "$arch" != "arm64" ]', self.script)


class TimeLimitsTests(unittest.TestCase):
    """Limity czasu: krok testów i pojedynczy test. `macos-ci.sh` ma wartości domyślne,
    a `lokalnie.sh` ustawia własne (docs/ios/budowanie-i-testy.md)."""

    REPO = Path(__file__).resolve().parents[2]

    def test_test_step_limit_is_100_minutes(self) -> None:
        script = (self.REPO / "ios/ci/macos-ci.sh").read_text(encoding="utf-8")
        # Limit ze zmiennej, domyślnie 100 minut.
        self.assertIn('LIMIT_TESTOW="${PROGRAMISTA_LIMIT_TESTOW_SEKUNDY:-6000}"', script)
        self.assertIn('limit "$LIMIT_TESTOW" xcodebuild test-without-building', script)
        self.assertIn('koniec_limitu "$rc" "$LIMIT_TESTOW"', script)
        self.assertNotIn("limit 4200", script)

    def test_single_test_limit_is_10_minutes_by_default(self) -> None:
        script = (self.REPO / "ios/ci/macos-ci.sh").read_text(encoding="utf-8")
        # Limit pojedynczego testu ze zmiennej, domyślnie 10 minut.
        self.assertIn('LIMIT_TESTU="${PROGRAMISTA_LIMIT_TESTU_SEKUNDY:-600}"', script)
        self.assertIn('-maximum-test-execution-time-allowance "$LIMIT_TESTU"', script)
        self.assertNotIn("-maximum-test-execution-time-allowance 600", script)

    def test_local_script_runs_all_steps_with_longer_limit(self) -> None:
        script = (self.REPO / "ios/ci/lokalnie.sh").read_text(encoding="utf-8")
        # 300 minut na krok testów i 30 minut na pojedynczy test.
        self.assertIn("limit_min=300", script)
        self.assertIn("PROGRAMISTA_LIMIT_TESTOW_SEKUNDY=$((limit_min * 60))", script)
        self.assertIn("PROGRAMISTA_LIMIT_TESTU_SEKUNDY=1800", script)
        for step in ("wejscia", "symulator", "budowanie-symulator", "testy", "budowanie-urzadzenie", "ipa", "podsumowanie"):
            self.assertIn(f" {step}", script)
        self.assertIn("bash ios/ci/macos-ci.sh wynik", script)
        # Wyniki kroków z poprzedniego przebiegu nie mogą wpłynąć na nowy.
        self.assertIn("rm -rf ios/build/ci-stan", script)


if __name__ == "__main__":
    unittest.main()
