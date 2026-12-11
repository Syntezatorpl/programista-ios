"""Pobiera paczki dostawców do wariantu „paczki wbudowane” (PLAN.md, 6.3; krok 6).

Używa aktualizatora z rdzenia autora (`ProviderPackUpdater`, bez zmian): pobiera
`latest.json` z wydań `michaldziwisz/programista-providers`, każde archiwum ZIP,
sprawdza SHA-256 i rozpakowuje do układu `PackStore` (`<rodzaj>/<wersja>/`,
`active.json`). Na koniec zapisuje `bundled.json` (wersje i sumy) i sprawdza, że
paczki ładują się w rdzeniu (`PackLoader`), że są czysto pythonowe i nie mają
`__pycache__`.

Wynik (domyślnie `ios/build/provider-packs/`) kopiuje do aplikacji krok budowania
`ios/scripts/install-python-in-app.sh`, gdy `PROGRAMISTA_PROVIDER_PACKS=bundled`.
Katalog `ios/build/` nie trafia do repozytorium: paczek autora nie commitujemy
(brak licencji w `programista-providers`; wbudowanie w aplikację rozdawaną innym
wymaga zgody autora, PLAN.md, 6.4).

Użycie (z katalogu głównego repozytorium):
    uv run --no-project --python 3.13 --with-requirements ios/python/requirements-runtime.txt \
        python ios/python/fetch_provider_packs.py --out ios/build/provider-packs
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = REPO_ROOT / "ios" / "build" / "provider-packs"
MANIFEST_NAME = "bundled.json"
BINARY_SUFFIXES = (".so", ".dylib", ".pyd", ".dll", ".a", ".o")
KINDS = ("tv", "tv_accessibility", "radio", "archive")


def _import_core() -> None:
    src = str(REPO_ROOT / "src")
    if src not in sys.path:
        sys.path.insert(0, src)


def fetch(out: Path, *, base_url: str | None = None) -> dict:
    _import_core()
    from tvguide_app.core.cache import SqliteCache
    from tvguide_app.core.http import HttpClient
    from tvguide_app.core.provider_packs.loader import PackStore
    from tvguide_app.core.provider_packs.updater import ProviderPackUpdater

    from programista_bridge.runtime import PROVIDERS_BASE_URL

    url = base_url or PROVIDERS_BASE_URL
    with tempfile.TemporaryDirectory(prefix="programista-packs-") as tmp:
        tmp_dir = Path(tmp)
        staging = tmp_dir / "store"
        cache = SqliteCache(tmp_dir / "cache.sqlite3")
        try:
            http = HttpClient(cache, user_agent="programista-ios-build (+bundled-packs)")
            store = PackStore(staging)
            updater = ProviderPackUpdater(http, store, base_url=url)
            latest = updater.fetch_latest(force=True)
            result = updater.update_if_needed(force_check=True)
            print(result.message)
        finally:
            cache.close()

        active = store.active_versions()
        packs = {}
        for kind, info in latest.packs.items():
            if active.get(kind) != info.version:
                raise SystemExit(f"Błąd: paczka {kind} {info.version} nie została zainstalowana.")
            packs[kind] = {"version": info.version, "sha256": info.sha256}

        # Kopie zapasowe aktualizatora (`.bak-…`) i katalogi tymczasowe nie są potrzebne.
        for path in sorted(staging.rglob("*")):
            if path.is_dir() and (".bak-" in path.name or path.name.startswith(".tmp-")):
                shutil.rmtree(path, ignore_errors=True)
        for cache_dir in list(staging.rglob("__pycache__")):
            shutil.rmtree(cache_dir, ignore_errors=True)

        binaries = sorted(str(p.relative_to(staging)) for p in staging.rglob("*") if p.suffix in BINARY_SUFFIXES)
        if binaries:
            raise SystemExit(f"Błąd: w paczkach są pliki binarne (na iOS niedozwolone): {binaries}")

        manifest = {
            "format": 1,
            "source": url,
            "provider_api_version": latest.provider_api_version,
            "fetched_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "packs": packs,
        }
        (staging / MANIFEST_NAME).write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8"
        )
        if out.exists():
            shutil.rmtree(out)
        out.parent.mkdir(parents=True, exist_ok=True)
        shutil.copytree(staging, out)

    files = sum(1 for p in out.rglob("*") if p.is_file())
    size = sum(p.stat().st_size for p in out.rglob("*") if p.is_file())
    versions = ", ".join(f"{kind}={info['version']}" for kind, info in sorted(packs.items()))
    print(f"Paczki wbudowane: {versions}")
    print(f"{files} plików, {size / 1024:.0f} KiB -> {out}")
    return manifest


def verify(out: Path) -> list[str]:
    """Ładuje paczki z katalogu przez `PackLoader` rdzenia (bez sieci). Zwraca błędy."""
    _import_core()
    from tvguide_app.core.cache import SqliteCache
    from tvguide_app.core.http import HttpClient
    from tvguide_app.core.provider_packs.loader import PackLoader, PackStore

    from tvguide_app import __version__ as CORE_VERSION  # jak `Runtime` mostu

    problems: list[str] = []
    manifest = json.loads((out / MANIFEST_NAME).read_text(encoding="utf-8"))
    with tempfile.TemporaryDirectory(prefix="programista-packs-verify-") as tmp:
        store_dir = Path(tmp) / "providers"
        shutil.copytree(out, store_dir)
        cache = SqliteCache(Path(tmp) / "cache.sqlite3")
        http = HttpClient(cache, user_agent="programista-ios-build (+bundled-packs)")
        loader = PackLoader(PackStore(store_dir), app_version=CORE_VERSION)
        for kind in sorted(manifest["packs"]):
            try:
                loaded = loader.load_kind(kind, http)
            except Exception as error:  # noqa: BLE001
                problems.append(f"{kind}: {type(error).__name__}: {error}")
                continue
            if loaded is None or not loaded.providers:
                problems.append(f"{kind}: paczka nie dała dostawców")
                continue
            print(f"  {kind} {loaded.version}: {len(loaded.providers)} dostawców")
        cache.close()
    for cache_dir in out.rglob("__pycache__"):
        shutil.rmtree(cache_dir, ignore_errors=True)
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--base-url", default=None, help="inne źródło paczek (testy)")
    parser.add_argument("--verify-only", action="store_true", help="tylko sprawdź istniejący katalog")
    args = parser.parse_args(argv)
    if not args.verify_only:
        fetch(args.out, base_url=args.base_url)
    problems = verify(args.out)
    if problems:
        print("Błędy ładowania paczek:\n- " + "\n- ".join(problems), file=sys.stderr)
        return 1
    print("Paczki wbudowane ładują się w rdzeniu: OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
