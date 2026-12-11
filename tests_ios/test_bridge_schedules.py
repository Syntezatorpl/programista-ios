"""Metody ramówek mostu i reguły z `gui/schedule_tabs.py` (krok 3).

Dwa źródła danych, oba bez sieci:

- dostawcy wbudowani rdzenia (Teleman dla TV, Polskie Radio dla radia) z HTML-em
  podstawionym pod `requests` (`FakeWeb`), w tym próbka autora
  `tests/fixtures/teleman_moje_stacje.html` (tylko odczyt) — prawdziwe parsowanie
  przez `BeautifulSoup(html, "lxml")`, więc testy sprawdzają oba warianty parsera;
- paczki dostawców z atrapami (`FakeRelease`) dla reguł zależnych od dostawcy.
"""

from __future__ import annotations

import sys
from datetime import date, timedelta

import pytest

from programista_bridge import bridge
from tests_ios.conftest import call_bridge, error, ok
from tests_ios.fakes import (
    AUTHOR_FIXTURES,
    PR_DETAILS,
    PR_MULTISCHEDULE,
    RADIO_DAYS_MODULE,
    RADIO_PAST_ONLY_MODULE,
    TELEMAN,
    TV_A11Y_ITEMS_MODULE,
    FakeRelease,
    pr_details_html,
    pr_multischedule_html,
    teleman_show_html,
    teleman_station_html,
)
from tvguide_app.core.providers.polskieradio import PR_CHANNELS
from tvguide_app.core.providers.teleman import parse_teleman_stations

SCHEDULE_METHODS = (
    "list_sources",
    "list_days",
    "days_for_source",
    "sources_for_day",
    "get_schedule",
    "get_details",
)

TODAY = date.today()


def iso(offset: int) -> str:
    return (TODAY + timedelta(days=offset)).isoformat()


def home_html() -> str:
    return (AUTHOR_FIXTURES / "teleman_moje_stacje.html").read_text(encoding="utf-8")


def tvp1_source(web) -> dict:
    web.route(TELEMAN + "/", home_html())
    sources = ok("list_sources", {"kind": "tv"})["sources"]
    return next(s for s in sources if s["id"] == "TVP-1")


def route_tvp1_schedule(web, day_iso: str) -> None:
    web.route(
        f"{TELEMAN}/program-tv/stacje/TVP-1?date={day_iso}",
        teleman_station_html(
            [
                ("06:00", "Kawa czy herbata?", "/tv/Kawa-Czy-Herbata-1", "Program poranny."),
                ("19:30", "Wiadomości", "/tv/Wiadomosci-2", None),
                ("20:05", "Pogoda", "/tv/Pogoda-3", "Prognoza."),
            ]
        ),
    )


def radio_module():
    return sys.modules["fakepack_radio.entry"]


