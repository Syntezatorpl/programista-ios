"""Testy narzędzia synchronizacji z repozytorium autora (`ios/python/upstream_sync.py`).

Większość testów buduje w katalogu tymczasowym małe repozytorium git: historię „autora”
i gałąź portu z mostem. Testy na prawdziwej historii tego repozytorium są pomijane,
gdy jej nie ma (płytki klon w CI); w pełnej historii wykonuje je workflow
`ios-upstream-guard`.
"""

from __future__ import annotations

import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
from datetime import date
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[1]


def _load_module():
    path = REPO_ROOT / "ios" / "python" / "upstream_sync.py"
    spec = importlib.util.spec_from_file_location("upstream_sync", path)
    module = importlib.util.module_from_spec(spec)
    # @dataclass szuka modułu w sys.modules, więc wpis musi istnieć przed wykonaniem.
    sys.modules.setdefault(spec.name, module)
    spec.loader.exec_module(module)
    return sys.modules[spec.name]


us = _load_module()

PORT_PATHS = [
    "CLAUDE.md",
    "codemagic.yaml",  # krok 15: Codemagic czyta konfigurację wyłącznie z katalogu głównego
    "docs/ios/",
    "ios/",
    "src/programista_bridge/",
    "tests_ios/",
    ".github/workflows/ios-*.yml",
    ".github/README.md",  # krok 23: strona główna repozytorium (GitHub pokazuje ją przed README.md autora)
]

# Krok 23: pliki autora, do których port tylko dopisuje linie (LICENSE — prawa autorskie portu).
PORT_ADDITIONS = ["LICENSE"]

MODELS_V1 = '''\
from dataclasses import dataclass


@dataclass(frozen=True)
class Source:
    provider_id: str
    id: str
    name: str


@dataclass(frozen=True)
class Other:
    value: int
'''

MODELS_V2 = '''\
from dataclasses import dataclass


@dataclass(frozen=True)
class Source:
    provider_id: str
    id: str
    name: str
    kind: str = "tv"


@dataclass(frozen=True)
class Other:
    value: int


@dataclass(frozen=True)
class Category:
    id: str
'''

TELEMAN_V1 = '''\
class TelemanProvider:
    def __init__(self, http):
        self._http = http

    def get_schedule(self, source, day):
        return []

    def _helper(self):
        return 1
'''

TELEMAN_V2 = '''\
class TelemanProvider:
    def __init__(self, http):
        # Komentarz nie jest zmianą definicji.
        self._http = http

    def get_schedule(self, source, day):
        return [day]

    def list_tv_categories(self):
        return []

    def _helper(self):
        return 1
'''

BRIDGE = '''\
from tvguide_app import __version__
from tvguide_app.core.models import Source
from tvguide_app.core.providers.teleman import TelemanProvider


def run(http):
    provider = TelemanProvider(http)
    source = Source("tv", "1", "TVP 1")
    return provider.get_schedule(source, None), source.name, provider.list_tv_categories(), __version__
'''


class Repo:
    def __init__(self, path: Path) -> None:
        self.path = path

    def git(self, *args: str) -> str:
        proc = subprocess.run(
            [
                "git",
                "-c", "user.name=Test",
                "-c", "user.email=test@example.invalid",
                "-c", "commit.gpgsign=false",
                "-c", "tag.gpgsign=false",
                *args,
            ],
            cwd=self.path,
            capture_output=True,
            text=True,
            encoding="utf-8",
        )
        assert proc.returncode == 0, proc.stderr
        return proc.stdout

    def write(self, rel: str, text: str) -> None:
        target = self.path / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8", newline="\n")

    def commit(self, message: str) -> str:
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)
        return self.git("rev-parse", "HEAD").strip()


