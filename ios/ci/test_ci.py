"""Testy pomocników CI (bez sieci): ios/ci/codemagic.py i ios/ci/xcresult_summary.py.

    uv run --no-project --python 3.13 python -m unittest discover -s ios/ci -p "test_*.py" -v
"""

from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_codemagic_yaml as cy  # noqa: E402
import codemagic as cm  # noqa: E402
import xcresult_summary as xs  # noqa: E402

TOKEN = "TOKEN-DO-TESTU-123"
APP_ID = "app-1"
TEAM_ID = "team-osobisty"


class FakeTransport:
    """Atrapa HTTP: odpowiedzi według (metoda, ścieżka bez zapytania), zapis żądań."""

    def __init__(self, routes: dict[tuple[str, str], object]) -> None:
        self.routes = routes
        self.requests: list[urllib.request.Request] = []

    def __call__(self, request: urllib.request.Request) -> cm.Response:
        self.requests.append(request)
        path = request.full_url.split("?", 1)[0]
        for prefix in (cm.API, ""):
            key = (request.get_method(), path[len(prefix):] if prefix and path.startswith(prefix) else path)
            if key in self.routes:
                value = self.routes[key]
                if callable(value):
                    value = value(request)
                if isinstance(value, cm.Response):
                    return value
                return cm.Response(200, json.dumps(value).encode("utf-8"))
        return cm.Response(404, b"{}")

    def headers(self, index: int) -> dict[str, str]:
        request = self.requests[index]
        merged = dict(request.header_items())
        return {key.lower(): value for key, value in merged.items()}


def app_routes(team_id: str = TEAM_ID) -> dict[tuple[str, str], object]:
    return {
        ("GET", "/user/apps"): {"data": [{"id": APP_ID, "name": "programista-ios", "archived": False}], "total_pages": 1},
        ("GET", f"/apps/{APP_ID}"): {
            "data": {
                "id": APP_ID,
                "name": "programista-ios",
                "team_id": team_id,
                "repository": {"url": "https://github.com/Syntezatorpl/programista-ios"},
                "settings_source": "file",
                "archived": False,
            }
        },
        ("GET", "/user/teams"): {"data": [{"id": TEAM_ID, "name": "Osobiste", "personal": True}], "total_pages": 1},
        ("GET", f"/teams/{team_id}/builds"): {"data": [], "cursor": None, "page_size": 10},
    }


def sample_build(status: str = "finished", **extra: object) -> dict[str, object]:
    build: dict[str, object] = {
        "id": "b-1",
        "app_id": APP_ID,
        "workflow": {"id": "ios-build", "source": "file"},
        "status": status,
        "index": 3,
        "branch": "ios/krok-15-codemagic",
        "commit": {"hash": "0123456789abcdef", "message": "Krok 15: Codemagic\n\nOpis"},
        "build_inputs": {"transkrypty": "porownaj", "tylko_testy": ""},
        "instance_type": "mac_mini_m2",
        "config": {"xcode_version": "26.6"},
        "created_at": "2026-12-08T20:00:00Z",
        "started_at": "2026-12-08T20:00:30Z",
        "finished_at": "2026-12-08T20:21:10Z",
        "artifacts": [
            {"name": "podsumowanie.txt", "size_in_bytes": 2048, "short_lived_download_url": "https://api.codemagic.io/artifacts/x/y/podsumowanie.txt"},
        ],
    }
    build.update(extra)
    return build


