"""Krok 28: wcześniejsze dni (`past_days`) — rozszerzenie spoza wersji desktop
(`src/programista_bridge/past_days.py`, reguła 10 w `docs/ios/bridge-api.md`).

Dane bez sieci: wbudowany Teleman rdzenia ze stronami z `FakeWeb` (parsowanie przez
`BeautifulSoup(html, "lxml")` — oba warianty parsera) i atrapy paczek (`FakeRelease`).
"""

from __future__ import annotations

import sys
from datetime import date, timedelta

import pytest

from programista_bridge import past_days
from tests_ios.conftest import ok
from tests_ios.fakes import (
    A11Y_MODULE,
    AUTHOR_FIXTURES,
    RADIO_DAYS_MODULE,
    TELEMAN,
    FakeRelease,
    teleman_station_html,
)

TODAY = date.today()
TVP1 = {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"}


def iso(offset: int) -> str:
    return (TODAY + timedelta(days=offset)).isoformat()


def isos(offsets) -> list[str]:
    return [iso(o) for o in offsets]


def route_teleman_home(web) -> None:
    web.route(
        TELEMAN + "/",
        '<nav id="stations-index"><a href="/program-tv/stacje/TVP-1">TVP 1</a>'
        '<a href="/program-tv/stacje/TVP-2">TVP 2</a></nav>',
    )


@pytest.fixture
def radio_pack(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", radio_module=RADIO_DAYS_MODULE).install(monkeypatch)
    ok("update_providers")
    return {s["name"]: s for s in ok("list_sources", {"kind": "radio"})["sources"]}


# --- moduł ----------------------------------------------------------------------


def test_extension_table_matches_live_findings():
    # Sprawdzone na żywych serwisach 2026-12-11: Teleman.pl do minus 13 (minus 14 → 301).
    assert past_days.TELEMAN_PAST_DAYS == 13
    assert set(past_days.EXTENSIONS["tv"]) == {"teleman", "tvp-extra", "tvp-vod-live", "kanalzero"}
    assert set(past_days.EXTENSIONS["tv_accessibility"]) == {"tvp"}
    assert "radio" not in past_days.EXTENSIONS, "radio: tylko dni podane przez dostawcę"
    assert past_days.window(3, TODAY) == [TODAY - timedelta(days=3), TODAY - timedelta(days=2), TODAY - timedelta(days=1)]
    assert past_days.extension_days("tv", "polotv", TODAY) == []
    assert len(past_days.extension_days("tv", "teleman", TODAY)) == 13


def test_result_fields():
    days = [TODAY, TODAY + timedelta(days=1)]
    merged = [TODAY - timedelta(days=1), *days]
    assert past_days.result_fields(requested=False, default=days, merged=merged) == {
        "can_load_earlier": True,
        "past_days": False,
        "earlier_count": 0,
    }
    assert past_days.result_fields(requested=True, default=days, merged=merged) == {
        "can_load_earlier": False,
        "past_days": True,
        "earlier_count": 1,
    }
    assert past_days.result_fields(requested=False, default=days, merged=days)["can_load_earlier"] is False


# --- telewizja (Teleman.pl) -----------------------------------------------------


def test_tv_days_default_unchanged_and_offer_earlier_days(initialized, web):
    route_teleman_home(web)
    result = ok("list_days", {"kind": "tv"})
    assert result["days"] == isos(range(14)), "domyślnie jak w 0.1.x i na desktopie"
    assert (result["can_load_earlier"], result["past_days"], result["earlier_count"]) == (True, False, 0)


def test_tv_past_days_add_thirteen_teleman_days(initialized, web):
    route_teleman_home(web)
    result = ok("list_days", {"kind": "tv", "past_days": True})
    assert result["days"] == isos(range(-13, 14))
    assert result["count"] == 27
    assert (result["can_load_earlier"], result["past_days"], result["earlier_count"]) == (False, True, 13)
    assert iso(-14) not in result["days"], "Teleman.pl przekierowuje dzień 14. wstecz"

    station = ok("days_for_source", {"kind": "tv", "source": TVP1})
    assert station["days"] == isos(range(14)) and station["can_load_earlier"] is True
    station = ok("days_for_source", {"kind": "tv", "source": TVP1, "past_days": True})
    assert station["days"] == isos(range(-13, 14))
    assert station["earlier_count"] == 13


def test_tv_sources_for_past_day(initialized, web):
    route_teleman_home(web)
    ok("list_days", {"kind": "tv"})
    default = ok("sources_for_day", {"kind": "tv", "day": iso(-1)})
    assert default["sources"] == [] and default["day_listed"] is False and default["past_days"] is False
    past = ok("sources_for_day", {"kind": "tv", "day": iso(-1), "past_days": True})
    assert [s["name"] for s in past["sources"]] == ["TVP 1", "TVP 2"]
    assert past["day_listed"] is True and past["past_days"] is True
    too_old = ok("sources_for_day", {"kind": "tv", "day": iso(-14), "past_days": True})
    assert too_old["sources"] == [] and too_old["day_listed"] is False


def test_tv_past_day_schedule_is_a_plain_core_request(initialized, web):
    web.route(
        f"{TELEMAN}/program-tv/stacje/TVP-1?date={iso(-3)}",
        teleman_station_html([("06:00", "Kawa czy herbata?", "/tv/Kawa-1", None), ("19:30", "Wiadomości", "/tv/W-2", None)]),
    )
    result = ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(-3)})
    assert [i["title"] for i in result["items"]] == ["Kawa czy herbata?", "Wiadomości"]
    assert result["can_load_earlier"] is False, "wcześniejsze programy tylko dziś"
    assert web.count("hour=-1") == 0