@pytest.fixture(scope="module")
def repo_template(tmp_path_factory: pytest.TempPathFactory) -> Path:
    """Autor: wersja 1.0 (`base`). Port na `main`: most i plik punktu synchronizacji.

    Gałąź `upstream`: dwa nowe commity autora (rdzeń, interfejs, testy, workflow, zależności).
    Budowane raz na moduł (wywołania git są na Windows wolne); każdy test dostaje kopię.
    """
    r = Repo(tmp_path_factory.mktemp("szablon") / "repo")
    r.path.mkdir()
    r.git("init", "-q", "-b", "main")
    r.git("config", "core.autocrlf", "false")
    r.write("src/tvguide_app/__init__.py", '__version__ = "1.0"\n')
    r.write("src/tvguide_app/core/models.py", MODELS_V1)
    r.write("src/tvguide_app/core/providers/teleman.py", TELEMAN_V1)
    r.write("src/tvguide_app/core/util.py", "def helper():\n    return 1\n")
    r.write("src/tvguide_app/gui/main_frame.py", "class MainFrame:\n    def build(self):\n        pass\n")
    r.write("tests/test_models.py", "def test_x():\n    assert True\n")
    r.write("README.md", "# Programista\n")
    r.write("pyproject.toml", '[project]\nname = "x"\nversion = "1.0"\n')
    r.write(".github/workflows/ci.yml", "name: CI\n")
    r.write("scripts/build.sh", "echo build\n")
    base = r.commit("autor: wersja 1.0")
    r.git("tag", "base")

    r.write("src/programista_bridge/__init__.py", "")
    r.write("src/programista_bridge/bridge.py", BRIDGE)
    r.write("CLAUDE.md", "# zasady\n")
    r.write("docs/ios/PLAN.md", "# plan\n")
    r.write(".github/workflows/ios-core-tests.yml", "name: ios\n")
    r.write(
        us.SYNC_FILE,
        json.dumps(
            {
                "upstream_commit": base,
                "upstream_commit_subject": "autor: wersja 1.0",
                "desktop_version": "1.0",
                "synced_at": "2026-12-07",
                "providers_release": "v0.1.46",
                "providers_checked_at": "2026-12-08",
                "port_paths": PORT_PATHS,
            },
            indent=2,
        )
        + "\n",
    )
    r.commit("port: most")

    r.git("checkout", "-q", "-b", "upstream", "base")
    r.write("src/tvguide_app/core/models.py", MODELS_V2)
    r.write("src/tvguide_app/gui/main_frame.py", "class MainFrame:\n    def build(self):\n        self.categories()\n\n    def categories(self):\n        pass\n")
    r.write("tests/test_categories.py", "def test_y():\n    assert True\n")
    r.commit("feat: kategorie")
    r.write("src/tvguide_app/core/providers/teleman.py", TELEMAN_V2)
    r.write("src/tvguide_app/__init__.py", '__version__ = "1.1"\n')
    r.write("pyproject.toml", '[project]\nname = "x"\nversion = "1.1"\n')
    r.write(".github/workflows/release-mac.yml", "name: mac\n")
    r.commit("chore: wydanie 1.1")
    r.git("checkout", "-q", "main")
    return r.path


@pytest.fixture()
def repo(repo_template: Path, tmp_path: Path) -> Repo:
    target = tmp_path / "repo"
    shutil.copytree(repo_template, target)
    return Repo(target)


# --- raport -------------------------------------------------------------------------


def test_report_without_changes_says_so(repo: Repo):
    report = us.build_report(repo.path, "base", "base", port_paths=PORT_PATHS)
    assert not report.has_changes
    text = us.render_report(report)
    assert "Wynik: brak zmian od ostatniej synchronizacji." in text
    assert report.to_json()["zmiany"] is False


def test_report_groups_files_and_lists_commits_oldest_first(repo: Repo):
    report = us.build_report(repo.path, "base", "upstream", port_paths=PORT_PATHS)
    groups = {g: [f.path for f in report.group_files(g)] for g in us.GROUP_ORDER}
    assert groups == {
        "interfejs": ["src/tvguide_app/gui/main_frame.py"],
        "rdzen": [
            "src/tvguide_app/__init__.py",
            "src/tvguide_app/core/models.py",
            "src/tvguide_app/core/providers/teleman.py",
        ],
        "testy": ["tests/test_categories.py"],
        "reszta": [".github/workflows/release-mac.yml", "pyproject.toml"],
    }
    assert [c.subject for c in report.commits] == ["feat: kategorie", "chore: wydanie 1.1"]
    assert report.since_version == "1.0" and report.until_version == "1.1"
    text = us.render_report(report)
    assert "Wynik: 2 commity, 7 plików (interfejs 1, rdzeń 3, testy 1, reszta 2)." in text
    assert "- nowy tests/test_categories.py: dodane linie 2, usunięte 0; commity: " in text
    assert "zmieniona klasa MainFrame — nowe: categories; zmienione: build" in text


