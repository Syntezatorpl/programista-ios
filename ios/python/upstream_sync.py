"""Synchronizacja portu z repozytorium autora wersji desktop (krok 14).

Podpolecenia:

- `report` — co zmieniło się u autora od ostatniej synchronizacji: commity i pliki
  pogrupowane na interfejs, rdzeń, testy i resztę, z ostrzeżeniem, gdy zmiana dotyka
  klasy, funkcji albo metody rdzenia używanej przez most (`src/programista_bridge/`);
- `guard` — strażnik zasady „nie edytujemy plików autora”: każdy plik z drzewa
  punktu synchronizacji musi być w sprawdzanym commicie identyczny z wersją autora,
  a nowe pliki mogą leżeć tylko w katalogach portu. Wyjątek (krok 23): pliki autora
  z listy `port_additions` (np. `LICENSE`), do których port tylko dopisuje linie —
  każda linia autora zostaje na miejscu i w tej samej kolejności;
- `bridge-usage` — lista klas, funkcji i metod rdzenia, z których korzysta most
  (ta sama lista jest w `docs/ios/synchronizacja-upstream.md`, pilnuje jej test);
- `record` — zapisuje nowy punkt synchronizacji w `docs/ios/upstream-sync.json`.

Punkt synchronizacji to commit autora (`upstream/main`) ostatnio scalony do `main`.
Procedura: `docs/ios/synchronizacja-upstream.md`.

Tylko biblioteka standardowa i `git` — działa też systemowym Pythonem 3.12 w CI.
Uruchamiać z katalogu głównego repozytorium, np.:

    uv run --no-project --python 3.13 python ios/python/upstream_sync.py report
"""

from __future__ import annotations

import argparse
import ast
import difflib
import fnmatch
import json
import re
import subprocess
import sys
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
SYNC_FILE = "docs/ios/upstream-sync.json"
DOC_FILE = "docs/ios/synchronizacja-upstream.md"
BRIDGE_DIR = "src/programista_bridge"
CORE_PACKAGE = "tvguide_app"
DOC_BEGIN = "<!-- most-rdzen: początek; generuje: python ios/python/upstream_sync.py bridge-usage --update-doc -->"
DOC_END = "<!-- most-rdzen: koniec -->"

GROUP_ORDER = ("interfejs", "rdzen", "testy", "reszta")
GROUP_TITLES = {
    "interfejs": "Interfejs",
    "rdzen": "Rdzeń",
    "testy": "Testy",
    "reszta": "Reszta",
}
GROUP_HINTS = {
    "interfejs": (
        "src/tvguide_app/gui/ oraz start aplikacji wx (app.py, __main__.py). Nie działa na iOS; "
        "przejrzeć pod kątem nowych funkcji i logiki do przeniesienia (PLAN.md, sekcje 3.4 i 5)."
    ),
    "rdzen": (
        "src/tvguide_app/core/ i src/tvguide_app/__init__.py. Działa w aplikacji iOS bez zmian; "
        "sprawdzić ostrzeżenia dotyczące mostu i uruchomić testy w obu wariantach parsera."
    ),
    "testy": "tests/. Uruchamiane w CI w obu wariantach parsera (z lxml i z obejściem).",
    "reszta": "Pozostałe pliki autora: workflow, instalator, skrypty, dokumentacja, pyproject.toml.",
}
STATUS_WORDS = {
    "A": "nowy",
    "M": "zmieniony",
    "D": "usunięty",
    "R": "przeniesiony",
    "C": "skopiowany",
    "T": "zmieniony typ",
}
WARNING_ORDER = (
    "HISTORIA",
    "MOST",
    "MODUŁ MOSTU",
    "KATALOG PORTU",
    "DOPISKI PORTU",
    "WORKFLOW AUTORA",
    "ZALEŻNOŚCI",
)
KIND_WORDS = {"klasa": "klasa", "funkcja": "funkcja", "stała": "stała"}
STATUS_ADJECTIVES = {"nowa": "nowa", "usunięta": "usunięta", "zmieniona": "zmieniona"}


class SyncError(RuntimeError):
    """Błąd z czytelnym komunikatem po polsku (kod wyjścia 2)."""


# --- git -------------------------------------------------------------------------


