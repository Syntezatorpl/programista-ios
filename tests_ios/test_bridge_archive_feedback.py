"""Archiwum, lokalny indeks wyszukiwania, diagnostyka i zgłoszenia (krok 4).

Wzory: `ArchiveTab` i `_format_archive_item_details` w `gui/schedule_tabs.py`,
dopisywanie ramówek do `SearchIndex` w zakładkach, `gui/feedback_dialog.py`.
"""

from __future__ import annotations

import json
import sys
from datetime import date, time, timedelta

import pytest

from programista_bridge import bridge
from programista_bridge.archive import archive_title, format_archive_item_details
from programista_bridge.runtime import current_log_file
from tests_ios.conftest import error, ok
from tests_ios.fakes import A11Y_MODULE, RADIO_DAYS_MODULE, TELEMAN, FakeRelease, teleman_station_html
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId

TVP1 = {"provider_id": "fake-archive", "id": "TVP 1", "name": "TVP 1"}


@pytest.fixture
def archive_pack(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", radio_module=RADIO_DAYS_MODULE, a11y_module=A11Y_MODULE).install(monkeypatch)
    ok("update_providers")
    mod = sys.modules["fakepack_archive.entry"]
    for key in mod.CALLS:
        mod.CALLS[key] = 0
    return mod


# --- archiwum -------------------------------------------------------------------


def test_archive_years_newest_first_with_month_names(archive_pack):
    result = ok("archive_years")
    assert result["years"] == [1996, 1995]
    assert result["count"] == 2
    assert result["months"][0] == {"month": 1, "name": "Styczeń"}
    assert [m["name"] for m in result["months"]][-3:] == ["Październik", "Listopad", "Grudzień"]


def test_builtin_archive_years_without_network(initialized, web):
    years = ok("archive_years")["years"]
    assert years[0] == date.today().year
    assert years == sorted(years, reverse=True)
    assert web.requests == []


def test_archive_days_and_sources(archive_pack):
    days = ok("archive_days_in_month", {"year": 1995, "month": 3})
    assert days == {"year": 1995, "month": 3, "month_name": "Marzec", "count": 2, "days": ["1995-03-01", "1995-03-02"]}
    assert ok("archive_days_in_month", {"year": 1995, "month": 4})["days"] == []
    sources = ok("archive_sources_for_day", {"day": "1995-03-01"})
    assert sources["sources"] == [TVP1, {"provider_id": "fake-archive", "id": "TVP 2", "name": "TVP 2"}]


@pytest.mark.parametrize(
    "args", [{"year": 1995}, {"year": 1995, "month": 13}, {"year": "1995", "month": 3}, {"year": 1995, "month": True}]
)
def test_archive_days_bad_args(archive_pack, args):
    assert error("archive_days_in_month", args)["code"] == "bad_args"


def test_archive_provider_error(archive_pack):
    err = error("archive_sources_for_day", {"day": "1990-01-01"})
    assert err["code"] == "provider"
    assert err["message"] == "Nie znaleziono strony dnia w archiwum."


def test_archive_schedule_titles_details_and_cache(archive_pack):
    args = {"source": TVP1, "day": "1995-03-01"}
    result = ok("archive_schedule", args)
    assert result["source"] == TVP1 and result["count"] == 5
    rows = [(i["start"], i["display_title"], i["details_text"]) for i in result["items"]]
    assert rows == [
        ("16:00", "Teleranek — program dla dzieci", "16:00\nTeleranek — program dla dzieci"),
        ("19:30", "Dziennik Telewizyjny", "19:30\nDziennik Telewizyjny\nWydanie główne."),
        ("20:00", "Teatr Telewizji — spektakl", "20:00\nTeatr Telewizji — spektakl\nNa podstawie powieści."),
        (None, "Zakończenie programu", "Zakończenie programu"),
        (None, "", "Brak szczegółów."),
    ]
    ok("archive_schedule", args)
    assert archive_pack.CALLS["get_schedule"] == 1  # cache ramówek archiwum (365 dni)
    ok("archive_schedule", {**args, "force_refresh": True})
    assert archive_pack.CALLS["get_schedule"] == 2
    found = bridge._runtime.search_index.search("teleranek", kinds={"archive"})
    assert [(r.source_name, r.day.isoformat(), r.start) for r in found] == [("TVP 1", "1995-03-01", "16:00")]


def test_format_archive_item_details_rules():
    src = Source(ProviderId("a"), SourceId("s"), "S")

    def item(start, title, subtitle, summary):
        return ScheduleItem(ProviderId("a"), src, date(1995, 3, 1), start, None, title, subtitle, None, summary)

    # Skrót równy podtytułowi (także po obcięciu spacji) nie jest powtarzany.
    assert format_archive_item_details(item(None, "Film", "komedia", "  komedia ")) == "Film — komedia"
    assert format_archive_item_details(item(time(7, 5), "", None, "Opis.")) == "07:05\nOpis."
    assert format_archive_item_details(item(None, "", None, "   ")) == "Brak szczegółów."
    assert archive_title(item(None, "Film", None, None)) == "Film"


# --- lokalny indeks wyszukiwania ------------------------------------------------


def indexed(kind: str) -> list[str]:
    rows = bridge._runtime.search_index._conn.execute(  # noqa: SLF001 - tylko odczyt w teście
        "SELECT title FROM search_items WHERE kind = ? ORDER BY title", (kind,)
    ).fetchall()
    return [r[0] for r in rows]


def test_viewed_schedules_feed_local_index_except_favorites(archive_pack, web):
    radio = ok("list_sources", {"kind": "radio"})["sources"]
    alfa = next(s for s in radio if s["name"] == "Alfa")
    today = date.today().isoformat()
    ok("get_schedule", {"kind": "radio", "source": alfa, "day": today})
    assert indexed("radio") == ["Muzyka nocą", "Poranek w Alfa"]
    ok("get_schedule", {"kind": "tv_accessibility", "source": {"provider_id": "tvp", "id": "tvp1", "name": "TVP 1"}, "day": today})
    assert indexed("tv_accessibility") == ["Wiadomości"]  # bez udogodnień nie trafia (rdzeń)
    ok("archive_schedule", {"source": TVP1, "day": "1995-03-01"})
    assert "Teleranek" in indexed("archive")
    # Ulubione: ramówka przez dostawcę ulubionych nie trafia do indeksu.
    ok("clear_cache")
    ok("favorite_add", {"kind": "radio", "source": alfa})
    fav = ok("list_sources", {"kind": "favorites"})["sources"][0]
    ok("get_schedule", {"kind": "favorites", "source": fav, "day": today})
    assert indexed("radio") == [] and indexed("tv") == []


def test_index_error_does_not_break_schedule(initialized, web, monkeypatch):
    def broken(kind, items):  # noqa: ARG001
        raise RuntimeError("dysk pełny")

    monkeypatch.setattr(bridge._runtime.search_index, "add_items", broken)
    source = {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"}
    day = date.today().isoformat()
    web.route(f"{TELEMAN}/program-tv/stacje/TVP-1?date={day}", teleman_station_html([("06:00", "Kawa", "/tv/K-1", None)]))
    assert ok("get_schedule", {"kind": "tv", "source": source, "day": day})["count"] == 1
    assert ok("category_schedule", {"category_id": "x", "source": source, "day": day})["count"] == 1


# --- diagnostyka i zgłoszenia ---------------------------------------------------


def test_diagnostics_has_versions_and_no_personal_data(initialized, app_dirs, web):
    ok("favorite_add", {"kind": "tv", "source": {"provider_id": "teleman", "id": "Tajna-Stacja", "name": "Moja tajna stacja"}})
    bridge._runtime.settings_store.set_hub_api_key("tajny-klucz-123")
    install_id = bridge._runtime.settings_store.get_or_create_hub_install_id()
    result = ok("diagnostics")
    assert result["app"]["version"] == "0.0.1-test"
    assert result["app"]["user_agent"] == "programista-ios/0.0.1-test (+ios)"
    assert result["app"]["bridge_api_version"] == 6
    assert result["app"]["core_version"]
    assert {p["kind"] for p in result["providers"]} == {"tv", "tv_accessibility", "radio", "archive"}
    assert result["settings"]["favorites_count"] == 1
    assert result["settings"]["search_server_registered"] is True
    assert set(result["os"]) >= {"system", "release", "machine"}
    text = json.dumps(result, ensure_ascii=False)
    for secret in ("tajny-klucz-123", install_id, "Moja tajna stacja", "Tajna-Stacja", app_dirs["data_dir"], app_dirs["cache_dir"]):
        assert secret not in text
    assert "executable" not in text
    assert web.requests == []


def test_feedback_validation_like_desktop(initialized):
    err = error("feedback_prepare", {"title": " ", "description": ""})
    assert (err["code"], err["message"]) == ("invalid_input", "Tytuł jest wymagany.")
    err = error("feedback_prepare", {"title": "Coś", "description": "  "})
    assert (err["code"], err["message"]) == ("invalid_input", "Opis jest wymagany.")
    assert error("feedback_prepare", {"kind": "pochwała", "title": "a", "description": "b"})["code"] == "bad_args"
    assert error("feedback_prepare", {"title": "a", "description": "b", "log_file": "C:/Windows/win.ini"})["code"] == "bad_args"


def test_feedback_with_log_writes_files_and_sends_nothing(initialized, web):
    result = ok(
        "feedback_prepare",
        {"kind": "bug", "title": "Brak ramówki", "description": "Radio nie ładuje dni.", "email": "ja@example.com"},
    )
    assert result["kind_label"] == "Błąd"
    assert result["subject"] == "Programista iOS: błąd — Brak ramówki"
    text = result["text"]
    assert text.startswith("Kategoria: Błąd\nTytuł: Brak ramówki\n\nOpis:\nRadio nie ładuje dni.\n\nE-mail: ja@example.com\n")
    assert "Aplikacja: Programista iOS 0.0.1-test" in text
    report = result["report_file"]
    with open(report, encoding="utf-8") as f:
        assert f.read() == text
    log = result["log"]
    assert log["source_name"] == current_log_file().name  # domyślnie log tego uruchomienia
    assert log["truncated"] is False and log["bytes"] == log["original_bytes"] > 0
    assert result["attachments"] == [report, log["path"]]
    with open(log["path"], encoding="utf-8") as f:
        assert "init: Python" in f.read()
    assert web.requests == []  # nic nie wysłano (ani Sygnalista, ani nic innego)


def test_feedback_without_log_and_suggestion(initialized):
    result = ok("feedback_prepare", {"kind": "suggestion", "title": "Pomysł", "description": "Widżet.", "include_log": False})
    assert result["kind_label"] == "Sugestia"
    assert result["log"] is None
    assert result["attachments"] == [result["report_file"]]
    assert "Log: nie dołączono" in result["text"]
    assert "E-mail" not in result["text"]


def test_feedback_log_file_from_list_and_tail(initialized, monkeypatch):
    from programista_bridge import feedback

    files = ok("log_path")["files"]
    monkeypatch.setattr(feedback, "MAX_LOG_BYTES", 10)
    result = ok("feedback_prepare", {"title": "a", "description": "b", "log_file": files[0]["path"]})
    assert result["log"]["truncated"] is True
    assert result["log"]["bytes"] == 10


def test_feedback_keeps_last_reports(initialized, monkeypatch):
    from programista_bridge import feedback

    stamps = iter(f"2026120{i}-120000" for i in range(1, 9))

    class FakeNow:
        @staticmethod
        def now():
            class Stamp:
                def strftime(self, _fmt):
                    return next(stamps)

            return Stamp()

    monkeypatch.setattr(feedback, "datetime", FakeNow)
    for _ in range(8):
        ok("feedback_prepare", {"title": "a", "description": "b"})
    reports = sorted(p.name for p in (bridge._runtime.paths.cache_dir / "reports").glob("*.txt") if ".log" not in p.name)
    assert len(reports) == feedback.KEEP_REPORTS == 5
    assert reports[0] == "zgloszenie-20261204-120000.txt"


def test_today_helper(initialized):
    assert ok("list_days", {"kind": "tv"})["today"] == date.today().isoformat()
    assert (date.today() + timedelta(days=13)).isoformat() == ok("list_days", {"kind": "tv"})["days"][-1]