def test_report_warns_about_definitions_used_by_bridge(repo: Repo):
    report = us.build_report(repo.path, "base", "upstream", port_paths=PORT_PATHS)
    by_category: dict[str, list[str]] = {}
    for warning in report.warnings:
        by_category.setdefault(warning.category, []).append(warning.text)
    most = "\n".join(by_category["MOST"])
    # Klasa importowana przez most: nowe pole i nowa metoda wołana przez most, zmieniona metoda.
    assert "zmieniona klasa Source — nowe: kind" in most
    assert "zmieniona klasa TelemanProvider — nowe: list_tv_categories (używa most); zmienione: get_schedule (używa most)" in most
    # Komentarz w __init__ nie jest zmianą; prywatna metoda się nie zmieniła.
    assert "__init__" not in most.split("TelemanProvider", 1)[1].split("\n")[0]
    assert "stała __version__" in most
    # Nowa klasa w module, z którego most importuje inne nazwy — łagodniejsze ostrzeżenie.
    assert any("nowe: Category" in t and "Most importuje z tego modułu: Source" in t for t in by_category["MODUŁ MOSTU"])
    assert "nowy workflow autora" in by_category["WORKFLOW AUTORA"][0]
    assert "release-mac.yml" in by_category["WORKFLOW AUTORA"][0]
    assert by_category["ZALEŻNOŚCI"]
    # Kolejność: najpierw most, na końcu zależności.
    categories = [w.category for w in report.warnings]
    assert categories.index("MOST") < categories.index("WORKFLOW AUTORA") < categories.index("ZALEŻNOŚCI")


def test_report_warns_when_bridge_module_is_deleted(repo: Repo):
    repo.git("checkout", "-q", "upstream")
    repo.git("rm", "-q", "src/tvguide_app/core/providers/teleman.py")
    repo.commit("refactor: usunięcie teleman")
    repo.git("checkout", "-q", "main")
    report = us.build_report(repo.path, "base", "upstream", port_paths=PORT_PATHS)
    texts = [w.text for w in report.warnings if w.category == "MOST"]
    assert any("usunięta klasa TelemanProvider" in t for t in texts)
    assert any("usunięty moduł tvguide_app.core.providers.teleman" in t for t in texts)


def test_report_warns_about_author_file_in_port_directory(repo: Repo):
    repo.git("checkout", "-q", "upstream")
    repo.write("docs/ios/autor.md", "autor\n")
    repo.commit("docs: plik autora w docs/ios")
    repo.git("checkout", "-q", "main")
    report = us.build_report(repo.path, "base", "upstream", port_paths=PORT_PATHS)
    assert any(w.category == "KATALOG PORTU" and "docs/ios/autor.md" in w.text for w in report.warnings)


def test_report_warns_when_history_was_rewritten(repo: Repo):
    repo.git("checkout", "-q", "-b", "rewritten", "base~0")
    repo.write("README.md", "# Inna historia\n")
    repo.commit("autor: przepisana historia")
    repo.git("checkout", "-q", "main")
    report = us.build_report(repo.path, "upstream", "rewritten", port_paths=PORT_PATHS)
    assert report.ancestor is False
    assert report.warnings[0].category == "HISTORIA"


def test_report_cli_writes_text_and_json(repo: Repo, tmp_path: Path, capsys):
    out, js = tmp_path / "raport.txt", tmp_path / "raport.json"
    code = us.main(["--repo", str(repo.path), "report", "--until", "upstream", "--output", str(out), "--json", str(js)])
    assert code == 0
    text = out.read_text(encoding="utf-8")
    assert text == capsys.readouterr().out
    assert "punkt ostatniej synchronizacji z docs/ios/upstream-sync.json, 2026-12-07" in text
    data = json.loads(js.read_text(encoding="utf-8"))
    assert data["zmiany"] is True and len(data["commity"]) == 2
    assert data["pliki"]["rdzen"][0] == "src/tvguide_app/__init__.py"
    assert {w["rodzaj"] for w in data["ostrzeżenia"]} >= {"MOST", "MODUŁ MOSTU", "WORKFLOW AUTORA", "ZALEŻNOŚCI"}