def git(repo: Path, *args: str, check: bool = True) -> str:
    proc = subprocess.run(
        ["git", "-c", "core.quotepath=false", *args],
        cwd=repo,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if check and proc.returncode != 0:
        raise SyncError(f"git {' '.join(args)}: {proc.stderr.strip() or proc.returncode}")
    return proc.stdout


def rev_parse(repo: Path, rev: str) -> str:
    proc = subprocess.run(
        ["git", "rev-parse", "--verify", "--quiet", f"{rev}^{{commit}}"],
        cwd=repo,
        capture_output=True,
        text=True,
    )
    sha = proc.stdout.strip()
    if proc.returncode != 0 or not sha:
        raise SyncError(
            f"Nie znaleziono commita „{rev}” w repozytorium. Jeśli to klon płytki (CI), "
            "pobierz pełną historię (actions/checkout z fetch-depth: 0); lokalnie: git fetch upstream."
        )
    return sha


def is_ancestor(repo: Path, ancestor: str, descendant: str) -> bool:
    proc = subprocess.run(
        ["git", "merge-base", "--is-ancestor", ancestor, descendant], cwd=repo, capture_output=True
    )
    return proc.returncode == 0


def show_file(repo: Path, rev: str, path: str) -> str | None:
    proc = subprocess.run(
        ["git", "show", f"{rev}:{path}"],
        cwd=repo,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    return proc.stdout if proc.returncode == 0 else None


def ls_tree(repo: Path, rev: str) -> dict[str, tuple[str, str]]:
    """Ścieżka → (tryb, skrót obiektu) dla wszystkich plików commita."""
    out = git(repo, "ls-tree", "-r", "-z", "--full-tree", rev)
    files: dict[str, tuple[str, str]] = {}
    for record in out.split("\0"):
        if not record:
            continue
        meta, path = record.split("\t", 1)
        mode, _type, obj = meta.split()
        files[path] = (mode, obj)
    return files


# --- plik punktu synchronizacji --------------------------------------------------


def load_sync(repo: Path) -> dict[str, Any]:
    path = repo / SYNC_FILE
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as e:
        raise SyncError(f"Brak pliku {SYNC_FILE}.") from e


def save_sync(repo: Path, data: dict[str, Any]) -> None:
    text = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    (repo / SYNC_FILE).write_text(text, encoding="utf-8", newline="\n")


def desktop_version_at(repo: Path, rev: str) -> str | None:
    source = show_file(repo, rev, "src/tvguide_app/__init__.py")
    if source is None:
        return None
    match = re.search(r"""^__version__\s*=\s*["']([^"']+)["']""", source, flags=re.MULTILINE)
    return match.group(1) if match else None


# --- język ------------------------------------------------------------------------


def plural(n: int, one: str, few: str, many: str) -> str:
    if n == 1:
        return f"{n} {one}"
    if n % 10 in (2, 3, 4) and n % 100 not in (12, 13, 14):
        return f"{n} {few}"
    return f"{n} {many}"


def commits_word(n: int) -> str:
    return plural(n, "commit", "commity", "commitów")


def files_word(n: int) -> str:
    return plural(n, "plik", "pliki", "plików")


def join_names(names: list[str], limit: int = 25) -> str:
    shown = names[:limit]
    text = ", ".join(shown)
    if len(names) > limit:
        text += f" i {len(names) - limit} więcej"
    return text


# --- definicje w kodzie Pythona -----------------------------------------------------


@dataclass(frozen=True)
class Definition:
    kind: str  # klasa, funkcja, stała, metoda, pole
    dump: str


def _assigned_names(node: ast.stmt) -> list[str]:
    if isinstance(node, ast.Assign):
        return [t.id for t in node.targets if isinstance(t, ast.Name)]
    if isinstance(node, ast.AnnAssign) and isinstance(node.target, ast.Name):
        return [node.target.id]
    return []


def definitions(source: str) -> dict[str, Definition] | None:
    """Definicje najwyższego poziomu i członkowie klas: `Nazwa` i `Klasa.członek`.

    Porównanie przez `ast.dump`, więc same zmiany formatowania i komentarzy nie liczą się
    jako zmiany; zmiana docstringu — tak. `None`, gdy plik nie daje się sparsować.
    """
    try:
        tree = ast.parse(source)
    except SyntaxError:
        return None
    out: dict[str, Definition] = {}
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            out[node.name] = Definition("funkcja", ast.dump(node))
        elif isinstance(node, ast.ClassDef):
            out[node.name] = Definition("klasa", ast.dump(node))
            for member in node.body:
                if isinstance(member, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    out[f"{node.name}.{member.name}"] = Definition("metoda", ast.dump(member))
                else:
                    for name in _assigned_names(member):
                        out[f"{node.name}.{name}"] = Definition("pole", ast.dump(member))
        else:
            for name in _assigned_names(node):
                out[name] = Definition("stała", ast.dump(node))
    return out


@dataclass
class TopChange:
    """Zmiana jednej definicji najwyższego poziomu (z członkami, gdy to klasa)."""

    name: str
    kind: str
    status: str  # nowa, usunięta, zmieniona
    members_added: list[str] = field(default_factory=list)
    members_removed: list[str] = field(default_factory=list)
    members_changed: list[str] = field(default_factory=list)

    def all_members(self) -> list[str]:
        return self.members_added + self.members_removed + self.members_changed


def diff_definitions(old_source: str | None, new_source: str | None) -> list[TopChange] | None:
    old = definitions(old_source) if old_source is not None else {}
    new = definitions(new_source) if new_source is not None else {}
    if old is None or new is None:
        return None
    changes: list[TopChange] = []
    tops = sorted({k for k in (*old, *new) if "." not in k})
    for top in tops:
        before, after = old.get(top), new.get(top)
        if before is not None and after is not None and before.dump == after.dump:
            continue
        kind = (after or before).kind  # type: ignore[union-attr]
        if before is None:
            changes.append(TopChange(top, kind, "nowa"))
            continue
        if after is None:
            changes.append(TopChange(top, kind, "usunięta"))
            continue
        change = TopChange(top, kind, "zmieniona")
        prefix = f"{top}."
        members = sorted({k[len(prefix):] for k in (*old, *new) if k.startswith(prefix)})
        for member in members:
            mb, ma = old.get(prefix + member), new.get(prefix + member)
            if mb is None:
                change.members_added.append(member)
            elif ma is None:
                change.members_removed.append(member)
            elif mb.dump != ma.dump:
                change.members_changed.append(member)
        changes.append(change)
    return changes


def module_for_path(path: str) -> str | None:
    """`src/tvguide_app/core/models.py` → `tvguide_app.core.models`."""
    if not path.startswith(f"src/{CORE_PACKAGE}/") and path != f"src/{CORE_PACKAGE}/__init__.py":
        return None
    if not path.endswith(".py"):
        return None
    dotted = path[len("src/") : -len(".py")].replace("/", ".")
    if dotted.endswith(".__init__"):
        dotted = dotted[: -len(".__init__")]
    return dotted


def path_for_module(repo: Path, module: str) -> str:
    base = "src/" + module.replace(".", "/")
    if (repo / f"{base}/__init__.py").is_file():
        return f"{base}/__init__.py"
    return f"{base}.py"


# --- użycie rdzenia przez most -------------------------------------------------------


@dataclass
class BridgeUsage:
    """Co most bierze z rdzenia — wyliczone z kodu `src/programista_bridge/` (moduł `ast`).

    Członek klasy liczy się jako używany, gdy jego nazwa występuje w moście jako atrybut
    (`obj.nazwa`), a konstruktor `__init__` — gdy most wywołuje klasę (`Klasa(...)`).
    To przybliżenie z nadmiarem: ta sama nazwa atrybutu na innym obiekcie też się liczy.
    """

    imports: dict[str, set[str]]  # moduł rdzenia → importowane nazwy
    attributes: set[str]  # nazwy atrybutów używane w kodzie mostu (obj.nazwa)
    called: set[str] = field(default_factory=set)  # nazwy wywoływane wprost: Nazwa(...)

    def imported_names(self) -> set[str]:
        return {name for names in self.imports.values() for name in names}

    def uses_member(self, class_name: str, member: str) -> bool:
        if member == "__init__":
            return class_name in self.called
        return member in self.attributes


def scan_bridge(repo: Path) -> BridgeUsage:
    imports: dict[str, set[str]] = {}
    attributes: set[str] = set()
    called: set[str] = set()
    for path in sorted((repo / BRIDGE_DIR).rglob("*.py")):
        tree = ast.parse(path.read_text(encoding="utf-8"))
        for node in ast.walk(tree):
            if isinstance(node, ast.ImportFrom) and node.level == 0 and node.module:
                if node.module == CORE_PACKAGE or node.module.startswith(CORE_PACKAGE + "."):
                    imports.setdefault(node.module, set()).update(a.name for a in node.names)
            elif isinstance(node, ast.Import):
                for alias in node.names:
                    if alias.name == CORE_PACKAGE or alias.name.startswith(CORE_PACKAGE + "."):
                        imports.setdefault(alias.name, set())
            elif isinstance(node, ast.Attribute):
                attributes.add(node.attr)
            elif isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
                called.add(node.func.id)
            elif isinstance(node, ast.ClassDef):
                # Klasa mostu dziedzicząca po klasie rdzenia woła jej konstruktor przez super().
                called.update(b.id for b in node.bases if isinstance(b, ast.Name))
    return BridgeUsage(imports, attributes, called)


def bridge_usage_lines(repo: Path, usage: BridgeUsage | None = None) -> list[str]:
    """Lista Markdown: moduł → importowane nazwy, a dla klas członkowie używani przez most."""
    usage = usage or scan_bridge(repo)
    lines: list[str] = []
    for module in sorted(usage.imports):
        rel = path_for_module(repo, module)
        source_path = repo / rel
        defs = definitions(source_path.read_text(encoding="utf-8")) if source_path.is_file() else None
        names = sorted(usage.imports[module])
        lines.append(f"- `{module}` (`{rel}`)" + (":" if names else " — import całego modułu"))
        for name in names:
            definition = (defs or {}).get(name)
            kind = definition.kind if definition else "nazwa"
            if kind != "klasa":
                lines.append(f"  - {kind} `{name}`")
                continue
            prefix = f"{name}."
            members = sorted(
                k[len(prefix):]
                for k in (defs or {})
                if k.startswith(prefix) and usage.uses_member(name, k[len(prefix):])
            )
            text = f"  - klasa `{name}`"
            if members:
                text += ": " + ", ".join(f"`{m}`" for m in members)
            lines.append(text)
    return lines


def render_bridge_usage(repo: Path) -> str:
    return "\n".join(bridge_usage_lines(repo)) + "\n"


def doc_with_bridge_usage(doc: str, usage_text: str) -> str:
    begin, end = doc.find(DOC_BEGIN), doc.find(DOC_END)
    if begin < 0 or end < begin:
        raise SyncError(f"W {DOC_FILE} brak znaczników listy użycia rdzenia przez most.")
    return doc[: begin + len(DOC_BEGIN)] + "\n\n" + usage_text + "\n" + doc[end:]


# --- raport zmian u autora -----------------------------------------------------------


@dataclass
class Commit:
    sha: str
    short: str
    day: str
    author: str
    subject: str


@dataclass
class FileChange:
    status: str
    path: str
    old_path: str | None
    group: str
    added: int | None = None
    removed: int | None = None
    commits: list[str] = field(default_factory=list)
    definitions: list[TopChange] | None = None
    unparsable: bool = False


@dataclass
class Warning_:
    category: str
    text: str


@dataclass
class Report:
    since: str
    until: str
    since_label: str
    until_label: str
    since_version: str | None
    until_version: str | None
    ancestor: bool
    commits: list[Commit]
    files: list[FileChange]
    warnings: list[Warning_]

    @property
    def has_changes(self) -> bool:
        return bool(self.commits or self.files)

    def group_files(self, group: str) -> list[FileChange]:
        return [f for f in self.files if f.group == group]

    def to_json(self) -> dict[str, Any]:
        return {
            "od": self.since,
            "do": self.until,
            "od_opis": self.since_label,
            "do_opis": self.until_label,
            "wersja_od": self.since_version,
            "wersja_do": self.until_version,
            "przodek": self.ancestor,
            "zmiany": self.has_changes,
            "commity": [c.__dict__ for c in self.commits],
            "pliki": {g: [f.path for f in self.group_files(g)] for g in GROUP_ORDER},
            "ostrzeżenia": [{"rodzaj": w.category, "tekst": w.text} for w in self.warnings],
        }


def classify(path: str) -> str:
    if path.startswith("src/tvguide_app/gui/") or path in (
        "src/tvguide_app/app.py",
        "src/tvguide_app/__main__.py",
    ):
        return "interfejs"
    if path.startswith("src/tvguide_app/core/") or path == "src/tvguide_app/__init__.py":
        return "rdzen"
    if path.startswith("tests/"):
        return "testy"
    return "reszta"


def matches_port_paths(path: str, patterns: list[str]) -> bool:
    for pattern in patterns:
        if pattern.endswith("/"):
            if path.startswith(pattern):
                return True
        elif fnmatch.fnmatchcase(path, pattern):
            return True
    return False


def _parse_name_status(out: str) -> list[tuple[str, str, str | None]]:
    parts = [p for p in out.split("\0")]
    result: list[tuple[str, str, str | None]] = []
    i = 0
    while i < len(parts) and parts[i]:
        status = parts[i][0]
        if status in ("R", "C"):
            result.append((status, parts[i + 2], parts[i + 1]))
            i += 3
        else:
            result.append((status, parts[i + 1], None))
            i += 2
    return result


def _parse_numstat(out: str) -> dict[str, tuple[int | None, int | None]]:
    stats: dict[str, tuple[int | None, int | None]] = {}
    parts = out.split("\0")
    i = 0
    while i < len(parts) and parts[i]:
        added, removed, path = parts[i].split("\t", 2)
        a = int(added) if added != "-" else None
        r = int(removed) if removed != "-" else None
        if path == "":  # zmiana nazwy: kolejne pola to stara i nowa ścieżka
            path = parts[i + 2]
            i += 3
        else:
            i += 1
        stats[path] = (a, r)
    return stats


def _commits_per_file(repo: Path, since: str, until: str) -> dict[str, list[str]]:
    out = git(repo, "log", "-M", "--name-only", "--format=%x1e%h", f"{since}..{until}")
    per_file: dict[str, list[str]] = {}
    for chunk in out.split("\x1e"):
        lines = [line for line in chunk.splitlines() if line.strip()]
        if not lines:
            continue
        short, paths = lines[0].strip(), lines[1:]
        for path in paths:
            per_file.setdefault(path.strip(), []).insert(0, short)
    return per_file


def build_report(
    repo: Path,
    since: str,
    until: str,
    *,
    since_label: str = "",
    until_label: str = "",
    port_paths: list[str] | None = None,
    port_additions: list[str] | None = None,
    usage: BridgeUsage | None = None,
) -> Report:
    since_sha, until_sha = rev_parse(repo, since), rev_parse(repo, until)
    usage = usage or scan_bridge(repo)
    port_paths = port_paths or []
    port_additions = port_additions or []

    log = git(
        repo,
        "log",
        "--reverse",
        "--date=short",
        "--format=%H%x1f%h%x1f%ad%x1f%an%x1f%s%x1e",
        f"{since_sha}..{until_sha}",
    )
    commits = [
        Commit(*record.strip("\n").split("\x1f", 4))
        for record in log.split("\x1e")
        if record.strip()
    ]

    name_status = _parse_name_status(git(repo, "diff", "-M", "--name-status", "-z", since_sha, until_sha))
    numstat = _parse_numstat(git(repo, "diff", "-M", "--numstat", "-z", since_sha, until_sha))
    per_file = _commits_per_file(repo, since_sha, until_sha)

    files: list[FileChange] = []
    for status, path, old_path in name_status:
        change = FileChange(status, path, old_path, classify(path))
        change.added, change.removed = numstat.get(path, (None, None))
        change.commits = per_file.get(path, [])
        if path.endswith(".py") and path.startswith("src/tvguide_app/"):
            old_source = show_file(repo, since_sha, old_path or path) if status != "A" else None
            new_source = show_file(repo, until_sha, path) if status != "D" else None
            change.definitions = diff_definitions(old_source, new_source)
            change.unparsable = change.definitions is None
        files.append(change)

    report = Report(
        since=since_sha,
        until=until_sha,
        since_label=since_label,
        until_label=until_label,
        since_version=desktop_version_at(repo, since_sha),
        until_version=desktop_version_at(repo, until_sha),
        ancestor=is_ancestor(repo, since_sha, until_sha),
        commits=commits,
        files=files,
        warnings=[],
    )
    report.warnings = collect_warnings(report, usage, port_paths, port_additions)
    return report


def _describe_top_change(change: TopChange, usage: BridgeUsage | None = None) -> str:
    word = f"{STATUS_ADJECTIVES[change.status]} {KIND_WORDS.get(change.kind, change.kind)} {change.name}"
    parts: list[str] = []

    def mark(names: list[str]) -> list[str]:
        if usage is None:
            return names
        return [f"{n} (używa most)" if usage.uses_member(change.name, n) else n for n in names]

    if change.members_added:
        parts.append("nowe: " + join_names(mark(change.members_added)))
    if change.members_changed:
        parts.append("zmienione: " + join_names(mark(change.members_changed)))
    if change.members_removed:
        parts.append("usunięte: " + join_names(mark(change.members_removed)))
    if change.status == "zmieniona" and change.kind == "klasa" and not parts:
        parts.append("zmiana w nagłówku klasy (bazy, dekoratory) albo w docstringu")
    return word + (" — " + "; ".join(parts) if parts else "")


def collect_warnings(
    report: Report,
    usage: BridgeUsage,
    port_paths: list[str],
    port_additions: list[str] | None = None,
) -> list[Warning_]:
    warnings: list[Warning_] = []
    port_additions = port_additions or []
    imported_names = usage.imported_names()

    if not report.ancestor:
        warnings.append(
            Warning_(
                "HISTORIA",
                "punkt synchronizacji nie jest przodkiem sprawdzanej wersji autora — autor przepisał "
                "historię (np. git push --force) albo podano zły zakres. Scalanie może dać konflikty; "
                "zatrzymaj się i ustal przyczynę.",
            )
        )

    for change in report.files:
        module = module_for_path(change.path) or (module_for_path(change.old_path) if change.old_path else None)
        if module and change.group == "rdzen":
            module_used = module in usage.imports
            if change.unparsable:
                if module_used:
                    warnings.append(
                        Warning_("MOST", f"nie udało się przeanalizować {change.path} (moduł {module} używany przez most).")
                    )
                continue
            other: dict[str, list[str]] = {}
            for top in change.definitions or []:
                if module_used and top.name in usage.imports[module]:
                    warnings.append(
                        Warning_(
                            "MOST",
                            f"{_describe_top_change(top, usage)} w {module} ({change.path}) — "
                            "z tej definicji korzysta most.",
                        )
                    )
                elif top.name in imported_names:
                    # Ta sama nazwa importowana przez most z innego modułu (np. klasa przeniesiona
                    # i ponownie eksportowana) — ostrożnie traktujemy to jak użycie przez most.
                    warnings.append(
                        Warning_(
                            "MOST",
                            f"{_describe_top_change(top, usage)} w {module} ({change.path}) — "
                            "most importuje tę nazwę z innego modułu; sprawdzić, czy to ta sama definicja.",
                        )
                    )
                elif module_used:
                    other.setdefault(top.status, []).append(top.name)
            if other:
                summary = "; ".join(
                    f"{label}: {join_names(other[status])}"
                    for status, label in (("nowa", "nowe"), ("zmieniona", "zmienione"), ("usunięta", "usunięte"))
                    if status in other
                )
                warnings.append(
                    Warning_(
                        "MODUŁ MOSTU",
                        f"w {module} ({change.path}) zmieniły się definicje, których most nie importuje "
                        f"wprost — {summary}. Most importuje z tego modułu: "
                        f"{', '.join(sorted(usage.imports[module]))}; sprawdzić, czy zmiana ich dotyczy.",
                    )
                )
            if change.status == "D" and module_used:
                warnings.append(Warning_("MOST", f"usunięty moduł {module}, z którego importuje most."))
            if change.status == "R" and change.old_path and module_for_path(change.old_path) in usage.imports:
                warnings.append(
                    Warning_("MOST", f"przeniesiony moduł {module_for_path(change.old_path)} → {module}; most importuje starą ścieżkę.")
                )

        if change.path.startswith(".github/workflows/"):
            what = {
                "A": "nowy workflow autora — po scaleniu do main zacznie działać w tym repozytorium",
                "D": "usunięty workflow autora",
            }.get(change.status, "zmieniony workflow autora")
            warnings.append(
                Warning_(
                    "WORKFLOW AUTORA",
                    f"{what}: {change.path}. Sprawdzić wyzwalacze i system (macOS jest 10 razy droższy) "
                    "przed wypchnięciem gałęzi; procedura: docs/ios/synchronizacja-upstream.md, krok 3.",
                )
            )
        if change.path == "pyproject.toml":
            warnings.append(
                Warning_(
                    "ZALEŻNOŚCI",
                    "zmieniony pyproject.toml — sprawdzić zależności i wersję Pythona względem "
                    "ios/python/requirements-*.txt (na iOS tylko koła czysto pythonowe, bez lxml).",
                )
            )
        if matches_port_paths(change.path, port_paths):
            warnings.append(
                Warning_(
                    "KATALOG PORTU",
                    f"autor zmienił plik w katalogu zarezerwowanym dla portu: {change.path} — możliwy konflikt "
                    "przy scaleniu i do decyzji, czyj jest ten plik.",
                )
            )
        if change.path in port_additions or (change.old_path and change.old_path in port_additions):
            warnings.append(
                Warning_(
                    "DOPISKI PORTU",
                    f"autor zmienił plik, do którego port dopisuje linie: {change.path} — przy scaleniu "
                    "możliwy konflikt obok dopisku portu. Weź treść autora bez zmian i zostaw dopisane "
                    "linie portu; strażnik sprawdzi to po zapisie nowego punktu synchronizacji.",
                )
            )
    priority = {name: i for i, name in enumerate(WARNING_ORDER)}
    warnings.sort(key=lambda w: priority.get(w.category, len(priority)))  # sortowanie stabilne
    return warnings


def render_report(report: Report) -> str:
    lines = ["Raport zmian u autora wersji desktop (michaldziwisz/programista)", ""]
    since_desc = report.since_label or "podany punkt początkowy"
    until_desc = report.until_label or "podany punkt końcowy"
    lines.append(
        f"Od: {report.since[:7]} ({since_desc}; wersja desktop {report.since_version or 'nieznana'})"
    )
    lines.append(
        f"Do: {report.until[:7]} ({until_desc}; wersja desktop {report.until_version or 'nieznana'})"
    )
    if not report.has_changes:
        lines.append("")
        lines.append("Wynik: brak zmian od ostatniej synchronizacji. Scalanie nie jest potrzebne.")
        return "\n".join(lines) + "\n"

    counts = ", ".join(
        f"{GROUP_TITLES[g].lower()} {len(report.group_files(g))}" for g in GROUP_ORDER
    )
    lines.append("")
    lines.append(
        f"Wynik: {commits_word(len(report.commits))}, {files_word(len(report.files))} ({counts}). "
        f"Ostrzeżenia: {len(report.warnings)}."
    )

    lines += ["", "Ostrzeżenia"]
    if report.warnings:
        lines += [f"- {w.category}: {w.text}" for w in report.warnings]
    else:
        lines.append("- brak")

    lines += ["", f"Commity od najstarszego ({len(report.commits)})"]
    lines += [f"- {c.short}, {c.day}, {c.author}: {c.subject}" for c in report.commits] or ["- brak"]

    for group in GROUP_ORDER:
        files = report.group_files(group)
        lines += ["", f"{GROUP_TITLES[group]} ({files_word(len(files))})", GROUP_HINTS[group]]
        if not files:
            lines.append("- bez zmian")
            continue
        for change in files:
            status = STATUS_WORDS.get(change.status, change.status)
            text = f"- {status} {change.path}"
            if change.old_path:
                text += f" (z {change.old_path})"
            details = []
            if change.added is not None:
                details.append(f"dodane linie {change.added}, usunięte {change.removed}")
            elif change.status != "D":
                details.append("plik binarny")
            if change.commits:
                details.append("commity: " + ", ".join(change.commits))
            if details:
                text += ": " + "; ".join(details)
            lines.append(text)
            if change.unparsable:
                lines.append("  - nie udało się przeanalizować definicji (błąd składni)")
            for top in change.definitions or []:
                lines.append(f"  - {_describe_top_change(top)}")
    return "\n".join(lines) + "\n"


# --- strażnik plików autora ------------------------------------------------------------


@dataclass
class GuardResult:
    base: str
    head: str
    author_files: int
    port_files: int
    problems: list[str]
    extended: list[str] = field(default_factory=list)

    @property
    def ok(self) -> bool:
        return not self.problems


def only_lines_added(old: str, new: str) -> bool:
    """Czy `new` to `old` z dopisanymi liniami: każda linia `old` zostaje, w tej samej kolejności."""
    old_lines = old.replace("\r\n", "\n").splitlines()
    new_lines = new.replace("\r\n", "\n").splitlines()
    matcher = difflib.SequenceMatcher(None, old_lines, new_lines, autojunk=False)
    return all(tag in ("equal", "insert") for tag, *_ in matcher.get_opcodes())


def run_guard(
    repo: Path,
    base: str,
    head: str,
    port_paths: list[str],
    port_additions: list[str] | None = None,
) -> GuardResult:
    base_sha, head_sha = rev_parse(repo, base), rev_parse(repo, head)
    author = ls_tree(repo, base_sha)
    current = ls_tree(repo, head_sha)
    problems: list[str] = []
    extended: list[str] = []
    port_additions = port_additions or []

    if not is_ancestor(repo, base_sha, head_sha):
        problems.append(
            f"punkt synchronizacji {base_sha[:7]} nie jest przodkiem sprawdzanej wersji — "
            f"{SYNC_FILE} wskazuje commit autora, którego nie scalono do tej gałęzi."
        )
    for pattern in port_paths:
        covered = sorted(p for p in author if matches_port_paths(p, [pattern]))
        if covered:
            problems.append(
                f"wzorzec katalogu portu „{pattern}” obejmuje pliki autora (np. {covered[0]}) — "
                f"popraw port_paths w {SYNC_FILE}."
            )
    for path in port_additions:
        if path not in author:
            problems.append(
                f"„{path}” z port_additions nie jest plikiem autora w punkcie synchronizacji — "
                f"popraw port_additions w {SYNC_FILE}."
            )
    for path in sorted(author):
        if path not in current:
            problems.append(f"usunięty plik autora: {path}")
        elif current[path] != author[path]:
            same_content = current[path][1] == author[path][1]
            same_mode = current[path][0] == author[path][0]
            if path in port_additions and same_mode and not same_content:
                old, new = show_file(repo, base_sha, path), show_file(repo, head_sha, path)
                if old is not None and new is not None and only_lines_added(old, new):
                    extended.append(path)
                else:
                    problems.append(f"plik autora z dopiskami portu zmieniony poza dopiskami: {path}")
                continue
            what = "zmieniony tryb pliku autora" if same_content else "zmieniony plik autora"
            problems.append(f"{what}: {path}")
    port_files = 0
    for path in sorted(set(current) - set(author)):
        if matches_port_paths(path, port_paths):
            port_files += 1
        else:
            problems.append(f"nowy plik poza katalogami portu: {path}")
    return GuardResult(base_sha, head_sha, len(author), port_files, problems, extended)


def render_guard(result: GuardResult, port_paths: list[str]) -> str:
    lines = [
        "Strażnik plików autora",
        f"Punkt synchronizacji: {result.base[:7]} ({SYNC_FILE}); sprawdzana wersja: {result.head[:7]}.",
        f"Pliki autora: {result.author_files}; pliki portu w dozwolonych katalogach: {result.port_files}.",
        "Dozwolone katalogi portu: " + ", ".join(port_paths) + ".",
    ]
    if result.extended:
        lines.append(
            "Pliki autora z dopisanymi liniami portu (linie autora bez zmian): " + ", ".join(result.extended) + "."
        )
    if result.ok and result.extended:
        lines.append("Wynik: OK — pliki autora są identyczne z jego wersją, poza dopisanymi liniami portu.")
    elif result.ok:
        lines.append("Wynik: OK — wszystkie pliki autora są identyczne z jego wersją.")
    else:
        lines.append(f"Wynik: BŁĄD — problemy: {len(result.problems)}.")
        lines += [f"- {p}" for p in result.problems]
        lines.append(
            "Port nie edytuje plików autora (CLAUDE.md). Cofnij zmianę albo, jeśli to scalenie "
            "upstream/main, zapisz nowy punkt: upstream_sync.py record --commit upstream/main. "
            "Opis: docs/ios/synchronizacja-upstream.md."
        )
    return "\n".join(lines) + "\n"


# --- zapis punktu synchronizacji ---------------------------------------------------------


def record(
    repo: Path,
    *,
    commit: str | None = None,
    providers_release: str | None = None,
    today: date | None = None,
) -> dict[str, Any]:
    if not commit and not providers_release:
        raise SyncError("Podaj --commit albo --providers-release (albo oba).")
    today_text = (today or date.today()).isoformat()
    data = load_sync(repo)
    if commit:
        sha = rev_parse(repo, commit)
        data["upstream_commit"] = sha
        data["upstream_commit_subject"] = git(repo, "log", "-1", "--format=%s", sha).strip()
        data["desktop_version"] = desktop_version_at(repo, sha)
        data["synced_at"] = today_text
    if providers_release:
        data["providers_release"] = providers_release
        data["providers_checked_at"] = today_text
    save_sync(repo, data)
    return data


# --- wejście -------------------------------------------------------------------------------


def _write_output(text: str, path: Path | None) -> None:
    print(text, end="")
    if path:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser(description=__doc__.split("\n\n", 1)[0])
    parser.add_argument("--repo", type=Path, default=REPO_ROOT, help="katalog repozytorium (domyślnie to repozytorium)")
    sub = parser.add_subparsers(dest="command", required=True)

    p_report = sub.add_parser("report", help="co zmieniło się u autora od ostatniej synchronizacji")
    p_report.add_argument("--since", help="początek zakresu (domyślnie punkt synchronizacji z pliku)")
    p_report.add_argument("--until", default="upstream/main", help="koniec zakresu (domyślnie upstream/main)")
    p_report.add_argument("--until-label", help="opis końca zakresu w raporcie (np. upstream/main)")
    p_report.add_argument("--output", type=Path, help="zapisz raport tekstowy do pliku (UTF-8)")
    p_report.add_argument("--json", type=Path, help="zapisz dane raportu jako JSON")

    p_guard = sub.add_parser("guard", help="strażnik zasady „nie edytujemy plików autora”")
    p_guard.add_argument("--base", help="punkt synchronizacji (domyślnie z pliku)")
    p_guard.add_argument("--head", default="HEAD", help="sprawdzana wersja (domyślnie HEAD)")

    p_usage = sub.add_parser("bridge-usage", help="klasy i metody rdzenia używane przez most")
    group = p_usage.add_mutually_exclusive_group()
    group.add_argument("--update-doc", action="store_true", help=f"wpisz listę do {DOC_FILE}")
    group.add_argument("--check-doc", action="store_true", help=f"sprawdź, czy lista w {DOC_FILE} jest aktualna")

    p_record = sub.add_parser("record", help=f"zapisz nowy punkt synchronizacji w {SYNC_FILE}")
    p_record.add_argument("--commit", help="scalony commit autora, np. upstream/main")
    p_record.add_argument("--providers-release", help="sprawdzone wydanie paczek dostawców, np. v0.1.47")

    options = parser.parse_args(argv)
    repo: Path = options.repo.resolve()
    try:
        if options.command == "report":
            sync = load_sync(repo)
            since = options.since or sync["upstream_commit"]
            since_label = (
                f"punkt ostatniej synchronizacji z {SYNC_FILE}, {sync.get('synced_at', '?')}"
                if not options.since
                else options.since
            )
            report = build_report(
                repo,
                since,
                options.until,
                since_label=since_label,
                until_label=options.until_label or options.until,
                port_paths=sync.get("port_paths", []),
                port_additions=sync.get("port_additions", []),
            )
            _write_output(render_report(report), options.output)
            if options.json:
                options.json.parent.mkdir(parents=True, exist_ok=True)
                options.json.write_text(
                    json.dumps(report.to_json(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
                )
            return 0
        if options.command == "guard":
            sync = load_sync(repo)
            port_paths = sync.get("port_paths", [])
            result = run_guard(
                repo,
                options.base or sync["upstream_commit"],
                options.head,
                port_paths,
                sync.get("port_additions", []),
            )
            print(render_guard(result, port_paths), end="")
            return 0 if result.ok else 1
        if options.command == "bridge-usage":
            text = render_bridge_usage(repo)
            if not (options.update_doc or options.check_doc):
                print(text, end="")
                return 0
            doc_path = repo / DOC_FILE
            doc = doc_path.read_text(encoding="utf-8")
            updated = doc_with_bridge_usage(doc, text)
            if options.check_doc:
                if updated != doc:
                    print(f"Lista w {DOC_FILE} jest nieaktualna: uruchom bridge-usage --update-doc.")
                    return 1
                print(f"Lista w {DOC_FILE} jest aktualna.")
                return 0
            doc_path.write_text(updated, encoding="utf-8", newline="\n")
            print(f"Zapisano listę w {DOC_FILE}.")
            return 0
        if options.command == "record":
            data = record(repo, commit=options.commit, providers_release=options.providers_release)
            print(json.dumps(data, ensure_ascii=False, indent=2))
            return 0
    except SyncError as e:
        print(f"Błąd: {e}", file=sys.stderr)
        return 2
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