# --- radio ----------------------------------------------------------------------


def test_radio_past_days_come_from_provider_days(radio_pack):
    # Atrapa: radio-przeszle [-3, -2, -1], radio-a [-1, 0, 1], radio-b [2, 3], radio-zepsute [0].
    default = ok("list_days", {"kind": "radio"})
    assert default["days"] == isos([0, 1, 2, 3])
    assert default["can_load_earlier"] is True
    past = ok("list_days", {"kind": "radio", "past_days": True})
    assert past["days"] == isos([-3, -2, -1, 0, 1, 2, 3])
    assert past["earlier_count"] == 3

    alfa = ok("days_for_source", {"kind": "radio", "source": radio_pack["Alfa"], "past_days": True})
    assert alfa["days"] == isos([-1, 0, 1]) and alfa["earlier_count"] == 1
    gamma = ok("days_for_source", {"kind": "radio", "source": radio_pack["Gamma"]})
    assert gamma["can_load_earlier"] is False, "stacja bez minionych dni — bez przycisku"
    gamma = ok("days_for_source", {"kind": "radio", "source": radio_pack["Gamma"], "past_days": True})
    assert gamma["days"] == isos([2, 3]) and gamma["earlier_count"] == 0

    day = ok("sources_for_day", {"kind": "radio", "day": iso(-2), "past_days": True})
    assert [s["name"] for s in day["sources"]] == ["Wczorajsza"]
    assert day["day_listed"] is True


def test_radio_without_extension_beyond_provider_days(radio_pack):
    past = ok("list_days", {"kind": "radio", "past_days": True})
    assert iso(-4) not in past["days"], "most nie dokłada dni, których dostawca radia nie podaje"


# --- ulubione -------------------------------------------------------------------


def test_favorites_past_days_per_station(radio_pack):
    ok("favorite_add", {"kind": "radio", "source": radio_pack["Alfa"]})
    ok("favorite_add", {"kind": "radio", "source": radio_pack["Gamma"]})
    # Stacja TV, której dostawcy nie ma w paczce (atrapa TV ma innego dostawcę) — bez minionych dni.
    ok("favorite_add", {"kind": "tv", "source": TVP1})
    favorites = {s["name"]: s for s in ok("list_sources", {"kind": "favorites"})["sources"]}

    default = ok("list_days", {"kind": "favorites"})
    assert default["days"] == isos([0, 1, 2, 3]), "rdzeń: radio od dziś (atrapa TV nie ma dni)"
    assert default["can_load_earlier"] is True
    past = ok("list_days", {"kind": "favorites", "past_days": True})
    assert past["days"] == isos([-1, 0, 1, 2, 3])
    assert past["earlier_count"] == 1

    alfa = ok("days_for_source", {"kind": "favorites", "source": favorites["Radio: Alfa"], "past_days": True})
    assert alfa["days"][0] == iso(-1) and alfa["earlier_count"] == 1
    gamma = ok("days_for_source", {"kind": "favorites", "source": favorites["Radio: Gamma"]})
    assert gamma["can_load_earlier"] is False
    tv = ok("days_for_source", {"kind": "favorites", "source": favorites["TV: TVP 1"]})
    assert tv["can_load_earlier"] is False, "dostawcy stacji nie ma w paczce"

    yesterday = ok("sources_for_day", {"kind": "favorites", "day": iso(-1), "past_days": True})
    assert [s["name"] for s in yesterday["sources"]] == ["Radio: Alfa"], "bez Gammy i TVP 1 (brak dnia)"


def test_favorites_tv_station_gets_teleman_past_days(initialized, web):
    # Bez paczek: wbudowany Teleman (TV) i Polskie Radio rdzenia (dni od dziś minus 7).
    route_teleman_home(web)
    ok("favorite_add", {"kind": "tv", "source": TVP1})
    favorites = {s["name"]: s for s in ok("list_sources", {"kind": "favorites"})["sources"]}
    default = ok("list_days", {"kind": "favorites"})
    assert default["days"] == isos(range(14))
    past = ok("list_days", {"kind": "favorites", "past_days": True})
    assert past["days"] == isos(range(-13, 14)) and past["earlier_count"] == 13
    tv = ok("days_for_source", {"kind": "favorites", "source": favorites["TV: TVP 1"], "past_days": True})
    assert tv["earlier_count"] == 13
    older = ok("sources_for_day", {"kind": "favorites", "day": iso(-12), "past_days": True})
    assert [s["name"] for s in older["sources"]] == ["TV: TVP 1"]