def test_report_cli_explains_missing_commit(repo: Repo, capsys):
    assert us.main(["--repo", str(repo.path), "report", "--until", "upstream/main"]) == 2
    assert "fetch-depth: 0" in capsys.readouterr().err


# --- definicje i użycie przez most ---------------------------------------------------------


def test_definitions_ignore_comments_and_formatting():
    old = "class A:\n    def f(self):\n        return 1\n"
    new = "class A:\n    # komentarz\n    def f(self):\n\n        return (1)\n"
    assert us.diff_definitions(old, new) == []


def test_definitions_report_unparsable_source():
    assert us.diff_definitions("x = 1\n", "def (:\n") is None


def test_bridge_usage_lists_imported_names_and_used_members(repo: Repo):
    lines = us.bridge_usage_lines(repo.path)
    assert lines == [
        "- `tvguide_app` (`src/tvguide_app/__init__.py`):",
        "  - stała `__version__`",
        "- `tvguide_app.core.models` (`src/tvguide_app/core/models.py`):",
        "  - klasa `Source`: `name`",
        "- `tvguide_app.core.providers.teleman` (`src/tvguide_app/core/providers/teleman.py`):",
        # list_tv_categories istnieje dopiero u autora na gałęzi upstream, nie na main.
        "  - klasa `TelemanProvider`: `__init__`, `get_schedule`",
    ]


def test_doc_marker_replacement_keeps_surrounding_text():
    doc = f"przed\n{us.DOC_BEGIN}\n\nstare\n{us.DOC_END}\npo\n"
    assert us.doc_with_bridge_usage(doc, "- nowe\n") == f"przed\n{us.DOC_BEGIN}\n\n- nowe\n\n{us.DOC_END}\npo\n"
    with pytest.raises(us.SyncError):
        us.doc_with_bridge_usage("bez znaczników", "- x\n")


@pytest.mark.parametrize(
    ("n", "expected"),
    [(1, "1 plik"), (2, "2 pliki"), (4, "4 pliki"), (5, "5 plików"), (12, "12 plików"), (22, "22 pliki"), (0, "0 plików")],
)
def test_polish_plural(n: int, expected: str):
    assert us.files_word(n) == expected


# --- strażnik ----------------------------------------------------------------------------


def test_guard_accepts_port_files_only(repo: Repo):
    result = us.run_guard(repo.path, "base", "HEAD", PORT_PATHS)
    assert result.ok, result.problems
    assert result.author_files == 10
    assert result.port_files == 6
    assert "Wynik: OK" in us.render_guard(result, PORT_PATHS)


def _make_executable(r: Repo) -> None:
    # Na dysku też, bo przy core.filemode=true (Linux) `git add -A` przywróciłby tryb z dysku.
    os.chmod(r.path / "scripts" / "build.sh", 0o755)
    r.git("update-index", "--chmod=+x", "scripts/build.sh")


@pytest.mark.parametrize(
    ("change", "expected"),
    [
        (lambda r: r.write("README.md", "# Zmienione\n"), "zmieniony plik autora: README.md"),
        (lambda r: r.git("rm", "-q", "scripts/build.sh"), "usunięty plik autora: scripts/build.sh"),
        (lambda r: r.write("src/tvguide_app/core/extra.py", "x = 1\n"), "nowy plik poza katalogami portu: src/tvguide_app/core/extra.py"),
        (lambda r: r.write(".github/workflows/other.yml", "name: x\n"), "nowy plik poza katalogami portu: .github/workflows/other.yml"),
        (_make_executable, "zmieniony tryb pliku autora: scripts/build.sh"),
    ],
)
def test_guard_rejects_changes_to_author_files(repo: Repo, change, expected):
    change(repo)
    repo.commit("port: zmiana")
    result = us.run_guard(repo.path, "base", "HEAD", PORT_PATHS)
    assert not result.ok
    assert result.problems == [expected]
    assert "Wynik: BŁĄD" in us.render_guard(result, PORT_PATHS)


