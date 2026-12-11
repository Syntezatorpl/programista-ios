"""Testy mostu `programista_bridge.bridge`: kontrakt odpowiedzi, init, paczki (kroki 2–3).

Bez sieci: zapytania HTTP rdzenia są podstawione, a „paczki dostawców”
to małe archiwa ZIP budowane w katalogu tymczasowym, w tym samym formacie
co wydania `michaldziwisz/programista-providers` (`latest.json` + ZIP z `pack.json`).
Działają na Pythonie 3.12 i 3.13, z `lxml` i bez niego.
"""

from __future__ import annotations

import json
import sys
from datetime import date
from pathlib import Path

import pytest
import requests

from programista_bridge import bridge
from programista_bridge import errors
from programista_bridge.registry import METHODS
from tests_ios.conftest import call_bridge as _call
from tests_ios.conftest import ok as _ok
from tests_ios.fakes import BROKEN_MODULE, FakeRelease
from tvguide_app.core.http import HttpClient
from tvguide_app.core.providers.polskieradio import PR_CHANNELS


# --- kontrakt odpowiedzi --------------------------------------------------------


def test_ping_reports_versions_and_working_modules(clean_bridge):
    result = _ok("ping")
    from tvguide_app import __version__ as core_version

    assert result["bridge_api_version"] == bridge.BRIDGE_API_VERSION
    assert result["core_version"] == core_version
    assert result["python_version"].startswith(f"{sys.version_info.major}.{sys.version_info.minor}")
    assert result["initialized"] is False
    modules = {m["name"]: m for m in result["modules"]}
    assert set(modules) == {"ssl", "hashlib", "sqlite3", "zlib", "xml.etree.ElementTree", "bs4"}
    failed = {name: m["detail"] for name, m in modules.items() if not m["ok"]}
    assert failed == {}
    # Obejście działa bez lxml albo gdy je wymuszono (wariant porównawczy obok lxml).
    from programista_bridge import lxml_shim

    expected_shim = (not result["real_lxml_available"]) or lxml_shim.force_requested()
    assert result["lxml_shim_active"] is expected_shim
    assert result["methods"] == sorted(METHODS)


def test_unknown_method_returns_error_json(clean_bridge):
    response = _call("nie_ma_takiej")
    assert response == {
        "ok": False,
        "error": {"code": "unknown_method", "message": "Nieznana metoda mostu: „nie_ma_takiej”."},
    }


@pytest.mark.parametrize("raw", ["{zly json", "[1, 2]", '"tekst"'])
def test_bad_args_json_returns_error(clean_bridge, raw):
    response = json.loads(bridge.call("ping", raw))
    assert response["ok"] is False
    assert response["error"]["code"] == "bad_args"


def test_empty_args_are_allowed(clean_bridge):
    assert json.loads(bridge.call("ping", ""))["ok"] is True
    assert json.loads(bridge.call("ping", None))["ok"] is True


RUNTIME_METHODS = sorted(name for name, spec in METHODS.items() if spec.needs_runtime)


def test_only_ping_and_init_work_without_runtime():
    assert sorted(name for name, spec in METHODS.items() if not spec.needs_runtime) == ["init", "ping"]


@pytest.mark.parametrize("method", RUNTIME_METHODS)
def test_methods_require_init(clean_bridge, method):
    response = _call(method, {"kind": "radio"})
    assert response["ok"] is False
    assert response["error"]["code"] == "not_initialized"


def test_init_requires_directories(clean_bridge):
    response = _call("init", {"data_dir": "/tmp/x"})
    assert response["ok"] is False
    assert response["error"] == {"code": "bad_args", "message": "Brak argumentu „cache_dir”."}


def test_unknown_kind_is_rejected(initialized):
    response = _call("list_sources", {"kind": "telegazeta"})
    assert response["ok"] is False
    assert response["error"]["code"] == "bad_args"


def test_non_bool_flag_is_rejected(initialized):
    response = _call("list_sources", {"kind": "radio", "force_refresh": "tak"})
    assert response["error"]["code"] == "bad_args"


def test_provider_exception_becomes_provider_error(initialized, monkeypatch):
    def boom(_self, **_kwargs):
        raise ValueError("coś poszło nie tak")

    monkeypatch.setattr(type(bridge._runtime.radio_provider), "list_sources", boom)
    response = _call("list_sources", {"kind": "radio"})
    error = response["error"]
    # Jak panel szczegółów na desktopie: sam tekst wyjątku dostawcy.
    assert error["code"] == "provider"
    assert error["message"] == "coś poszło nie tak"
    assert error["type"] == "ValueError"
    assert "Traceback" in error["details"]