@pytest.fixture
def radio_pack(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", radio_module=RADIO_DAYS_MODULE).install(monkeypatch)
    ok("update_providers")
    radio_module().FORCE.clear()
    return {s["name"]: s for s in ok("list_sources", {"kind": "radio"})["sources"]}


# --- TV: dostawca wbudowany Teleman ---------------------------------------------


def test_tv_sources_from_author_fixture(initialized, web):
    web.route(TELEMAN + "/", home_html())
    result = ok("list_sources", {"kind": "tv"})
    expected = parse_teleman_stations(home_html())
    assert result["kind"] == "tv"
    assert result["count"] == len(expected) == 155
    assert [(s["id"], s["name"]) for s in result["sources"]] == expected
    first = result["sources"][0]
    assert first == {"provider_id": "teleman", "id": "13-Ulica", "name": "13 Ulica", "is_favorite": False}


def test_tv_sources_use_http_cache_and_force_refresh(initialized, web):
    web.route(TELEMAN + "/", home_html())
    ok("list_sources", {"kind": "tv"})
    ok("list_sources", {"kind": "tv"})
    assert web.count(TELEMAN + "/") == 1  # Teleman trzyma stronę główną 7 dni w cache
    ok("list_sources", {"kind": "tv", "force_refresh": True})
    assert web.count(TELEMAN + "/") == 2


def test_tv_days_are_fourteen_days_from_today(initialized):
    result = ok("list_days", {"kind": "tv"})
    assert result["today"] == TODAY.isoformat()
    assert result["days"] == [iso(i) for i in range(14)]
    assert result["count"] == 14


def test_tv_get_schedule_item_shape(initialized, web):
    source = tvp1_source(web)
    route_tvp1_schedule(web, iso(0))
    result = ok("get_schedule", {"kind": "tv", "source": source, "day": iso(0)})
    assert result["kind"] == "tv"
    assert result["day"] == iso(0)
    assert result["source"] == {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1", "is_favorite": False}
    assert result["count"] == 3
    first, second, last = result["items"]
    assert first == {
        "provider_id": "teleman",
        "source": {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"},
        "day": iso(0),
        "start": "06:00",
        "end": "19:30",  # Teleman wylicza koniec z początku następnej pozycji
        "title": "Kawa czy herbata?",
        "subtitle": "serial",
        "details_ref": "/tv/Kawa-Czy-Herbata-1",
        "details_summary": "Program poranny.",
        "accessibility": [],
    }
    assert second["details_summary"] is None
    assert last["end"] is None


def test_get_schedule_uses_schedule_cache_and_force_refresh(initialized, web):
    source = tvp1_source(web)
    route_tvp1_schedule(web, iso(1))
    url_part = f"stacje/TVP-1?date={iso(1)}"
    args = {"kind": "tv", "source": source, "day": iso(1)}
    first = ok("get_schedule", args)
    assert ok("get_schedule", args) == first
    assert web.count(url_part) == 1
    assert ok("get_schedule", {**args, "force_refresh": True}) == first
    assert web.count(url_part) == 2


def test_get_details_accepts_item_exactly_as_returned(initialized, web):
    source = tvp1_source(web)
    route_tvp1_schedule(web, iso(0))
    item = ok("get_schedule", {"kind": "tv", "source": source, "day": iso(0)})["items"][0]
    web.route(TELEMAN + "/tv/Kawa-Czy-Herbata-1", teleman_show_html("Magazyn poranny.", "Goście: …"))
    # Swift odsyła obiekt bez zmian, także z polami, których most nie potrzebuje.
    item_with_extras = {**item, "source": {**item["source"], "is_favorite": False}, "ui_id": 7}
    result = ok("get_details", {"kind": "tv", "item": item_with_extras})
    assert result == {
        "kind": "tv",
        "text": "Opis:\nMagazyn poranny.\n\nW tym odcinku:\nGoście: …",
    }


def test_get_details_force_refresh_bypasses_http_cache(initialized, web):
    source = tvp1_source(web)
    route_tvp1_schedule(web, iso(0))
    item = ok("get_schedule", {"kind": "tv", "source": source, "day": iso(0)})["items"][0]
    web.route(TELEMAN + "/tv/Kawa-Czy-Herbata-1", teleman_show_html("Opis."))
    ok("get_details", {"kind": "tv", "item": item})
    ok("get_details", {"kind": "tv", "item": item})
    assert web.count("/tv/Kawa-Czy-Herbata-1") == 1
    ok("get_details", {"kind": "tv", "item": item, "force_refresh": True})
    assert web.count("/tv/Kawa-Czy-Herbata-1") == 2


def test_viewed_schedule_is_added_to_local_search_index(initialized, web):
    source = tvp1_source(web)
    route_tvp1_schedule(web, iso(0))
    ok("get_schedule", {"kind": "tv", "source": source, "day": iso(0)})
    found = bridge._runtime.search_index.search("wiadomości", kinds={"tv"})
    assert [(r.source_name, r.day.isoformat(), r.start, r.title) for r in found] == [
        ("TVP 1", iso(0), "19:30", "Wiadomości")
    ]


def test_teleman_connection_error_keeps_author_message(initialized, web):
    source = {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"}
    err = error("get_schedule", {"kind": "tv", "source": source, "day": iso(0)})
    assert err["code"] == "network"
    assert err["message"] == (
        "Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem."
    )


def test_teleman_http_error_is_network_error(initialized, web):
    web.route(f"{TELEMAN}/program-tv/stacje/TVP-1?date={iso(0)}", "błąd", status=503)
    source = {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"}
    err = error("get_schedule", {"kind": "tv", "source": source, "day": iso(0)})
    assert err == {**err, "code": "network", "message": "Serwis Teleman.pl zwrócił błąd HTTP 503."}


# --- radio: dostawca wbudowany Polskie Radio ------------------------------------


def test_builtin_radio_schedule_and_details(initialized, web):
    channels = [[("06:00", "Sygnały dnia", "101"), ("09:00", "Lato z radiem", "102")]] + [[]] * 5
    web.route(PR_MULTISCHEDULE, pr_multischedule_html(iso(0), channels), method="POST")
    web.route(
        PR_DETAILS,
        pr_details_html("06:00", "Sygnały dnia", "Poranny magazyn Jedynki.", "Rozmowy i informacje."),
        method="POST",
    )
    source = ok("list_sources", {"kind": "radio"})["sources"][0]
    assert source["name"] == PR_CHANNELS[0] == "Jedynka"
    result = ok("get_schedule", {"kind": "radio", "source": source, "day": iso(0)})
    assert [(i["start"], i["title"], i["details_ref"]) for i in result["items"]] == [
        ("06:00", "Sygnały dnia", f"1|101|06:00|{iso(0)}"),
        ("09:00", "Lato z radiem", f"1|102|09:00|{iso(0)}"),
    ]
    assert web.requests[0].data == {"selectedDate": iso(0)}
    details = ok("get_details", {"kind": "radio", "item": result["items"][0]})
    assert details["text"] == "06:00 Sygnały dnia\n\nPoranny magazyn Jedynki.\n\nRozmowy i informacje."
    assert web.requests[-1].data == {
        "scheduleId": "1",
        "programmeId": "101",
        "startTime": "06:00",
        "selectedDate": iso(0),
    }


# --- reguły dni (paczki z atrapami) ---------------------------------------------


def test_radio_shows_only_days_from_today(radio_pack):
    result = ok("list_days", {"kind": "radio"})
    # Dostawcy mają dni od -3 do +3; radio pokazuje tylko od dziś (RadioTab).
    assert result["days"] == [iso(0), iso(1), iso(2), iso(3)]
    assert result["today"] == iso(0)


def test_radio_without_future_days_shows_today(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", radio_module=RADIO_PAST_ONLY_MODULE).install(monkeypatch)
    ok("update_providers")
    assert ok("list_days", {"kind": "radio"})["days"] == [iso(0)]


def test_day_rule_applies_only_to_radio():
    # Reguła „od dziś” dotyczy tylko radia (RadioTab); TV i ulubione biorą dni dostawcy.
    from programista_bridge.kinds import KINDS

    days = [TODAY - timedelta(days=1), TODAY]
    assert KINDS["tv"].filter_days(days, TODAY) == days
    assert KINDS["favorites"].filter_days([], TODAY) == []
    assert KINDS["radio"].filter_days([], TODAY) == [TODAY]


def test_days_for_source_uses_days_of_its_provider(radio_pack):
    def days_of(name: str) -> list[str]:
        result = ok("days_for_source", {"kind": "radio", "source": radio_pack[name]})
        assert result["source"]["name"] == name
        assert result["count"] == len(result["days"])
        return result["days"]

    assert days_of("Alfa") == [iso(0), iso(1)]
    assert days_of("Beta") == [iso(0), iso(1)]
    assert days_of("Gamma") == [iso(2), iso(3)]
    assert days_of("Wczorajsza") == []  # ma tylko dni sprzed dziś


def test_sources_for_day_uses_days_of_each_provider(radio_pack):
    def names_for(offset: int) -> tuple[list[str], bool]:
        result = ok("sources_for_day", {"kind": "radio", "day": iso(offset)})
        assert result["day"] == iso(offset)
        assert result["count"] == len(result["sources"])
        return [s["name"] for s in result["sources"]], result["day_listed"]

    assert names_for(0) == (["Alfa", "Beta", "Zepsuta"], True)
    assert names_for(2) == (["Gamma"], True)
    assert names_for(-1) == (["Alfa", "Beta", "Wczorajsza"], False)  # dnia nie ma na liście radia


def test_provider_days_failure_means_all_days(radio_pack, monkeypatch):
    from tvguide_app.core.provider_packs.wrappers import CompositeScheduleProvider

    def broken(self, provider_id, *, force_refresh=False):  # noqa: ARG001
        raise RuntimeError("brak listy dni")

    monkeypatch.setattr(CompositeScheduleProvider, "list_days_for_provider", broken)
    result = ok("days_for_source", {"kind": "radio", "source": radio_pack["Gamma"]})
    assert result["days"] == [iso(0), iso(1), iso(2), iso(3)]
    names = [s["name"] for s in ok("sources_for_day", {"kind": "radio", "day": iso(3)})["sources"]]
    assert names == ["Alfa", "Beta", "Gamma", "Wczorajsza", "Zepsuta"]


def test_force_refresh_is_passed_to_providers(radio_pack):
    gamma = radio_pack["Gamma"]
    ok("list_days", {"kind": "radio", "force_refresh": True})
    ok("days_for_source", {"kind": "radio", "source": gamma, "force_refresh": True})
    ok("sources_for_day", {"kind": "radio", "day": iso(2), "force_refresh": True})
    schedule = ok("get_schedule", {"kind": "radio", "source": gamma, "day": iso(2), "force_refresh": True})
    ok("get_details", {"kind": "radio", "item": schedule["items"][0], "force_refresh": True})
    flags = radio_module().FORCE
    assert flags and all(force for _method, force in flags), flags
    assert {method for method, _force in flags} == {"list_days", "get_schedule", "get_item_details"}


def test_pack_schedule_and_details_roundtrip(radio_pack):
    gamma = radio_pack["Gamma"]
    schedule = ok("get_schedule", {"kind": "radio", "source": gamma, "day": iso(2)})
    assert schedule["count"] == 2
    item = schedule["items"][0]
    assert item["provider_id"] == "radio-b"
    assert (item["start"], item["end"], item["subtitle"]) == ("06:00", "09:00", "magazyn")
    assert schedule["items"][1]["end"] is None
    details = ok("get_details", {"kind": "radio", "item": item})
    assert details["text"] == f"Pełny opis: Poranek w Gamma (Gamma, {iso(2)}, radio-b:Gamma|{iso(2)}|0600)"
    seen = radio_module().SEEN_DETAILS[-1]
    assert (seen.source.id, seen.source.name, seen.day.isoformat()) == ("radio-b:Gamma", "Gamma", iso(2))


def test_provider_exception_in_schedule_is_provider_error(radio_pack):
    err = error("get_schedule", {"kind": "radio", "source": radio_pack["Zepsuta"], "day": iso(0)})
    assert err["code"] == "provider"
    assert err["message"] == "Serwis stacji zmienił układ strony."
    assert err["type"] == "RuntimeError"


def test_accessibility_features_and_times_in_items(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", tv_module=TV_A11Y_ITEMS_MODULE).install(monkeypatch)
    ok("update_providers")
    source = ok("list_sources", {"kind": "tv"})["sources"][0]
    item = ok("get_schedule", {"kind": "tv", "source": source, "day": iso(1)})["items"][0]
    assert item["accessibility"] == ["AD", "JM", "N"]
    # Sekundy nie przechodzą przez most — tak samo jak przez cache ramówek rdzenia.
    assert (item["start"], item["end"]) == ("19:30", "20:05")
    text = ok("get_details", {"kind": "tv", "item": item})["text"]
    assert text == "Wiadomości: AD,JM,N 19:30:00 20:05:00"


# --- argumenty i rodzaje --------------------------------------------------------


@pytest.mark.parametrize("method", SCHEDULE_METHODS)
def test_unknown_kind_is_bad_args(initialized, method):
    err = error(method, {"kind": "telegazeta"})
    assert err["code"] == "bad_args"
    assert err["message"] == (
        "Nieznany rodzaj ramówki „telegazeta”. Dozwolone: tv, tv_accessibility, radio, favorites."
    )


@pytest.mark.parametrize(
    ("method", "args", "fragment"),
    [
        ("get_schedule", {"day": "2026-12-08"}, "„source”"),
        ("get_schedule", {"source": {"provider_id": "x", "id": "y"}, "day": "2026-12-08"}, "„name”"),
        ("get_schedule", {"source": {"provider_id": "x", "id": "y", "name": "Z"}, "day": "8.12.2026"}, "RRRR-MM-DD"),
        ("get_schedule", {"source": {"provider_id": "x", "id": "y", "name": "Z"}}, "„day”"),
        ("days_for_source", {"source": "TVP 1"}, "obiektem stacji"),
        ("sources_for_day", {"day": 20261208}, "RRRR-MM-DD"),
        ("get_details", {}, "obiektem pozycji"),
    ],
)
def test_schedule_methods_validate_arguments(initialized, method, args, fragment):
    err = error(method, {"kind": "tv", **args})
    assert err["code"] == "bad_args"
    assert fragment in err["message"]


def _valid_item() -> dict:
    return {
        "provider_id": "teleman",
        "source": {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"},
        "day": iso(0),
        "start": "06:00",
        "end": None,
        "title": "Tytuł",
        "subtitle": None,
        "details_ref": None,
        "details_summary": "Skrót.",
        "accessibility": [],
    }


@pytest.mark.parametrize(
    ("change", "fragment"),
    [
        ({"accessibility": ["AD", "XX"]}, "AD, JM, N"),
        ({"start": "25:99"}, "GG:MM"),
        ({"title": None}, "„title”"),
        ({"details_ref": 5}, "„details_ref”"),
        ({"day": None}, "item.day"),
        ({"provider_id": ""}, "„provider_id”"),
    ],
)
def test_get_details_validates_item(initialized, change, fragment):
    err = error("get_details", {"kind": "tv", "item": {**_valid_item(), **change}})
    assert err["code"] == "bad_args"
    assert fragment in err["message"]


def test_get_details_without_details_ref_uses_summary(initialized):
    # Teleman bez odnośnika zwraca skrót bez sięgania do sieci.
    result = ok("get_details", {"kind": "tv", "item": _valid_item()})
    assert result == {"kind": "tv", "text": "Skrót."}


def test_unexpected_extra_arguments_are_ignored(initialized):
    result = call_bridge("list_days", {"kind": "tv", "pole_z_przyszlosci": 1})
    assert result["ok"] is True


# --- pamięć list rodzaju (stan zakładki) ----------------------------------------


def _list_days_calls() -> int:
    return radio_module().CALLS["list_days"]


def test_expanding_nodes_reuses_last_lists(radio_pack):
    ok("list_days", {"kind": "radio"})
    after_list = _list_days_calls()
    # Rozwijanie stacji i dni (jak na desktopie) nie pyta dostawców o dni ponownie.
    for name in ("Alfa", "Beta", "Gamma"):
        ok("days_for_source", {"kind": "radio", "source": radio_pack[name]})
    for offset in range(4):
        ok("sources_for_day", {"kind": "radio", "day": iso(offset)})
    assert _list_days_calls() == after_list
    # Wymuszenie i ponowne `list_days` (odświeżenie zakładki) pytają zawsze.
    ok("days_for_source", {"kind": "radio", "source": radio_pack["Alfa"], "force_refresh": True})
    assert _list_days_calls() > after_list
    before = _list_days_calls()
    ok("list_days", {"kind": "radio"})
    assert _list_days_calls() > before


def test_expanding_without_prior_list_fetches_once(initialized, tmp_path, monkeypatch):
    FakeRelease(tmp_path / "release", radio_module=RADIO_DAYS_MODULE).install(monkeypatch)
    ok("update_providers")
    calls = _list_days_calls()
    gamma = {"provider_id": "radio-b", "id": "radio-b:Gamma", "name": "Gamma"}
    assert ok("days_for_source", {"kind": "radio", "source": gamma})["days"] == [iso(2), iso(3)]
    assert ok("days_for_source", {"kind": "radio", "source": gamma})["days"] == [iso(2), iso(3)]
    assert _list_days_calls() == calls + 4  # jedno `list_days` na każdego z 4 dostawców paczki


@pytest.mark.parametrize("invalidate", ["update_providers", "clear_cache"])
def test_lists_are_recomputed_after_update_and_clear(radio_pack, invalidate, tmp_path, monkeypatch):
    ok("list_days", {"kind": "radio"})
    module, calls = radio_module(), _list_days_calls()
    if invalidate == "update_providers":
        # Nowe wydanie paczek (bez nowych paczek listy zostają — test niżej).
        FakeRelease(tmp_path / "release-2", radio_module=RADIO_DAYS_MODULE, version="9.9.2").install(monkeypatch)
    result = ok(invalidate, {"force_check": True} if invalidate == "update_providers" else {})
    if invalidate == "update_providers":
        assert result["changed"] is True
    if radio_module() is not module:
        calls = 0  # przeładowanie paczki importuje moduł od nowa (liczniki od zera)
    ok("days_for_source", {"kind": "radio", "source": radio_pack["Gamma"]})
    assert _list_days_calls() > calls


def test_lists_stay_after_update_without_new_packs(radio_pack):
    # Krok 11 (wersja 4): „Dostawcy są aktualni.” nie unieważnia pamięci list — rozwijanie
    # stacji po sprawdzeniu dostawców nie pyta dostawców o dni ponownie (jak przed nim).
    ok("list_days", {"kind": "radio"})
    result = ok("update_providers", {"force_check": True})
    assert result["changed"] is False
    calls = _list_days_calls()  # przeładowanie paczki mogło zacząć liczniki od zera
    assert ok("days_for_source", {"kind": "radio", "source": radio_pack["Gamma"]})["days"] == [iso(2), iso(3)]
    # Dni rodzaju z pamięci (po unieważnieniu: jedno `list_days` na każdego z 4 dostawców);
    # najwyżej jedno pytanie dostawcy tej stacji o jego dni (nowy obiekt po przeładowaniu paczki).
    assert _list_days_calls() - calls <= 1


def test_lists_are_recomputed_after_midnight_and_after_ttl(radio_pack, monkeypatch):
    from programista_bridge import listings, methods

    ok("list_days", {"kind": "radio"})
    calls = _list_days_calls()
    monkeypatch.setattr(methods, "_today", lambda: TODAY + timedelta(days=1))
    result = ok("days_for_source", {"kind": "radio", "source": radio_pack["Alfa"]})
    assert _list_days_calls() > calls
    assert result["today"] == iso(1)
    monkeypatch.setattr(methods, "_today", lambda: TODAY)

    ok("list_days", {"kind": "radio"})
    calls = _list_days_calls()
    real_now = listings._now
    monkeypatch.setattr(listings, "_now", lambda: real_now() + listings.TTL_SECONDS + 1)
    ok("sources_for_day", {"kind": "radio", "day": iso(0)})
    assert _list_days_calls() > calls


def test_favorites_lists_follow_favorite_changes(initialized):
    jedynka = {"provider_id": "polskieradio", "id": "Jedynka", "name": "Jedynka"}
    assert ok("list_days", {"kind": "favorites"})["days"] == []
    assert ok("sources_for_day", {"kind": "favorites", "day": iso(0)})["sources"] == []
    ok("favorite_add", {"kind": "radio", "source": jedynka})
    # Bez ponownego `list_sources` rozwinięcie dnia widzi nową ulubioną stację.
    names = [s["name"] for s in ok("sources_for_day", {"kind": "favorites", "day": iso(0)})["sources"]]
    assert names == ["Radio: Jedynka"]
    ok("favorite_remove", {"kind": "radio", "source": jedynka})
    assert ok("sources_for_day", {"kind": "favorites", "day": iso(0)})["sources"] == []


def test_listing_memo_ignores_results_computed_before_invalidation():
    from programista_bridge.listings import ListingMemo

    memo = ListingMemo()
    generation = memo.generation()
    memo.invalidate()
    memo.put("days", "radio", TODAY, ["stare"], generation=generation)
    assert memo.get("days", "radio", TODAY) is None
    memo.put("days", "radio", TODAY, ["nowe"], generation=memo.generation())
    assert memo.get("days", "radio", TODAY) == ["nowe"]
    memo.invalidate("tv")
    assert memo.get("days", "radio", TODAY) == ["nowe"]
    memo.invalidate("radio")
    assert memo.get("days", "radio", TODAY) is None
