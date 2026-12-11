"""Krok 20: wcześniejsze programy w dzisiejszej ramówce (`full_day`) — rozszerzenie spoza
wersji desktop (`src/programista_bridge/full_day.py`).

Teleman.pl dla dzisiejszej daty zwraca stronę stacji od trwającego programu, a z `&hour=-1`
całą dobę. Strony to krótki własny HTML (`teleman_station_html`), parsowany niezmienionym
parserem rdzenia — testy przechodzą w obu wariantach parsera (`lxml` i obejście).
"""

from __future__ import annotations

from datetime import date, time, timedelta

from programista_bridge import bridge, full_day
from tests_ios.conftest import error, ok
from tests_ios.fakes import TELEMAN, teleman_station_html
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.teleman import parse_teleman_station_schedule

TODAY = date.today()
TVP1 = {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"}

EARLY = [
    ("05:00", "Teleexpress nocą", "/tv/Teleexpress-1", "Powtórka."),
    ("06:00", "Kawa czy herbata?", "/tv/Kawa-2", "Program poranny."),
    ("12:00", "Wiadomości", "/tv/Wiadomosci-3", None),
]
LATE = [
    ("19:30", "Wiadomości", "/tv/Wiadomosci-4", "Serwis."),
    ("20:05", "Pogoda", "/tv/Pogoda-5", "Prognoza."),
]


def iso(offset: int) -> str:
    return (TODAY + timedelta(days=offset)).isoformat()


def regular_url(day_iso: str) -> str:
    return f"{TELEMAN}/program-tv/stacje/TVP-1?date={day_iso}"


def full_url(day_iso: str) -> str:
    return f"{TELEMAN}/program-tv/stacje/TVP-1?date={day_iso}&hour=-1"


def route_today(web, *, full=EARLY + LATE, regular=LATE) -> None:
    web.route(regular_url(iso(0)), teleman_station_html(regular))
    web.route(full_url(iso(0)), teleman_station_html(full))


def test_today_teleman_offers_earlier_programs_without_extra_request(initialized, web):
    route_today(web)
    result = ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(0)})
    assert [i["start"] for i in result["items"]] == ["19:30", "20:05"]
    assert result["can_load_earlier"] is True
    assert result["full_day"] is False
    assert result["earlier_count"] == 0
    assert web.count("hour=-1") == 0, "przycisk bez pobierania całej doby"

    web.route(regular_url(iso(1)), teleman_station_html(EARLY + LATE))
    tomorrow = ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(1)})
    assert tomorrow["can_load_earlier"] is False, "jutro Teleman.pl podaje całą dobę"


def test_full_day_prepends_earlier_items_from_core_parser(initialized, web):
    route_today(web)
    result = ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(0), "full_day": True})
    assert result["full_day"] is True
    assert result["can_load_earlier"] is False
    assert result["earlier_count"] == 3
    assert result["count"] == 5
    assert [(i["start"], i["title"]) for i in result["items"]] == [
        ("05:00", "Teleexpress nocą"),
        ("06:00", "Kawa czy herbata?"),
        ("12:00", "Wiadomości"),
        ("19:30", "Wiadomości"),
        ("20:05", "Pogoda"),
    ]
    first, _, third, fourth, _ = result["items"]
    assert first == {
        "provider_id": "teleman",
        "source": TVP1,
        "day": iso(0),
        "start": "05:00",
        "end": "06:00",
        "title": "Teleexpress nocą",
        "subtitle": "serial",
        "details_ref": "/tv/Teleexpress-1",
        "details_summary": "Powtórka.",
        "accessibility": [],
    }
    # Koniec ostatniej wcześniejszej pozycji to początek pierwszej z dotychczasowej listy.
    assert third["end"] == "19:30"
    assert fourth["details_ref"] == "/tv/Wiadomosci-4", "dotychczasowe pozycje bez zmian"
    # Cała doba ma własny klucz cache; zwykła strona zostaje pod kluczem rdzenia i paczki.
    ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(0), "full_day": True})
    assert web.count("hour=-1") == 1
    ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(0), "full_day": True, "force_refresh": True})
    assert web.count("hour=-1") == 2
    assert ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(0)})["count"] == 2
    # Wcześniejsze programy też trafiają do lokalnego indeksu wyszukiwania.
    found = bridge._runtime.search_index.search("teleexpress", kinds={"tv"})
    assert [r.title for r in found] == ["Teleexpress nocą"]


def test_full_day_without_earlier_items(initialized, web):
    route_today(web, full=LATE)
    result = ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(0), "full_day": True})
    assert result["earlier_count"] == 0
    assert result["full_day"] is True
    assert [i["start"] for i in result["items"]] == ["19:30", "20:05"]


