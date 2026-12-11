"""Utrzymanie w moście: cache, porządki przy starcie, logi, User-Agent, dostawcy (krok 3)."""

from __future__ import annotations

import logging
import sqlite3
import threading
import time
from datetime import date
from pathlib import Path

from programista_bridge import bridge, runtime
from tests_ios.conftest import ok
from tests_ios.fakes import TELEMAN, FakeRelease, teleman_station_html
from tvguide_app.core.cache import SqliteCache
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.search_index import SearchIndex

TODAY = date.today().isoformat()
TVP1 = {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"}


def route_tvp1(web) -> None:
    web.route(
        f"{TELEMAN}/program-tv/stacje/TVP-1?date={TODAY}",
        teleman_station_html([("21:00", "Sprawa dla reportera", "/tv/Sprawa-1", None)]),
    )


# --- clear_cache ----------------------------------------------------------------


def test_clear_cache_clears_http_and_schedule_cache_and_search_index(initialized, web):
    route_tvp1(web)
    args = {"kind": "tv", "source": TVP1, "day": TODAY}
    ok("get_schedule", args)
    ok("get_schedule", args)
    assert web.count("stacje/TVP-1") == 1
    assert bridge._runtime.search_index.search("sprawa", kinds={"tv"})

    assert ok("clear_cache") == {"message": "Wyczyszczono cache."}
    assert bridge._runtime.search_index.search("sprawa", kinds={"tv"}) == []
    ok("get_schedule", args)
    assert web.count("stacje/TVP-1") == 2


def test_clear_cache_keeps_favorites_settings_and_packs(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release").install(monkeypatch)
    ok("update_providers")
    ok("favorite_add", {"kind": "tv", "source": TVP1})
    ok("set_settings", {"search_kind_filters": {"archive": False}})
    ok("clear_cache")
    assert ok("favorites_list")["count"] == 1
    assert ok("get_settings")["search_kind_filters"]["archive"] is False
    radio = {k["kind"]: k for k in ok("providers_status")["kinds"]}["radio"]
    assert (radio["source"], radio["active_version"]) == ("pack", "9.9.1")


# --- porządki przy starcie ------------------------------------------------------


def test_init_prunes_expired_cache_and_old_search_items(clean_bridge, app_dirs):
    cache_dir = Path(app_dirs["cache_dir"])
    cache = SqliteCache(cache_dir / "cache.sqlite3")
    cache.set_text("przeterminowany", "x", ttl_seconds=-60)
    cache.set_text("aktualny", "y", ttl_seconds=3600)
    cache.close()

    index = SearchIndex(cache_dir / "search.sqlite3")
    source = Source(ProviderId("teleman"), SourceId("TVP-1"), "TVP 1")
    item = ScheduleItem(ProviderId("teleman"), source, date.today(), None, None, "Stary", None, None, None)
    index.add_items("tv", [item, ScheduleItem(**{**item.__dict__, "title": "Nowy"})])
    index.close()
    with sqlite3.connect(cache_dir / "search.sqlite3") as conn:
        conn.execute("UPDATE search_items SET indexed_at = 0 WHERE title = 'Stary'")

    result = ok("init", app_dirs)
    assert result["pruned"] == {"cache_entries": 1, "search_items": 1}
    assert bridge._runtime.cache.get_text("aktualny") == "y"
    assert [r.title for r in bridge._runtime.search_index.search("o", kinds={"tv"})] == ["Nowy"]


# --- logi -----------------------------------------------------------------------


def test_log_file_per_run_with_bridge_and_package_messages(initialized):
    log_file = Path(initialized["paths"]["log_file"])
    assert log_file.parent == Path(initialized["paths"]["log_dir"])
    assert log_file.name.startswith("programista-") and log_file.suffix == ".log"
    ok("ping")
    logging.getLogger("programista_providers_radio.radiotest").warning("ostrzeżenie paczki")
    logging.getLogger("programista_providers_radio.radiotest").info("szczegół paczki")
    text = log_file.read_text(encoding="utf-8")
    assert "init: Python" in text
    assert "ping: ok" in text
    assert "ostrzeżenie paczki" in text  # ostrzeżenia rdzenia i paczek idą do tego samego pliku
    assert "szczegół paczki" not in text  # poziom INFO tylko dla komunikatów mostu


def test_log_path_lists_files(initialized):
    result = ok("log_path")
    assert result["log_file"] == initialized["paths"]["log_file"]
    assert result["log_dir"] == initialized["paths"]["log_dir"]
    assert result["keep_files"] == runtime.LOG_KEEP_FILES == 5
    assert [f["path"] for f in result["files"]] == [result["log_file"]]
    assert result["files"][0]["size_bytes"] > 0


def test_old_log_files_are_limited(clean_bridge, app_dirs):
    log_dir = Path(app_dirs["cache_dir"]) / "logs"
    log_dir.mkdir(parents=True)
    old = [f"programista-2026010{d}-120000.log" for d in range(1, 8)]
    for name in old:
        (log_dir / name).write_text("stary log", encoding="utf-8")
    (log_dir / "programista-20260101-120000.log.1").write_text("rotacja", encoding="utf-8")
    (log_dir / "inny-plik.txt").write_text("nie log mostu", encoding="utf-8")

    result = ok("init", app_dirs)
    current = Path(result["paths"]["log_file"])
    names = sorted(p.name for p in log_dir.iterdir())
    # Zostaje 5 uruchomień: bieżące i 4 najnowsze stare; cudze pliki zostają.
    assert names == sorted([current.name, *old[-4:], "inny-plik.txt"])


def test_current_log_survives_many_runs_in_one_second(clean_bridge, app_dirs):
    files = []
    for _ in range(12):
        files.append(Path(ok("init", {**app_dirs, "reinit": True})["paths"]["log_file"]))
    log_dir = files[-1].parent
    remaining = runtime.list_log_files(log_dir)
    assert files[-1] in remaining
    assert len(remaining) == runtime.LOG_KEEP_FILES
    assert remaining == files[-5:][::-1]


# --- User-Agent -----------------------------------------------------------------


def test_requests_use_ios_user_agent(initialized, web):
    route_tvp1(web)
    ok("get_schedule", {"kind": "tv", "source": TVP1, "day": TODAY})
    assert initialized["user_agent"] == "programista-ios/0.0.1-test (+ios)"
    assert {r.user_agent for r in web.requests} == {"programista-ios/0.0.1-test (+ios)"}
    assert ok("providers_status")["user_agent"] == "programista-ios/0.0.1-test (+ios)"


def test_new_app_version_reinitializes_user_agent(clean_bridge, app_dirs):
    ok("init", app_dirs)
    result = ok("init", {**app_dirs, "app_version": "0.0.2"})
    assert result["reused"] is False
    assert result["user_agent"] == "programista-ios/0.0.2 (+ios)"


# --- init i stan dostawców -------------------------------------------------------


def test_init_reports_kinds_and_contract_version(initialized):
    assert initialized["bridge_api_version"] == bridge.BRIDGE_API_VERSION == 6
    kinds = {k["kind"]: k for k in initialized["kinds"]}
    assert list(kinds) == ["tv", "tv_accessibility", "radio", "favorites"]
    assert kinds["tv"] == {
        "kind": "tv", "label": "Telewizja", "supported": True, "favorites": True, "days_from_today": False,
        "a11y_index": False,
    }
    assert kinds["radio"]["days_from_today"] is True
    assert kinds["tv_accessibility"]["supported"] is True
    assert kinds["tv_accessibility"]["a11y_index"] is True
    assert kinds["tv_accessibility"]["favorites"] is False
    assert kinds["favorites"]["favorites"] is False
    assert set(initialized["paths"]) >= {
        "data_dir", "cache_dir", "log_dir", "cache_db", "search_db", "providers_dir",
        "favorites_file", "settings_file", "log_file",
    }
    assert all(isinstance(v, str) for v in initialized["paths"].values())


def test_providers_status_lists_builtin_providers(initialized):
    kinds = {k["kind"]: k for k in ok("providers_status")["kinds"]}
    assert kinds["tv"]["providers"] == [{"provider_id": "teleman", "display_name": "Telewizja"}]
    assert kinds["radio"]["providers"] == [{"provider_id": "polskieradio", "display_name": "Radio"}]
    assert kinds["tv_accessibility"]["providers"] == [{"provider_id": "empty", "display_name": "Brak dostawców"}]
    assert kinds["archive"]["providers"][0]["provider_id"] == "fandom-archive"
    assert all(k["source"] == "builtin" and k["active_version"] is None for k in kinds.values())


def test_providers_status_after_update_lists_pack_providers(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release").install(monkeypatch)
    result = ok("update_providers")
    assert result["changed"] is True
    radio = {k["kind"]: k for k in result["status"]["kinds"]}["radio"]
    assert radio["providers"] == [
        {"provider_id": "fake-a", "display_name": "Radio testowe"},
        {"provider_id": "fake-b", "display_name": "Radio testowe"},
    ]
    assert ok("update_providers")["changed"] is False


def test_parallel_updates_are_serialized(initialized, tmp_path, monkeypatch):
    release = FakeRelease(tmp_path / "release")
    release.install(monkeypatch)
    from tvguide_app.core.provider_packs.updater import ProviderPackUpdater

    slow_download = ProviderPackUpdater._download

    def slower(self, url, dest):
        time.sleep(0.05)  # okno, w którym dwie aktualizacje bez blokady pobrałyby to samo
        slow_download(self, url, dest)

    monkeypatch.setattr(ProviderPackUpdater, "_download", slower)
    results: list[dict] = []
    threads = [threading.Thread(target=lambda: results.append(ok("update_providers"))) for _ in range(2)]
    for t in threads:
        t.start()
    for t in threads:
        t.join(timeout=30)
    assert len(release.downloads) == 3
    assert sorted(r["changed"] for r in results) == [False, True]

