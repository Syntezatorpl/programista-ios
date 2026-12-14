"""„Wydanie” paczek dostawców w formacie `michaldziwisz/programista-providers`.

`FakeRelease` buduje w katalogu tymczasowym paczki ZIP (`latest.json` + ZIP z `pack.json`).
Kod sztucznych dostawców to zwykłe pliki w katalogu `packs/`: każdy trafia do paczki jako
`entry.py` (punkt wejścia `get_providers`). Stałe `*_MODULE` to ich treść — `FakeRelease`
przyjmuje treść modułu, więc test albo generator przykładów może ją przed zbudowaniem
paczki zmienić.
"""

from __future__ import annotations

import hashlib
import json
import shutil
import zipfile
from pathlib import Path

import pytest
import requests

from tests_ios.fakes.web import FakeWeb
from tvguide_app.core.http import HttpClient
from tvguide_app.core.provider_packs.updater import ProviderPackUpdater

PACKS_DIR = Path(__file__).resolve().parent / "packs"
FAKE_PACKAGES = ("fakepack_tv", "fakepack_radio", "fakepack_archive", "fakepack_a11y")


def pack_source(name: str) -> str:
    """Treść pliku `packs/<name>.py`."""
    return (PACKS_DIR / f"{name}.py").read_text(encoding="utf-8")


RADIO_MODULE = pack_source("radio")
RADIO_DAYS_MODULE = pack_source("radio_days")
RADIO_PAST_ONLY_MODULE = pack_source("radio_past_only")
TV_MODULE = pack_source("tv")
TV_A11Y_ITEMS_MODULE = pack_source("tv_a11y_items")
ARCHIVE_MODULE = pack_source("archive")
A11Y_MODULE = pack_source("a11y")
BROKEN_MODULE = pack_source("broken")


def _build_pack(root: Path, kind: str, version: str, package: str, module_source: str) -> Path:
    pack_dir = root / f"{kind}-src" / f"{package}-{version}"
    (pack_dir / package).mkdir(parents=True)
    (pack_dir / package / "__init__.py").write_text("", encoding="utf-8")
    (pack_dir / package / "entry.py").write_text(module_source, encoding="utf-8")
    manifest = {
        "schema": 1,
        "kind": kind,
        "version": version,
        "package": package,
        "entrypoint": f"{package}.entry:get_providers",
        "provider_api_version": 1,
        "min_app_version": "0.1.0",
    }
    (pack_dir / "pack.json").write_text(json.dumps(manifest), encoding="utf-8")
    zip_path = root / f"{kind}_providers.zip"
    with zipfile.ZipFile(zip_path, "w") as zf:
        for file in sorted(pack_dir.rglob("*")):
            zf.write(file, file.relative_to(pack_dir.parent))
    return zip_path


class FakeRelease:
    """Lokalne „wydanie” paczek dostawców podstawione pod HttpClient i ProviderPackUpdater."""

    def __init__(
        self,
        root: Path,
        *,
        radio_module: str = RADIO_MODULE,
        tv_module: str = TV_MODULE,
        a11y_module: str | None = None,
        archive_module: str = ARCHIVE_MODULE,
        version: str = "9.9.1",
    ) -> None:
        self.root = root
        self.downloads: list[str] = []
        root.mkdir(parents=True, exist_ok=True)
        assets = {
            "tv": _build_pack(root, "tv", version, "fakepack_tv", tv_module),
            "radio": _build_pack(root, "radio", version, "fakepack_radio", radio_module),
            "archive": _build_pack(root, "archive", version, "fakepack_archive", archive_module),
        }
        if a11y_module is not None:
            assets["tv_accessibility"] = _build_pack(
                root, "tv_accessibility", version, "fakepack_a11y", a11y_module
            )
        packs = {
            kind: {
                "version": version,
                "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                "asset": path.name,
            }
            for kind, path in assets.items()
        }
        self.latest_json = json.dumps({"schema": 1, "provider_api_version": 1, "packs": packs})

    def install(self, monkeypatch: pytest.MonkeyPatch, web: FakeWeb | None = None) -> None:
        """Bez `web`: podstawia `HttpClient.get_text` (tylko `latest.json`, reszta to brak sieci).

        Z `web`: `latest.json` jest trasą w `FakeWeb`, a pozostałe zapytania obsługuje `web`.
        """
        release = self

        def fake_download(self, url, dest):  # noqa: ARG001
            release.downloads.append(url)
            shutil.copyfile(release.root / url.rsplit("/", 1)[-1], dest)

        monkeypatch.setattr(ProviderPackUpdater, "_download", fake_download)
        if web is not None:
            web.route(
                "https://github.com/michaldziwisz/programista-providers/releases/latest/download/latest.json",
                lambda _url, _data: release.latest_json,
            )
            return

        def fake_get_text(self, url, **kwargs):  # noqa: ARG001 - sygnatura jak w rdzeniu
            if url.endswith("/latest.json"):
                return release.latest_json
            raise requests.ConnectionError(f"brak sieci w testach: {url}")

        monkeypatch.setattr(HttpClient, "get_text", fake_get_text)