def test_only_lines_added():
    old = "MIT License\n\nCopyright (c) 2026 A\n\nText.\n"
    assert us.only_lines_added(old, old)
    assert us.only_lines_added(old, "MIT License\n\nCopyright (c) 2026 A\nCopyright (c) 2026 B\n\nText.\n")
    assert us.only_lines_added(old, old.replace("\n", "\r\n") + "Dopisek.\n")
    assert not us.only_lines_added(old, old.replace("Copyright (c) 2026 A", "Copyright (c) 2026 B"))
    assert not us.only_lines_added(old, old.replace("Text.\n", ""))
    assert not us.only_lines_added(old, "Copyright (c) 2026 A\nMIT License\n\n\nText.\n")


def test_guard_accepts_lines_added_to_port_additions(repo: Repo):
    repo.write("README.md", "# Programista\nPort na iOS.\n")
    repo.commit("port: dopisek")
    result = us.run_guard(repo.path, "base", "HEAD", PORT_PATHS, ["README.md"])
    assert result.ok, result.problems
    assert result.extended == ["README.md"]
    assert "z dopisanymi liniami portu (linie autora bez zmian): README.md" in us.render_guard(result, PORT_PATHS)
    # Bez wpisu w port_additions ta sama zmiana to zmieniony plik autora.
    assert us.run_guard(repo.path, "base", "HEAD", PORT_PATHS).problems == ["zmieniony plik autora: README.md"]


@pytest.mark.parametrize(
    "content",
    ["# Programista na iOS\n", "Port na iOS.\n", ""],
)
def test_guard_rejects_author_lines_changed_in_port_additions(repo: Repo, content: str):
    repo.write("README.md", content)
    repo.commit("port: zmiana linii autora")
    result = us.run_guard(repo.path, "base", "HEAD", PORT_PATHS, ["README.md"])
    assert result.problems == ["plik autora z dopiskami portu zmieniony poza dopiskami: README.md"]
    assert result.extended == []


def test_guard_rejects_mode_change_in_port_additions(repo: Repo):
    _make_executable(repo)
    repo.commit("port: tryb")
    result = us.run_guard(repo.path, "base", "HEAD", PORT_PATHS, ["scripts/build.sh"])
    assert result.problems == ["zmieniony tryb pliku autora: scripts/build.sh"]


def test_guard_rejects_port_additions_outside_author_files(repo: Repo):
    result = us.run_guard(repo.path, "base", "HEAD", PORT_PATHS, ["LICENSE"])
    assert any("„LICENSE” z port_additions nie jest plikiem autora" in p for p in result.problems)


def test_report_warns_when_author_changes_port_addition(repo: Repo):
    report = us.build_report(repo.path, "base", "upstream", port_paths=PORT_PATHS, port_additions=["pyproject.toml"])
    texts = [w.text for w in report.warnings if w.category == "DOPISKI PORTU"]
    assert len(texts) == 1 and "pyproject.toml" in texts[0]
    plain = us.build_report(repo.path, "base", "upstream", port_paths=PORT_PATHS)
    assert not [w for w in plain.warnings if w.category == "DOPISKI PORTU"]


def test_guard_rejects_unmerged_sync_point(repo: Repo):
    result = us.run_guard(repo.path, "upstream", "HEAD", PORT_PATHS)
    assert any("nie jest przodkiem" in p for p in result.problems)


def test_guard_rejects_port_pattern_covering_author_files(repo: Repo):
    result = us.run_guard(repo.path, "base", "HEAD", [*PORT_PATHS, "src/"])
    assert any("wzorzec katalogu portu „src/”" in p for p in result.problems)


def test_guard_passes_after_merge_and_record(repo: Repo):
    repo.git("merge", "-q", "--no-edit", "upstream")
    # Po scaleniu, a przed zapisaniem punktu, pliki autora różnią się od starego punktu.
    assert not us.run_guard(repo.path, "base", "HEAD", PORT_PATHS).ok
    data = us.record(repo.path, commit="upstream", providers_release="v0.1.47", today=date(2026, 12, 9))
    assert data["desktop_version"] == "1.1"
    assert data["upstream_commit_subject"] == "chore: wydanie 1.1"
    assert data["synced_at"] == "2026-12-09" and data["providers_checked_at"] == "2026-12-09"
    assert data["port_paths"] == PORT_PATHS  # reszta pliku bez zmian
    repo.commit("port: nowy punkt synchronizacji")
    assert us.main(["--repo", str(repo.path), "guard"]) == 0


