"""Składa Pythona dla aplikacji iOS: pakiet BeeWare oraz kod i zależności aplikacji.

Polecenia (uruchamiać z katalogu głównego repozytorium):

- `fetch-support` — pobiera przypięty pakiet `Python-3.13-iOS-support` z wydań
  `beeware/Python-Apple-support`, sprawdza SHA-256 i rozpakowuje
  `Python.xcframework` oraz `VERSIONS` do `ios/build/support/`;
  wypisuje układ pakietu (diagnostyka) i sprawdza, czy ma wszystko, czego
  potrzebuje krok budowania `ios/scripts/install-python-in-app.sh`.
- `assemble` — buduje `ios/build/python-app/`:
  - `app/` — rdzeń `tvguide_app` (tylko `__init__.py` i `core/`, bez zmian)
    i most `programista_bridge` (bez wtyczki pytest i narzędzia wiersza poleceń),
  - `app_packages/` — zależności z `requirements-runtime.lock.txt`, wyłącznie
    koła czysto pythonowe, z weryfikacją sum,
  - `manifest.json` — wersje i rozmiary.
- `all` — oba powyższe.

Do bundla aplikacji katalogi trafiają w czasie budowania Xcode
(`ios/scripts/install-python-in-app.sh`), zgodnie z instrukcją
„Adding Python to an iOS project” z dokumentacji CPython 3.13.

Działa na Windows, Linuksie i macOS (`uv run --no-project --python 3.13 --with pip …`).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
from dataclasses import dataclass
from pathlib import Path

PYTHON_TAG = "3.13"
SUPPORT_RELEASE = "3.13-b18"
SUPPORT_ASSET = "Python-3.13-iOS-support.b18.tar.gz"
SUPPORT_SHA256 = "d06acf2a9c7964a8689566353a0e707402eff822037de5e29ba0e16040f7047d"
SUPPORT_URL = (
    "https://github.com/beeware/Python-Apple-support/releases/download/"
    f"{SUPPORT_RELEASE}/{SUPPORT_ASSET}"
)

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_BUILD_DIR = REPO_ROOT / "ios" / "build"
LOCK_FILE = REPO_ROOT / "ios" / "python" / "requirements-runtime.lock.txt"

# Pliki, które nie mogą trafić do app/ ani app_packages/: iOS ładuje kod natywny
# wyłącznie z podpisanych frameworków, a te zależności mają być czysto pythonowe.
BINARY_SUFFIXES = (".so", ".dylib", ".pyd", ".dll", ".a", ".o")
SKIP_DIR_NAMES = {"__pycache__"}
SKIP_SUFFIXES = (".pyc", ".pyo")

# Kod aplikacji kopiowany z src/: (katalog źródłowy, czy rekurencyjnie, wykluczenia).
# Bez wtyczki pytest i narzędzia wiersza poleceń (`python -m programista_bridge`): aplikacja
# woła tylko `bridge.call`.
BRIDGE_EXCLUDES = {"pytest_plugin.py", "__main__.py"}


@dataclass(frozen=True)
class CopyItem:
    source: Path
    relative_dest: Path


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _dir_size(path: Path) -> int:
    return sum(p.stat().st_size for p in path.rglob("*") if p.is_file() and not p.is_symlink())


def _mb(size: int) -> str:
    return f"{size / 1_000_000:.1f} MB"


def _skip(path: Path) -> bool:
    return any(part in SKIP_DIR_NAMES for part in path.parts) or path.suffix in SKIP_SUFFIXES


# --- kod aplikacji ----------------------------------------------------------------


def collect_app_sources(repo_root: Path = REPO_ROOT) -> list[CopyItem]:
    """Pliki kodu aplikacji: rdzeń bez GUI i most bez wtyczki pytest."""
    src = repo_root / "src"
    items: list[CopyItem] = []

    tvguide = src / "tvguide_app"
    items.append(CopyItem(tvguide / "__init__.py", Path("tvguide_app/__init__.py")))
    for path in sorted((tvguide / "core").rglob("*")):
        if path.is_file() and not _skip(path.relative_to(src)):
            items.append(CopyItem(path, path.relative_to(src)))

    bridge = src / "programista_bridge"
    for path in sorted(bridge.rglob("*")):
        if path.is_file() and not _skip(path.relative_to(src)) and path.name not in BRIDGE_EXCLUDES:
            items.append(CopyItem(path, path.relative_to(src)))

    # Licencja MIT wymaga dołączenia informacji o autorze do kopii programu.
    items.append(CopyItem(repo_root / "LICENSE", Path("LICENSE-programista.txt")))
    return items


def _find_binaries(root: Path) -> list[str]:
    return sorted(
        str(p.relative_to(root)) for p in root.rglob("*") if p.is_file() and p.suffix in BINARY_SUFFIXES
    )


def _install_packages(target: Path, lock_file: Path) -> None:
    command = [
        sys.executable, "-m", "pip", "install",
        "--target", str(target),
        "--requirement", str(lock_file),
        "--require-hashes",
        "--no-deps",
        "--only-binary=:all:",
        # Znacznik platformy "any" i ABI "none": pip przyjmie wyłącznie koła
        # czysto pythonowe (py3-none-any), nigdy kod natywny dla innej platformy.
        "--platform", "any",
        "--abi", "none",
        "--implementation", "py",
        "--python-version", PYTHON_TAG,
        "--no-compile",
        "--disable-pip-version-check",
        "--no-input",
    ]
    print("$", " ".join(command), flush=True)
    subprocess.run(command, check=True)


def _installed_distributions(app_packages: Path) -> list[dict[str, str]]:
    found: list[dict[str, str]] = []
    for dist_info in sorted(app_packages.glob("*.dist-info")):
        name = version = ""
        metadata = dist_info / "METADATA"
        if metadata.is_file():
            for line in metadata.read_text(encoding="utf-8", errors="replace").splitlines():
                if line.startswith("Name: "):
                    name = line[6:].strip()
                elif line.startswith("Version: "):
                    version = line[9:].strip()
                elif not line.strip():
                    break
        found.append({"name": name, "version": version})
    return found


def assemble(build_dir: Path, *, lock_file: Path = LOCK_FILE, repo_root: Path = REPO_ROOT) -> dict:
    out = build_dir / "python-app"
    if out.exists():
        shutil.rmtree(out)
    app_dir = out / "app"
    packages_dir = out / "app_packages"
    app_dir.mkdir(parents=True)

    items = collect_app_sources(repo_root)
    for item in items:
        dest = app_dir / item.relative_dest
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(item.source, dest)

    with tempfile.TemporaryDirectory(prefix="programista-pip-") as tmp:
        staging = Path(tmp) / "site"
        _install_packages(staging, lock_file)
        # Skrypty konsolowe (np. `normalizer`) są na iOS bezużyteczne.
        shutil.rmtree(staging / "bin", ignore_errors=True)
        for cache in staging.rglob("__pycache__"):
            shutil.rmtree(cache, ignore_errors=True)
        shutil.copytree(staging, packages_dir)

    binaries = _find_binaries(app_dir) + _find_binaries(packages_dir)
    if binaries:
        raise SystemExit(
            "Błąd: w kodzie aplikacji lub zależnościach są pliki binarne, "
            f"a na iOS dozwolone są tylko czysto pythonowe: {binaries}"
        )
    pth_files = sorted(p.name for p in packages_dir.glob("*.pth"))

    manifest = {
        "python": PYTHON_TAG,
        "support_release": SUPPORT_RELEASE,
        "distributions": _installed_distributions(packages_dir),
        "pth_files": pth_files,
        "app_files": len(items),
        "app_bytes": _dir_size(app_dir),
        "app_packages_files": sum(1 for p in packages_dir.rglob("*") if p.is_file()),
        "app_packages_bytes": _dir_size(packages_dir),
    }
    (out / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")

    print(f"Kod aplikacji: {manifest['app_files']} plików, {_mb(manifest['app_bytes'])} -> {app_dir}")
    print(
        f"Zależności: {manifest['app_packages_files']} plików, "
        f"{_mb(manifest['app_packages_bytes'])} -> {packages_dir}"
    )
    for dist in manifest["distributions"]:
        print(f"  - {dist['name']} {dist['version']}")
    if pth_files:
        print(f"  pliki .pth (wymagają site.addsitedir): {pth_files}")
    return manifest


# --- pakiet BeeWare ----------------------------------------------------------------


def _download_support(cache_dir: Path) -> Path:
    cache_dir.mkdir(parents=True, exist_ok=True)
    archive = cache_dir / SUPPORT_ASSET
    if archive.is_file() and _sha256(archive) == SUPPORT_SHA256:
        print(f"Pakiet z cache: {archive}")
        return archive
    partial = archive.with_suffix(".part")
    print(f"Pobieranie {SUPPORT_URL}", flush=True)
    request = urllib.request.Request(SUPPORT_URL, headers={"User-Agent": "programista-ios-build"})
    with urllib.request.urlopen(request, timeout=120) as response, partial.open("wb") as f:  # noqa: S310
        shutil.copyfileobj(response, f, length=1024 * 1024)
    actual = _sha256(partial)
    if actual != SUPPORT_SHA256:
        partial.unlink()
        raise SystemExit(f"Błąd: SHA-256 pakietu {actual} zamiast {SUPPORT_SHA256}.")
    partial.replace(archive)
    return archive


def _member_wanted(name: str) -> bool:
    name = name[2:] if name.startswith("./") else name
    return name == "VERSIONS" or name == "Python.xcframework" or name.startswith("Python.xcframework/")


def extract_support(archive: Path, dest: Path) -> None:
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    with tarfile.open(archive, "r:gz") as tar:
        members = [m for m in tar.getmembers() if _member_wanted(m.name)]
        tar.extractall(dest, members=members, filter="data")


def describe_support(support_dir: Path) -> list[str]:
    """Wypisuje układ pakietu i zwraca listę braków (pusta = wszystko jest)."""
    xcf = support_dir / "Python.xcframework"
    problems: list[str] = []
    versions = support_dir / "VERSIONS"
    if versions.is_file():
        print("--- VERSIONS ---")
        print(versions.read_text(encoding="utf-8").strip())
    else:
        problems.append("brak pliku VERSIONS")

    print(f"--- {xcf.name}: {_mb(_dir_size(xcf))} ---")
    for child in sorted(xcf.iterdir()) if xcf.is_dir() else []:
        print(f"{child.name}{'/' if child.is_dir() else ''}")
    for required in ("Info.plist", "build/utils.sh", f"lib/python{PYTHON_TAG}/os.py"):
        if not (xcf / required).is_file():
            problems.append(f"brak {xcf.name}/{required}")

    templates = sorted(p.name for p in (xcf / "build").glob("*dylib-Info-template.plist"))
    print(f"build/: {sorted(p.name for p in (xcf / 'build').iterdir()) if (xcf / 'build').is_dir() else '-'}")
    if not templates:
        problems.append("brak build/*dylib-Info-template.plist")

    stdlib = xcf / "lib" / f"python{PYTHON_TAG}"
    if stdlib.is_dir():
        print(f"lib/python{PYTHON_TAG} (wspólna biblioteka standardowa): {_mb(_dir_size(stdlib))}")
        big = sorted(
            ((d.name, _dir_size(d)) for d in stdlib.iterdir() if d.is_dir()), key=lambda x: -x[1]
        )[:8]
        print("  największe katalogi: " + ", ".join(f"{n} {_mb(s)}" for n, s in big))

    slices = sorted(p for p in xcf.iterdir() if p.is_dir() and p.name.startswith("ios-")) if xcf.is_dir() else []
    if not any(s.name == "ios-arm64" for s in slices):
        problems.append("brak plastra ios-arm64 (urządzenie)")
    if not any(s.name.startswith("ios-arm64") and s.name.endswith("-simulator") for s in slices):
        problems.append("brak plastra symulatora arm64")
    for slice_dir in slices:
        print(f"plaster {slice_dir.name}: {sorted(p.name for p in slice_dir.iterdir())}")
        framework = slice_dir / "Python.framework"
        if not (framework / "Python").is_file():
            problems.append(f"brak {slice_dir.name}/Python.framework/Python")
        for arch_lib in sorted(slice_dir.glob("lib-*")):
            dynload = arch_lib / f"python{PYTHON_TAG}" / "lib-dynload"
            modules = sorted(p.name for p in dynload.glob("*.so")) if dynload.is_dir() else []
            print(f"  {arch_lib.name}/python{PYTHON_TAG}/lib-dynload: {len(modules)} modułów .so")
            for wanted in ("_ssl", "_sqlite3", "zlib", "pyexpat", "_hashlib"):
                if not any(m.startswith(wanted + ".") for m in modules):
                    problems.append(f"brak modułu {wanted} w {slice_dir.name}/{arch_lib.name}")
        if not (slice_dir / "lib-arm64").is_dir():
            problems.append(f"brak {slice_dir.name}/lib-arm64")
    return problems


def fetch_support(build_dir: Path, cache_dir: Path) -> None:
    archive = _download_support(cache_dir)
    support_dir = build_dir / "support"
    extract_support(archive, support_dir)
    problems = describe_support(support_dir)
    if problems:
        raise SystemExit("Błąd: pakiet BeeWare ma inny układ niż oczekiwany:\n- " + "\n- ".join(problems))
    print(f"Pakiet {SUPPORT_ASSET} gotowy w {support_dir}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=["fetch-support", "assemble", "all"])
    parser.add_argument("--build-dir", type=Path, default=DEFAULT_BUILD_DIR)
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=Path(os.environ.get("PROGRAMISTA_SUPPORT_CACHE", DEFAULT_BUILD_DIR / "cache")),
        help="katalog na pobrane archiwum pakietu (w CI trzymany w actions/cache)",
    )
    args = parser.parse_args(argv)
    if args.command in ("fetch-support", "all"):
        fetch_support(args.build_dir, args.cache_dir)
    if args.command in ("assemble", "all"):
        assemble(args.build_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