def test_bridge_bug_becomes_internal_error(initialized, monkeypatch):
    from programista_bridge import methods

    def boom(*_args, **_kwargs):
        raise KeyError("brak klucza")

    monkeypatch.setattr(methods, "source_to_json", boom)
    error = _call("list_sources", {"kind": "radio"})["error"]
    assert error["code"] == "internal"
    # Krok 17: bez nazwy klasy i tekstu wyjątku na ekranie; treść techniczna w `details`.
    assert error["message"] == errors.INTERNAL_MESSAGE
    assert error["type"] == "KeyError"
    assert "brak klucza" in error["details"]
    assert "Traceback" in error["details"]


# --- init i dostawcy wbudowani --------------------------------------------------


def test_init_creates_directories_and_reuses_runtime(clean_bridge, app_dirs):
    first = _ok("init", app_dirs)
    assert first["reused"] is False
    paths = first["paths"]
    assert Path(paths["cache_db"]).is_file()
    assert Path(paths["providers_dir"]).is_dir()
    assert Path(paths["log_dir"]) == Path(app_dirs["cache_dir"]) / "logs"

    second = _ok("init", app_dirs)
    assert second["reused"] is True
    assert _ok("ping")["initialized"] is True

    third = _ok("init", {**app_dirs, "reinit": True})
    assert third["reused"] is False


def test_builtin_radio_sources_before_any_update(initialized):
    status = {k["kind"]: k for k in initialized["providers"]["kinds"]}
    assert status["radio"]["source"] == "builtin"
    assert status["radio"]["provider_id"] == "polskieradio"
    result = _ok("list_sources", {"kind": "radio"})
    assert [s["name"] for s in result["sources"]] == PR_CHANNELS
    assert result["count"] == len(PR_CHANNELS) == 6


def test_builtin_radio_days_start_today(initialized):
    result = _ok("list_days", {"kind": "radio"})
    today = date.today().isoformat()
    assert result["today"] == today
    assert result["days"][0] == today
    assert result["count"] == len(result["days"]) == 7  # okno 14 dni wokół dziś, od dziś


def test_logs_are_written_to_log_dir(initialized):
    _ok("ping")
    log_file = Path(initialized["paths"]["log_file"])
    assert log_file.is_file()
    assert "ping: ok" in log_file.read_text(encoding="utf-8")


# --- aktualizacja paczek dostawców ----------------------------------------------


def test_update_providers_downloads_and_loads_packs(initialized, tmp_path, monkeypatch):
    release = FakeRelease(tmp_path / "release")
    release.install(monkeypatch)

    result = _ok("update_providers", {"force_check": True})
    assert {u["kind"] for u in result["updated"]} == {"tv", "radio", "archive"}
    assert result["message"].startswith("Zaktualizowano dostawców:")
    assert result["load_errors"] == {}
    assert len(release.downloads) == 3

    kinds = {k["kind"]: k for k in result["status"]["kinds"]}
    assert kinds["radio"]["source"] == "pack"
    assert kinds["radio"]["active_version"] == "9.9.1"
    assert kinds["radio"]["provider_count"] == 2
    assert kinds["tv_accessibility"]["source"] == "builtin"

    # Paczka rozpakowana w katalogu zapisywalnym aplikacji, a nie w kodzie aplikacji.
    providers_dir = Path(initialized["paths"]["providers_dir"])
    assert (providers_dir / "radio" / "9.9.1" / "pack.json").is_file()

    sources = _ok("list_sources", {"kind": "radio"})
    assert sources["count"] == 8 > 6
    assert sources["sources"][0] == {
        "provider_id": "fake-a", "id": "Stacja A1", "name": "Stacja A1", "is_favorite": False
    }

    days = _ok("list_days", {"kind": "radio"})
    assert days["days"][0] == date.today().isoformat()
    assert days["count"] == 2

    again = _ok("update_providers", {"force_check": True})
    assert again["updated"] == []
    assert again["message"] == "Dostawcy są aktualni."