class StateDirMixin(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        state = Path(self._tmp.name)
        patches = [
            mock.patch.object(cm, "STATE_DIR", state),
            mock.patch.object(cm, "LAST_BUILD_FILE", state / "ostatni-przebieg.txt"),
            mock.patch.object(cm, "APP_FILE", state / "aplikacja.txt"),
            mock.patch.dict(os.environ, {"CM_APP_ID": ""}),
        ]
        for patch in patches:
            patch.start()
            self.addCleanup(patch.stop)
        self.addCleanup(self._tmp.cleanup)
        self.state = state


class TokenAndHttpTests(StateDirMixin):
    def test_token_only_in_header_for_codemagic(self) -> None:
        transport = FakeTransport({("GET", "/user/apps"): {"data": [], "total_pages": 1}})
        client = cm.Client(TOKEN, transport)
        client.pages("/user/apps")
        request = transport.requests[0]
        self.assertNotIn(TOKEN, request.full_url)
        self.assertEqual(transport.headers(0)["x-auth-token"], TOKEN)
        # Nagłówek nieprzenoszony przy przekierowaniach.
        self.assertNotIn("X-auth-token", request.headers)
        self.assertIn("X-auth-token", request.unredirected_hdrs)

    def test_refuses_token_for_other_hosts(self) -> None:
        client = cm.Client(TOKEN, FakeTransport({}))
        with self.assertRaises(cm.CodemagicError):
            client._request("GET", "https://example.com/plik", auth=True)
        self.assertFalse(cm.is_trusted("http://codemagic.io/api"))
        self.assertFalse(cm.is_trusted("https://codemagic.io.example.com/"))
        self.assertTrue(cm.is_trusted("https://api.codemagic.io/artifacts/a/b/c.ipa"))

    def test_download_tries_without_token_first(self) -> None:
        url = "https://api.codemagic.io/artifacts/a/b/logi.zip"

        def artifact(request: urllib.request.Request) -> cm.Response:
            if request.unredirected_hdrs.get("X-auth-token") == TOKEN:
                return cm.Response(200, b"dane")
            return cm.Response(401, b"")

        transport = FakeTransport({("GET", url): artifact})
        client = cm.Client(TOKEN, transport)
        target = self.state / "logi.zip"
        self.assertEqual(client.download(url, target), 4)
        self.assertEqual(target.read_bytes(), b"dane")
        self.assertNotIn("x-auth-token", transport.headers(0))
        self.assertEqual(transport.headers(1)["x-auth-token"], TOKEN)

    def test_download_never_sends_token_elsewhere(self) -> None:
        url = "https://storage.example.com/podpisany/logi.zip"
        transport = FakeTransport({("GET", url): cm.Response(403, b"")})
        client = cm.Client(TOKEN, transport)
        with self.assertRaises(cm.CodemagicError):
            client.download(url, self.state / "x")
        self.assertEqual(len(transport.requests), 1)
        self.assertNotIn("x-auth-token", transport.headers(0))

    def test_error_messages_without_token(self) -> None:
        response = cm.Response(402, json.dumps({"detail": "no free minutes"}).encode())
        text = cm.describe_http_error("POST", "/apps/x/builds", response)
        self.assertIn("HTTP 402", text)
        self.assertIn("1. dnia miesiąca", text)
        self.assertNotIn(TOKEN, text)

    def test_read_token_from_environment(self) -> None:
        with mock.patch.object(cm.sys, "platform", "linux"), mock.patch.dict(os.environ, {"CM_API_TOKEN": " abc \n"}):
            self.assertEqual(cm.read_token(), "abc")
        with mock.patch.object(cm.sys, "platform", "linux"), mock.patch.dict(os.environ, {"CM_API_TOKEN": ""}):
            with self.assertRaises(cm.CodemagicError):
                cm.read_token()

    def test_token_control_characters_removed_without_revealing_token(self) -> None:
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(cm.clean_token("\x16abc-DEF123\r\n"), "abc-DEF123")
        self.assertIn("1 znak(i) sterujące", err.getvalue())
        self.assertNotIn("abc", err.getvalue())
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(cm.clean_token("abc"), "abc")
        self.assertEqual(err.getvalue(), "")


class FormattingTests(unittest.TestCase):
    def test_repo_url_matching(self) -> None:
        for url in (
            "https://github.com/Syntezatorpl/programista-ios",
            "https://github.com/Syntezatorpl/programista-ios.git",
            "git@github.com:Syntezatorpl/programista-ios.git",
        ):
            self.assertTrue(cm.is_this_repo(url), url)
        self.assertFalse(cm.is_this_repo("https://github.com/michaldziwisz/programista"))
        self.assertFalse(cm.is_this_repo("https://github.com/inny/programista-ios-kopia"))

    def test_durations_and_minutes(self) -> None:
        self.assertEqual(cm.format_duration(1240), "20 min 40 s")
        self.assertEqual(cm.format_duration(120), "2 min")
        self.assertEqual(cm.format_duration(9), "9 s")
        self.assertEqual(cm.billed_minutes(1240), 21)
        self.assertEqual(cm.billed_minutes(None), 0)

    def test_describe_build(self) -> None:
        text = "\n".join(cm.describe_build(sample_build()))
        self.assertIn("Przebieg b-1: zakończony powodzeniem.", text)
        self.assertIn("Workflow ios-build (numer 3), gałąź ios/krok-15-codemagic.", text)
        self.assertIn("Commit 0123456: Krok 15: Codemagic.", text)
        self.assertIn("transkrypty=porownaj, tylko_testy=(puste)", text)
        self.assertIn("Czas: 20 min 40 s; rozliczone około 21 min.", text)
        self.assertIn("- podsumowanie.txt, 2 KiB", text)

    def test_describe_running_build(self) -> None:
        now = datetime(2026, 12, 8, 20, 5, 30, tzinfo=timezone.utc)
        text = "\n".join(cm.describe_build(sample_build("building", finished_at=None, artifacts=[]), now))
        self.assertIn("Czas (trwa): 5 min", text)

    def test_describe_action(self) -> None:
        action = {"name": "Testy", "status": "failed", "started_at": "2026-12-08T20:00:00Z", "finished_at": "2026-12-08T20:10:05Z"}
        self.assertEqual(cm.describe_action(4, action), "4. Testy: błąd, 10 min 5 s")
        self.assertEqual(cm.describe_action(5, {"name": "IPA"}), "5. IPA: w toku")


class ChangesSetTests(unittest.TestCase):
    """`--zestaw zmiany` (krok 11): klasy testów zmienionych ekranów zamiast pełnego zestawu."""

    def test_screen_files_map_to_their_classes(self) -> None:
        self.assertEqual(
            cm.tests_for_changes([
                "ios/Programista/Features/Search/SearchScreen.swift",
                "ios/Programista/Features/Help/AboutScreen.swift",
                "ios/ProgramistaUITests/Transkrypty/szukaj-wyniki.txt",
                "ios/ProgramistaUITests/Transkrypty/o-programie.txt",
                "ios/ProgramistaUITests/RadioScreensTests.swift",
                "ios/ProgramistaTests/FavoritesNowTvIntegrationTests.swift",
            ]),
            [
                "ProgramistaUITests/SearchScreensTests",
                "ProgramistaTests/AccessibilitySearchIntegrationTests",
                "ProgramistaUITests/DataHelpScreensTests",
                "ProgramistaUITests/RadioScreensTests",
                "ProgramistaTests/TvFavoritesScreensIntegrationTests",
            ],
        )

    def test_shared_files_need_full_set(self) -> None:
        for path in (
            "ios/Programista/Shared/SectionHeader.swift",
            "ios/Programista/Navigation/RootTabView.swift",
            "ios/ProgramistaKit/Sources/ProgramistaKit/ViewModels/ScheduleBrowserModel.swift",
            "ios/ProgramistaUITests/Support/AccessibilityAudit.swift",
            "ios/ProgramistaUITests/Transkrypty/nowy-ekran.txt",
            "src/programista_bridge/methods.py",
            "ios/project.yml",
            "codemagic.yaml",
            "ios/ci/macos-ci.sh",
        ):
            self.assertIsNone(cm.tests_for_changes(["docs/ios/interfejs.md", path]), path)

    def test_linux_only_changes_need_no_macos(self) -> None:
        self.assertEqual(
            cm.tests_for_changes(["docs/ios/PLAN.md", "tests_ios/test_app_assets.py", "ios/ci/codemagic.py", ".github/workflows/ios-kit-tests.yml", ""]),
            [],
        )


class CommandTests(StateDirMixin):
    def run_command(self, argv: list[str], transport: FakeTransport) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(cm, "read_token", return_value=TOKEN), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = cm.main(argv, transport)
        return code, out.getvalue(), err.getvalue()

    def test_start_sends_inputs_and_remembers_build(self) -> None:
        routes = app_routes()
        routes[("POST", f"/apps/{APP_ID}/builds")] = cm.Response(202, json.dumps({"data": {"id": "b-9"}}).encode())
        transport = FakeTransport(routes)
        with mock.patch.object(cm, "check_branch_pushed"):
            code, out, err = self.run_command(
                ["start", "--galaz", "ios/krok-15-codemagic", "--transkrypty", "nagraj", "--tylko-testy", " A/B  C/D "], transport
            )
        self.assertEqual(code, 0, err)
        post = [r for r in transport.requests if r.get_method() == "POST"][0]
        self.assertEqual(
            json.loads(post.data),
            {
                "workflow_id": "ios-build",
                "branch": "ios/krok-15-codemagic",
                "inputs": {"transkrypty": "nagraj", "tylko_testy": "A/B C/D"},
            },
        )
        self.assertEqual((self.state / "ostatni-przebieg.txt").read_text().strip(), "b-9")
        self.assertIn("Przyjęto przebieg b-9", out)
        self.assertNotIn(TOKEN, out + err)

    def test_diagnostics_workflow_without_inputs(self) -> None:
        routes = app_routes()
        routes[("POST", f"/apps/{APP_ID}/builds")] = cm.Response(202, json.dumps({"data": {"id": "b-1"}}).encode())
        transport = FakeTransport(routes)
        with mock.patch.object(cm, "check_branch_pushed"):
            code, _, _ = self.run_command(["start", "--galaz", "x", "--workflow", "ios-diagnostyka"], transport)
        self.assertEqual(code, 0)
        post = [r for r in transport.requests if r.get_method() == "POST"][0]
        self.assertEqual(json.loads(post.data), {"workflow_id": "ios-diagnostyka", "branch": "x"})

    def test_start_refuses_team_app(self) -> None:
        transport = FakeTransport(app_routes(team_id="zespol"))
        with mock.patch.object(cm, "check_branch_pushed"):
            code, out, err = self.run_command(["start", "--galaz", "x"], transport)
        self.assertEqual(code, 2)
        self.assertIn("należy do zespołu", err)
        self.assertFalse([r for r in transport.requests if r.get_method() == "POST"])

    def test_start_with_changes_set_selects_screen_classes(self) -> None:
        routes = app_routes()
        routes[("POST", f"/apps/{APP_ID}/builds")] = cm.Response(202, json.dumps({"data": {"id": "b-7"}}).encode())
        transport = FakeTransport(routes)
        changed = "ios/Programista/Features/Favorites/FavoritesScreen.swift\ndocs/ios/interfejs.md\n"
        with mock.patch.object(cm, "check_branch_pushed"), mock.patch.object(cm, "git", return_value=changed) as git:
            code, out, err = self.run_command(["start", "--galaz", "x", "--zestaw", "zmiany"], transport)
        self.assertEqual(code, 0, err)
        git.assert_called_once_with("diff", "--name-only", "origin/main...HEAD")
        post = [r for r in transport.requests if r.get_method() == "POST"][0]
        self.assertEqual(
            json.loads(post.data)["inputs"]["tylko_testy"],
            "ProgramistaUITests/FavoritesScreensTests ProgramistaTests/TvFavoritesScreensIntegrationTests",
        )
        self.assertIn("Zestaw „zmiany”", out)

    def test_changes_set_refuses_docs_only_and_mixing(self) -> None:
        with mock.patch.object(cm, "check_branch_pushed"), mock.patch.object(cm, "git", return_value="docs/ios/PLAN.md"):
            code, _, err = self.run_command(["start", "--galaz", "x", "--zestaw", "zmiany"], FakeTransport({}))
        self.assertEqual(code, 2)
        self.assertIn("nie trafiają do przebiegu macOS", err)
        code, _, err = self.run_command(["start", "--galaz", "x", "--zestaw", "zmiany", "--tylko-testy", "A/B"], FakeTransport({}))
        self.assertEqual(code, 2)
        self.assertIn("wykluczają się", err)

    def test_start_without_tests_sends_skip_input(self) -> None:
        """Krok 21: `--bez-testow` — sama kompilacja i IPA, wejście `testy=pomin`."""
        routes = app_routes()
        routes[("POST", f"/apps/{APP_ID}/builds")] = cm.Response(202, json.dumps({"data": {"id": "b-21"}}).encode())
        transport = FakeTransport(routes)
        with mock.patch.object(cm, "check_branch_pushed"):
            code, out, err = self.run_command(["start", "--galaz", "x", "--bez-testow"], transport)
        self.assertEqual(code, 0, err)
        post = [r for r in transport.requests if r.get_method() == "POST"][0]
        self.assertEqual(
            json.loads(post.data),
            {
                "workflow_id": "ios-build",
                "branch": "x",
                "inputs": {"transkrypty": "porownaj", "tylko_testy": "", "testy": "pomin"},
            },
        )
        self.assertIn("sama kompilacja i IPA — bez testów", out)

    def test_start_with_tests_omits_skip_input(self) -> None:
        # Bez --bez-testow wejście `testy` nie jest wysyłane (Codemagic bierze domyślne „uruchom”).
        routes = app_routes()
        routes[("POST", f"/apps/{APP_ID}/builds")] = cm.Response(202, json.dumps({"data": {"id": "b-22"}}).encode())
        transport = FakeTransport(routes)
        with mock.patch.object(cm, "check_branch_pushed"):
            code, _, err = self.run_command(["start", "--galaz", "x"], transport)
        self.assertEqual(code, 0, err)
        post = [r for r in transport.requests if r.get_method() == "POST"][0]
        self.assertNotIn("testy", json.loads(post.data)["inputs"])

    def test_without_tests_refuses_test_options(self) -> None:
        cases = [
            (["--tylko-testy", "A/B"], "wyklucza --tylko-testy"),
            (["--zestaw", "zmiany"], "wyklucza --tylko-testy i --zestaw"),
            (["--transkrypty", "nagraj"], "wyklucza --transkrypty nagraj"),
            (["--workflow", "ios-diagnostyka"], "tylko workflow ios-build"),
        ]
        for extra, message in cases:
            with self.subTest(extra=extra), mock.patch.object(cm, "check_branch_pushed"):
                code, _, err = self.run_command(["start", "--galaz", "x", "--bez-testow", *extra], FakeTransport({}))
                self.assertEqual(code, 2)
                self.assertIn(message, err)

    def test_start_rejects_bad_test_names(self) -> None:
        code, _, err = self.run_command(["start", "--galaz", "x", "--tylko-testy", "A;rm -rf"], FakeTransport({}))
        self.assertEqual(code, 2)
        self.assertIn("--tylko-testy", err)

    def test_wait_reports_steps_and_fails_on_failed_build(self) -> None:
        states = iter(["queued", "building", "failed"])
        current = {"status": "queued"}

        def build(_: urllib.request.Request) -> dict[str, object]:
            current["status"] = next(states)
            started = None if current["status"] == "queued" else "2026-12-08T20:00:00Z"
            finished = "2026-12-08T20:12:00Z" if current["status"] == "failed" else None
            return {"data": sample_build(current["status"], started_at=started, finished_at=finished)}

        actions = {
            "data": [
                {"id": "a1", "name": "Budowanie na symulator", "status": "success", "started_at": "2026-12-08T20:01:00Z", "finished_at": "2026-12-08T20:05:00Z"},
                {"id": "a2", "name": "Wynik", "status": None},
            ],
            "total_pages": 1,
        }
        transport = FakeTransport({("GET", "/builds/b-1"): build, ("GET", "/builds/b-1/actions"): actions})
        out = io.StringIO()
        client = cm.Client(TOKEN, transport)
        args = argparse.Namespace(id="b-1", co=1, limit=5)
        with contextlib.redirect_stdout(out):
            code = cm.cmd_czekaj(client, args, sleep=lambda _: None)
        text = out.getvalue()
        self.assertEqual(code, 1)
        self.assertIn("Stan: w kolejce.", text)
        self.assertIn("Stan: nieudany.", text)
        self.assertEqual(text.count("Krok 1. Budowanie na symulator: sukces, 4 min"), 1)

    def test_status_uses_last_build(self) -> None:
        (self.state / "ostatni-przebieg.txt").write_text("b-1\n")
        transport = FakeTransport({("GET", "/builds/b-1"): {"data": sample_build("failed")}})
        code, out, _ = self.run_command(["stan"], transport)
        self.assertEqual(code, 1)
        self.assertIn("Przebieg b-1: nieudany.", out)

    def test_download_extracts_logs(self) -> None:
        archive = io.BytesIO()
        with zipfile.ZipFile(archive, "w") as zf:
            zf.writestr("logs/summary.txt", "podsumowanie")
            zf.writestr("ci-stan/testy", "success")
        # Codemagic pakuje pliki .txt do zbiorczego archiwum z pełnymi ścieżkami.
        bundle = io.BytesIO()
        with zipfile.ZipFile(bundle, "w") as zf:
            zf.writestr("ios/build/artefakty/", "")
            zf.writestr("ios/build/artefakty/wynik.txt", "Wynik przebiegu: sukces\n")
            zf.writestr("ios/build/artefakty/podsumowanie.txt", "=== Przebieg ===\n")
        url_zip = "https://api.codemagic.io/artifacts/a/b/logi.zip"
        url_bundle = "https://api.codemagic.io/artifacts/a/b/programista-ios_3_artifacts.zip"
        build = sample_build(
            artifacts=[
                {"name": "logi.zip", "size_in_bytes": 10, "short_lived_download_url": url_zip},
                {"name": "programista-ios_3_artifacts.zip", "size_in_bytes": 10, "short_lived_download_url": url_bundle},
            ]
        )
        transport = FakeTransport(
            {
                ("GET", "/builds/b-1"): {"data": build},
                ("GET", url_zip): cm.Response(200, archive.getvalue()),
                ("GET", url_bundle): cm.Response(200, bundle.getvalue()),
            }
        )
        target = self.state / "pobrane"
        code, out, err = self.run_command(["pobierz", "b-1", "--do", str(target)], transport)
        self.assertEqual(code, 0, err)
        self.assertEqual((target / "logi" / "logs" / "summary.txt").read_text(), "podsumowanie")
        self.assertEqual((target / "podsumowanie.txt").read_text(), "=== Przebieg ===\n")
        self.assertIn("Wynik przebiegu: sukces", out)
        self.assertIn(f"Podsumowanie: {target / 'podsumowanie.txt'}", out)

    def test_safe_extract_rejects_traversal(self) -> None:
        archive = self.state / "zly.zip"
        with zipfile.ZipFile(archive, "w") as zf:
            zf.writestr("../poza.txt", "x")
        with self.assertRaises(cm.CodemagicError):
            cm.safe_extract(archive, self.state / "cel")
        self.assertFalse((self.state / "poza.txt").exists())

    def test_usage_counts_this_month(self) -> None:
        now = datetime.now(timezone.utc)
        this_month = now.replace(day=1, hour=1).strftime("%Y-%m-%dT%H:%M:%SZ")
        old = "2020-01-01T00:00:00Z"
        builds = [
            sample_build(created_at=this_month, started_at=this_month, finished_at=this_month),
            sample_build(created_at=old, started_at=old, finished_at="2020-01-01T00:30:00Z"),
        ]
        routes = app_routes()
        routes[("GET", f"/teams/{TEAM_ID}/builds")] = {"data": builds, "cursor": None, "page_size": 100}
        code, out, _ = self.run_command(["zuzycie"], FakeTransport(routes))
        self.assertEqual(code, 0)
        self.assertIn("1 przebiegów tej aplikacji, około 0 min", out)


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


def valid_config() -> dict[str, object]:
    def scripts(*steps: str) -> list[dict[str, object]]:
        items: list[dict[str, object]] = [
            {"name": step, "script": f"bash ios/ci/macos-ci.sh {step}", "ignore_failure": True} for step in steps
        ]
        items.append({"name": "Wynik", "script": "bash ios/ci/macos-ci.sh wynik"})
        return items

    return {
        "workflows": {
            "ios-diagnostyka": {
                "instance_type": "mac_mini_m2",
                "max_build_duration": 10,
                "environment": {"xcode": "26.6"},
                "scripts": scripts("diagnostyka", "podsumowanie"),
                "artifacts": ["ios/build/artefakty/*"],
            },
            "ios-build": {
                "instance_type": "mac_mini_m2",
                "max_build_duration": 50,
                "inputs": {
                    "transkrypty": {"description": "x", "type": "choice", "options": ["porownaj", "nagraj"], "default": "porownaj"},
                    "tylko_testy": {"description": "x", "default": ""},
                    "testy": {"description": "x", "type": "choice", "options": ["uruchom", "pomin"], "default": "uruchom"},
                },
                "environment": {"xcode": "26.6"},
                "cache": {"cache_paths": ["~/.cache/programista-ios"]},
                "scripts": [
                    {
                        "name": "Ustawienia przebiegu",
                        "script": "cat > ios/build/ci-stan/wejscia.txt <<'K'\n"
                        "transkrypty=${{ inputs.transkrypty }}\n"
                        "tylko_testy=${{ inputs.tylko_testy }}\n"
                        "testy=${{ inputs.testy }}\n"
                        "K\nbash ios/ci/macos-ci.sh wejscia",
                        "ignore_failure": True,
                    },
                    *scripts("testy", "ipa", "podsumowanie"),
                ],
                "artifacts": ["ios/build/artefakty/*", "ios/build/*.ipa"],
            },
        }
    }


class CodemagicYamlRulesTests(unittest.TestCase):
    def test_known_steps_from_script(self) -> None:
        steps = cy.known_steps()
        self.assertTrue({"wejscia", "budowanie-symulator", "testy", "ipa", "podsumowanie", "wynik"} <= steps)

    def test_valid_config_passes(self) -> None:
        self.assertEqual(cy.check(valid_config(), cy.known_steps()), [])

    def test_rules(self) -> None:
        cases = {
            "triggering": lambda c: c["workflows"]["ios-build"].update(triggering={"events": ["push"]}),
            "publishing": lambda c: c["workflows"]["ios-build"].update(publishing={"email": {}}),
            "zamiast \"26.6\"": lambda c: c["workflows"]["ios-build"]["environment"].update(xcode=26.6),
            "zamiast mac_mini_m2": lambda c: c["workflows"]["ios-build"].update(instance_type="mac_mini_m4"),
            "poza zakresem": lambda c: c["workflows"]["ios-build"].update(max_build_duration=180),
            "environment.groups": lambda c: c["workflows"]["ios-build"]["environment"].update(groups=["sekrety"]),
            "nieznany krok": lambda c: c["workflows"]["ios-build"]["scripts"][0].update(script="bash ios/ci/macos-ci.sh budowanie"),
            "bez ignore_failure": lambda c: c["workflows"]["ios-build"]["scripts"][1].pop("ignore_failure"),
            "ostatni krok": lambda c: c["workflows"]["ios-build"]["scripts"].pop(),
            "ios/build/*.ipa": lambda c: c["workflows"]["ios-build"]["artifacts"].pop(),
            "wejście transkrypty": lambda c: c["workflows"]["ios-build"]["inputs"]["transkrypty"].update(default="nagraj"),
            # Krok 21: tryb „sama kompilacja” — domyślnie testy się uruchamiają.
            "wejście testy": lambda c: c["workflows"]["ios-build"]["inputs"]["testy"].update(default="pomin"),
            "nie przekazuje wejścia testy": lambda c: c["workflows"]["ios-build"]["scripts"][0].update(
                script="bash ios/ci/macos-ci.sh wejscia"
            ),
        }
        for expected, change in cases.items():
            with self.subTest(expected):
                config = valid_config()
                change(config)
                problems = cy.check(config, cy.known_steps())
                self.assertTrue(any(expected in problem for problem in problems), problems)



class ToolsStepTests(unittest.TestCase):
    """Krok 30: krok `narzedzia` pobiera uv dla Maca z procesorem Apple (arm64) i Intel (x86_64)."""

    REPO = Path(__file__).resolve().parents[2]

    def setUp(self) -> None:
        self.script = (self.REPO / "ios/ci/macos-ci.sh").read_text(encoding="utf-8")

    def test_uv_pinned_for_both_architectures(self) -> None:
        import re  # noqa: PLC0415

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
        # Na Intelu krok już się nie przerywa.
        self.assertNotIn('if [ "$arch" != "arm64" ]', self.script)


class TimeLimitsTests(unittest.TestCase):
    """Krok 20: pełny zestaw testów po przypomnieniach (krok 16b) trwa około 71 minut — limit
    kroku testów 100 minut, limit przebiegu 120 (najwięcej, ile pozwala Codemagic)."""

    REPO = Path(__file__).resolve().parents[2]

    def test_test_step_limit_is_100_minutes(self) -> None:
        script = (self.REPO / "ios/ci/macos-ci.sh").read_text(encoding="utf-8")
        # Krok 29: limit ze zmiennej (lokalny Mac ustawia więcej), domyślnie nadal 100 minut.
        self.assertIn('LIMIT_TESTOW="${PROGRAMISTA_LIMIT_TESTOW_SEKUNDY:-6000}"', script)
        self.assertIn('limit "$LIMIT_TESTOW" xcodebuild test-without-building', script)
        self.assertIn('koniec_limitu "$rc" "$LIMIT_TESTOW"', script)
        self.assertNotIn("limit 4200", script)

    def test_single_test_limit_is_10_minutes_by_default(self) -> None:
        script = (self.REPO / "ios/ci/macos-ci.sh").read_text(encoding="utf-8")
        # Krok 30: limit pojedynczego testu ze zmiennej (lokalny Mac ustawia 30 minut).
        self.assertIn('LIMIT_TESTU="${PROGRAMISTA_LIMIT_TESTU_SEKUNDY:-600}"', script)
        self.assertIn('-maximum-test-execution-time-allowance "$LIMIT_TESTU"', script)
        self.assertNotIn("-maximum-test-execution-time-allowance 600", script)

    def test_local_script_runs_all_steps_with_longer_limit(self) -> None:
        script = (self.REPO / "ios/ci/lokalnie.sh").read_text(encoding="utf-8")
        # Krok 30: 300 minut na krok testów i 30 minut na pojedynczy test (docs/ios/mac-lokalnie.md).
        self.assertIn("limit_min=300", script)
        self.assertIn("PROGRAMISTA_LIMIT_TESTOW_SEKUNDY=$((limit_min * 60))", script)
        self.assertIn("PROGRAMISTA_LIMIT_TESTU_SEKUNDY=1800", script)
        for step in ("wejscia", "symulator", "budowanie-symulator", "testy", "budowanie-urzadzenie", "ipa", "podsumowanie"):
            self.assertIn(f" {step}", script)
        self.assertIn("bash ios/ci/macos-ci.sh wynik", script)
        # Stary plik wejść Codemagic nie może nadpisać opcji lokalnego przebiegu.
        self.assertIn("rm -rf ios/build/ci-stan", script)

    def test_build_duration_leaves_room_after_tests(self) -> None:
        # Bez pyyaml (workflow uruchamia te testy bez zależności): limit z tekstu pliku —
        # `ios-build` jest drugim workflow, więc druga wartość.
        import re  # noqa: PLC0415

        text = (self.REPO / "codemagic.yaml").read_text(encoding="utf-8")
        durations = [int(v) for v in re.findall(r"^    max_build_duration: (\d+)", text, flags=re.MULTILINE)]
        self.assertEqual(len(durations), 2, durations)
        duration = durations[1]
        self.assertEqual(duration, 120)
        # Testy (100) + przygotowanie i budowanie (około 8) + urządzenie i IPA (do 12) mieszczą
        # się tylko przy zwykłej szybkości — progi anulowania: docs/ios/codemagic.md.
        self.assertGreater(duration, 100)


if __name__ == "__main__":
    unittest.main()