def test_full_day_only_for_today_teleman_stations(initialized, web):
    web.route(regular_url(iso(1)), teleman_station_html(LATE))
    result = ok("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(1), "full_day": True})
    assert (result["full_day"], result["earlier_count"], result["count"]) == (False, 0, 2)
    assert web.count("hour=-1") == 0


def test_favorite_tv_station_gets_earlier_items_with_favorite_source(initialized, web):
    ok("favorite_add", {"kind": "tv", "source": TVP1})
    [favorite] = ok("list_sources", {"kind": "favorites"})["sources"]
    route_today(web)
    plain = ok("get_schedule", {"kind": "favorites", "source": favorite, "day": iso(0)})
    assert plain["can_load_earlier"] is True
    result = ok("get_schedule", {"kind": "favorites", "source": favorite, "day": iso(0), "full_day": True})
    assert result["earlier_count"] == 3
    sources = {(i["source"]["provider_id"], i["source"]["id"]) for i in result["items"]}
    assert len(sources) == 1, "wcześniejsze pozycje mają stację ulubionych, jak pozostałe"
    assert result["items"][0]["source"] == result["items"][3]["source"]


def test_category_view_full_day_and_not_with_live_slice(initialized, web):
    route_today(web)
    args = {"category_id": "popularne", "source": TVP1, "day": iso(0)}
    assert ok("category_schedule", args)["can_load_earlier"] is True
    result = ok("category_schedule", {**args, "full_day": True})
    assert (result["earlier_count"], result["count"], result["full_day"]) == (3, 5, True)
    web.route(
        TELEMAN + "/sport?live=1",
        '<table id="sports-listing"><tr><th>Data</th><th>Godzina</th><th>Stacja</th>'
        "<th>Tytuł</th><th>Kategoria</th></tr></table>",
    )
    live = ok("category_schedule", {**args, "category_id": "sport", "live_only": True, "full_day": True})
    assert (live["live_only"], live["can_load_earlier"], live["full_day"]) == (True, False, False)


def test_full_day_network_error_is_reported(initialized, web):
    web.route(regular_url(iso(0)), teleman_station_html(LATE))
    web.route(full_url(iso(0)), "błąd", status=503)
    err = error("get_schedule", {"kind": "tv", "source": TVP1, "day": iso(0), "full_day": True})
    assert err["code"] == "network"
    assert "503" in err["message"]


# --- funkcje modułu ---------------------------------------------------------------


def item(start: str, title: str) -> ScheduleItem:
    hh, mm = (int(x) for x in start.split(":"))
    return ScheduleItem(
        provider_id=ProviderId("teleman"),
        source=Source(provider_id=ProviderId("teleman"), id=SourceId("TVP-1"), name="TVP 1"),
        day=TODAY,
        start_time=time(hh, mm),
        end_time=None,
        title=title,
        subtitle=None,
        details_ref=None,
        details_summary=None,
    )


def test_boundary_by_time_when_first_item_is_missing_from_full_day():
    parsed = parse_teleman_station_schedule(teleman_station_html(EARLY + [("20:05", "Pogoda", "/tv/P", None)]))
    source = Source(provider_id=ProviderId("teleman"), id=SourceId("TVP-1"), name="TVP 1")
    earlier = full_day.earlier_items([item("19:30", "Wiadomości (zmienione)")], parsed, source=source, day=TODAY)
    assert [i.title for i in earlier] == ["Teleexpress nocą", "Kawa czy herbata?", "Wiadomości"]
    whole = full_day.earlier_items([], parsed, source=source, day=TODAY)
    assert len(whole) == 4 and whole[0].source == source


def test_teleman_station_rule():
    tvp1 = Source(provider_id=ProviderId("teleman"), id=SourceId("TVP-1"), name="TVP 1")
    other = Source(provider_id=ProviderId("wpolsce24"), id=SourceId("x"), name="wPolsce24")
    assert full_day.teleman_station("tv", tvp1) == tvp1
    assert full_day.teleman_station("category", tvp1) == tvp1
    assert full_day.teleman_station("tv", other) is None
    assert full_day.teleman_station("radio", tvp1) is None
    assert full_day.teleman_station("tv_accessibility", tvp1) is None
    assert full_day.can_load_earlier("tv", tvp1, TODAY, TODAY) is True
    assert full_day.can_load_earlier("tv", tvp1, TODAY + timedelta(days=1), TODAY) is False
    assert full_day.full_day_url("TVP-1", date(2026, 12, 10)) == f"{TELEMAN}/program-tv/stacje/TVP-1?date=2026-12-10&hour=-1"
    assert full_day.full_day_cache_key("TVP-1", date(2026, 12, 10)) == "ios:teleman:station-full:TVP-1:2026-12-10"