def test_record_requires_something_to_record(repo: Repo):
    with pytest.raises(us.SyncError):
        us.record(repo.path)


# --- prawdziwe repozytorium ------------------------------------------------------------------


def _has_commit(rev: str) -> bool:
    proc = subprocess.run(
        ["git", "rev-parse", "--verify", "--quiet", f"{rev}^{{commit}}"], cwd=REPO_ROOT, capture_output=True
    )
    return proc.returncode == 0


def test_sync_file_is_complete_and_matches_ci_pin():
    data = us.load_sync(REPO_ROOT)
    assert re.fullmatch(r"[0-9a-f]{40}", data["upstream_commit"])
    assert re.fullmatch(r"\d+\.\d+\.\d+", data["desktop_version"])
    for key in ("synced_at", "providers_checked_at"):
        assert re.fullmatch(r"\d{4}-\d{2}-\d{2}", data[key])
    assert data["port_paths"] == PORT_PATHS
    assert data["port_additions"] == PORT_ADDITIONS
    workflow = (REPO_ROOT / ".github" / "workflows" / "ios-core-tests.yml").read_text(encoding="utf-8")
    pin = re.search(r'PROVIDERS_REF:\s*"([^"]+)"', workflow).group(1)
    assert pin == data["providers_release"], "przypięte wydanie paczek w CI różni się od punktu synchronizacji"


def test_doc_lists_current_bridge_usage():
    doc = (REPO_ROOT / us.DOC_FILE).read_text(encoding="utf-8")
    assert us.doc_with_bridge_usage(doc, us.render_bridge_usage(REPO_ROOT)) == doc, (
        "lista w docs/ios/synchronizacja-upstream.md jest nieaktualna: "
        "python ios/python/upstream_sync.py bridge-usage --update-doc"
    )


def test_doc_has_no_tables():
    # Właściciel korzysta z czytnika ekranu: listy zamiast tabel.
    doc = (REPO_ROOT / us.DOC_FILE).read_text(encoding="utf-8")
    assert not re.search(r"^\s*\|.*\|\s*$", doc, flags=re.MULTILINE)


@pytest.mark.skipif(not _has_commit("v0.1.20") or not _has_commit("v0.2.0"), reason="brak pełnej historii (płytki klon)")
def test_real_history_v0_1_20_to_v0_2_0_detects_gui_and_core_changes():
    report = us.build_report(REPO_ROOT, "v0.1.20", "v0.2.0", port_paths=PORT_PATHS)
    assert len(report.commits) == 4
    paths = {g: {f.path for f in report.group_files(g)} for g in us.GROUP_ORDER}
    assert {"src/tvguide_app/gui/schedule_tabs.py", "src/tvguide_app/gui/main_frame.py"} == paths["interfejs"]
    assert {"src/tvguide_app/core/models.py", "src/tvguide_app/core/providers/teleman.py"} <= paths["rdzen"]
    assert len(paths["testy"]) == 5
    most = [w.text for w in report.warnings if w.category == "MOST"]
    assert any("klasa TelemanProvider" in t and "list_tv_categories (używa most)" in t for t in most)
    assert any("nowe: TvCategory" in w.text for w in report.warnings if w.category == "MODUŁ MOSTU")
    text = us.render_report(report)
    assert "nowa klasa TvCategoryProvider" in text  # widok kategorii w interfejsie desktop


@pytest.mark.skipif(not _has_commit(us.load_sync(REPO_ROOT)["upstream_commit"]), reason="brak punktu synchronizacji (płytki klon)")
def test_real_repo_guard_and_no_change_report():
    sync = us.load_sync(REPO_ROOT)
    result = us.run_guard(REPO_ROOT, sync["upstream_commit"], "HEAD", sync["port_paths"], sync["port_additions"])
    assert result.ok, result.problems
    assert result.extended == ["LICENSE"]  # linia praw autorskich portu pod linią autora (krok 23)
    report = us.build_report(REPO_ROOT, sync["upstream_commit"], sync["upstream_commit"], port_paths=PORT_PATHS)
    assert not report.has_changes