def test_installed_packs_load_after_restart(initialized, app_dirs, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release").install(monkeypatch)
    _ok("update_providers")
    bridge._reset_for_tests()

    restarted = _ok("init", app_dirs)
    radio = {k["kind"]: k for k in restarted["providers"]["kinds"]}["radio"]
    assert radio["source"] == "pack"
    assert _ok("list_sources", {"kind": "radio"})["count"] == 8


def test_broken_pack_falls_back_to_builtin_and_reports_error(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", radio_module=BROKEN_MODULE).install(monkeypatch)
    result = _ok("update_providers")
    # Krok 17: na ekran komunikat dla użytkownika, surowy tekst — w stanie paczek (diagnostyka).
    assert result["load_errors"]["radio"] == errors.PACK_LOAD_MESSAGE
    radio = {k["kind"]: k for k in result["status"]["kinds"]}["radio"]
    assert radio["source"] == "builtin"
    assert "celowo zepsuta paczka" in radio["load_error"]
    assert _ok("list_sources", {"kind": "radio"})["count"] == 6


def test_update_providers_network_error(initialized, monkeypatch):
    def offline(self, url, **kwargs):  # noqa: ARG001
        raise requests.ConnectionError("brak połączenia")

    monkeypatch.setattr(HttpClient, "get_text", offline)
    response = _call("update_providers")
    assert response["ok"] is False
    assert response["error"]["code"] == "network"
    assert response["error"]["message"] == errors.NETWORK_CONNECTION_MESSAGE
    assert "brak połączenia" in response["error"]["details"]


def test_corrupted_download_is_rejected(initialized, tmp_path, monkeypatch):
    release = FakeRelease(tmp_path / "release")
    release.latest_json = release.latest_json.replace('"sha256": "', '"sha256": "00', 1)
    release.install(monkeypatch)
    response = _call("update_providers")
    assert response["ok"] is False
    assert response["error"]["code"] == "provider_pack"
    assert response["error"]["message"] == errors.PACK_DAMAGED_MESSAGE
    assert "SHA256" in response["error"]["details"]


# --- testy własne ---------------------------------------------------------------


def test_selftest_cache_roundtrip(initialized):
    result = _ok("selftest_cache")
    assert result["json_roundtrip"] is True
    assert result["compressed_roundtrip"] is True
    assert result["size_bytes"] > 0
    assert result["path"] == initialized["paths"]["cache_db"]


def test_selftest_https_rejects_plain_http(initialized):
    response = _call("selftest_https", {"url": "http://example.com/"})
    assert response["error"]["code"] == "bad_args"


def test_selftest_https_reports_both_clients(initialized, monkeypatch):
    import urllib.request

    class FakeResponse:
        status = 200

        def __enter__(self):
            return self

        def __exit__(self, *exc):
            return False

        def read(self):
            return b'{"schema": 1}'

    monkeypatch.setattr(HttpClient, "get_text", lambda self, url, **kw: '{"schema": 1}')
    monkeypatch.setattr(urllib.request, "urlopen", lambda request, timeout: FakeResponse())
    result = _ok("selftest_https")
    assert result["url"] == bridge.DEFAULT_HTTPS_URL
    assert result["requests"]["ok"] is True
    assert result["urllib"] == {**result["urllib"], "ok": True, "status": 200, "bytes": 13}


# --- certyfikaty ----------------------------------------------------------------


def test_configure_ssl_ca_keeps_existing_env(monkeypatch):
    monkeypatch.setenv("SSL_CERT_FILE", "/jakis/plik.pem")
    assert bridge.configure_ssl_ca() == "/jakis/plik.pem"


@pytest.mark.skipif(sys.platform == "win32", reason="na Windows ssl korzysta z magazynu systemu")
def test_configure_ssl_ca_uses_certifi_without_system_store(monkeypatch):
    import ssl

    import certifi

    class NoDefaults:
        cafile = None
        capath = None

    # setenv zapamiętuje stan początkowy, więc po teście zmienna wraca do niego,
    # także gdy configure_ssl_ca ustawi ją bezpośrednio w os.environ.
    monkeypatch.setenv("SSL_CERT_FILE", "tymczasowo")
    monkeypatch.delenv("SSL_CERT_FILE")
    monkeypatch.setattr(ssl, "get_default_verify_paths", lambda: NoDefaults())
    monkeypatch.setattr(bridge, "_ssl_cert_file_configured", None)
    assert bridge.configure_ssl_ca() == certifi.where()
    import os

    assert os.environ["SSL_CERT_FILE"] == certifi.where()


class _ExistingDefaults:
    """Domyślne ścieżki OpenSSL, które istnieją (jak na symulatorze, który widzi dysk Maca)."""

    def __init__(self, cafile):
        self.cafile = str(cafile)
        self.capath = None


def test_configure_ssl_ca_always_uses_certifi_on_ios(monkeypatch, tmp_path):
    import os
    import ssl

    import certifi

    cafile = tmp_path / "cert.pem"
    cafile.write_text("istnieje")
    monkeypatch.setenv("SSL_CERT_FILE", "tymczasowo")
    monkeypatch.delenv("SSL_CERT_FILE")
    monkeypatch.setattr(ssl, "get_default_verify_paths", lambda: _ExistingDefaults(cafile))
    monkeypatch.setattr(bridge, "_ssl_cert_file_configured", None)
    monkeypatch.setattr(sys, "platform", "ios")
    assert bridge.configure_ssl_ca() == certifi.where()
    assert os.environ["SSL_CERT_FILE"] == certifi.where()


def test_configure_ssl_ca_keeps_existing_store_outside_ios(monkeypatch, tmp_path):
    import os
    import ssl

    cafile = tmp_path / "cert.pem"
    cafile.write_text("istnieje")
    monkeypatch.setenv("SSL_CERT_FILE", "tymczasowo")
    monkeypatch.delenv("SSL_CERT_FILE")
    monkeypatch.setattr(ssl, "get_default_verify_paths", lambda: _ExistingDefaults(cafile))
    monkeypatch.setattr(bridge, "_ssl_cert_file_configured", None)
    monkeypatch.setattr(sys, "platform", "linux")
    assert bridge.configure_ssl_ca() is None
    assert "SSL_CERT_FILE" not in os.environ