def test_favorites_without_entries_have_no_earlier_days(initialized):
    result = ok("list_days", {"kind": "favorites"})
    assert result["days"] == [] and result["can_load_earlier"] is False
    assert ok("list_days", {"kind": "favorites", "past_days": True})["days"] == []


# --- kategorie ------------------------------------------------------------------


def test_categories_offer_teleman_earlier_days(initialized, web):
    web.route(TELEMAN + "/moje-stacje", (AUTHOR_FIXTURES / "teleman_moje_stacje.html").read_text(encoding="utf-8"))
    result = ok("tv_categories")
    assert result["days"] == isos(range(14))
    assert result["earlier_days"] == isos(range(-13, 0))


# --- udogodnienia ---------------------------------------------------------------


@pytest.fixture
def a11y_pack(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", a11y_module=A11Y_MODULE).install(monkeypatch)
    ok("update_providers")
    mod = sys.modules["fakepack_a11y.entry"]
    mod.FAIL.clear()
    mod.GATE["event"] = None
    # Minione dni TVP (przesunięcia ujemne; dostawca „tvp” ma rozszerzenie mostu).
    mod.SCHEDULES["tvp1"][-1] = [("21:00", "Film wczorajszy", ("AD",))]
    mod.SCHEDULES["tvp2"][-2] = [("10:00", "Magazyn", ())]
    mod.SCHEDULES["tvp2"][-3] = [("11:00", "Koncert z napisami", ("N",))]
    started = ok("a11y_index_start")
    status = ok("a11y_index_status", {"job_id": started["job_id"], "wait_ms": 5000})
    assert status["state"] == "done", status
    yield mod
    del mod.SCHEDULES["tvp1"][-1], mod.SCHEDULES["tvp2"][-2], mod.SCHEDULES["tvp2"][-3]


def test_a11y_past_days_from_extended_index(a11y_pack):
    default = ok("list_days", {"kind": "tv_accessibility"})
    assert default["days"] == isos([0, 1, 2, 3])
    assert default["can_load_earlier"] is True
    calls_before = a11y_pack.CALLS["get_schedule"]

    past = ok("list_days", {"kind": "tv_accessibility", "past_days": True})
    # Pasujące pary (filtry puste = wszystkie): -1 (TVP 1, AD) i -3 (TVP 2, N); -2 bez udogodnień.
    assert past["days"] == isos([-3, -1, 0, 1, 2, 3])
    assert past["earlier_count"] == 2
    assert past["a11y_index"]["days"] == 4 + 13
    computed = a11y_pack.CALLS["get_schedule"] - calls_before
    assert computed > 0

    ok("list_days", {"kind": "tv_accessibility", "past_days": True})
    assert a11y_pack.CALLS["get_schedule"] - calls_before == computed, "liczone raz, przy indeksie"

    tvp2 = ok(
        "days_for_source",
        {"kind": "tv_accessibility", "source": {"provider_id": "tvp", "id": "tvp2", "name": "TVP 2"}, "past_days": True},
    )
    assert tvp2["days"][0] == iso(-3) and tvp2["earlier_count"] == 1
    polsat = ok("days_for_source", {"kind": "tv_accessibility", "source": {"provider_id": "polsat", "id": "polsat", "name": "Polsat"}})
    assert polsat["can_load_earlier"] is False, "Polsat nie podaje minionych dni"

    day = ok("sources_for_day", {"kind": "tv_accessibility", "day": iso(-1), "past_days": True})
    assert [s["name"] for s in day["sources"]] == ["TVP 1"] and day["day_listed"] is True


def test_a11y_past_days_follow_filters_and_new_analysis(a11y_pack):
    ok("set_settings", {"tv_accessibility_filters": {"ad": False, "jm": False, "n": True}})
    past = ok("list_days", {"kind": "tv_accessibility", "past_days": True})
    assert iso(-1) not in past["days"] and iso(-3) in past["days"], "filtr N: zostaje dzień z napisami"
    ok("set_settings", {"tv_accessibility_filters": {"ad": False, "jm": False, "n": False}})

    started = ok("a11y_index_start", {"rebuild": True})
    ok("a11y_index_status", {"job_id": started["job_id"], "wait_ms": 5000})
    fresh = ok("list_days", {"kind": "tv_accessibility"})
    assert fresh["days"] == isos([0, 1, 2, 3]) and fresh["can_load_earlier"] is True, "nowy indeks bez minionych dni"
