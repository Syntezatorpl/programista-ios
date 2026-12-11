"""Wyszukiwanie: serwer autora (atrapa `FakeHub`) i lokalny indeks (krok 4).

Wzory: `gui/search_tab.py`, `core/hub_api.py`, `core/search_index.py`. Testy nigdy
nie łączą się z prawdziwym serwerem `tyflo.eu.org` — wszystkie zapytania obsługuje
`FakeWeb`, a brak trasy kończy się błędem połączenia.
"""

from __future__ import annotations

import json
from datetime import date, time

import pytest
import requests

from programista_bridge import bridge
from programista_bridge.search import GroupedResults, merge_results, next_page_state
from tests_ios.conftest import error, ok
from tests_ios.fakes import HUB, HUB_KEY_HEADER, FakeHub, hub_row
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.search_index import SearchResult

DAY1 = "2026-12-08"
DAY2 = "2026-12-09"


@pytest.fixture
def hub(initialized, web) -> FakeHub:
    return FakeHub(web)


def basic_rows() -> list[dict]:
    return [
        hub_row(105, "tv", "teleman", "TVP-1", "TVP 1", DAY1, "19:30", "Wiadomości", subtitle="magazyn",
                details_ref="/tv/Wiadomosci-1", details_summary="Serwis informacyjny."),
        hub_row(104, "tv_accessibility", "tvp", "tvp1", "TVP 1", DAY1, "19:30", "Wiadomości",
                accessibility=("N", "JM")),
        hub_row(103, "radio", "polskieradio", "Jedynka", "Polskie Radio Jedynka", DAY2, "07:00", "Wiadomości poranne"),
        hub_row(102, "tv", "teleman", "TVP-1", "TVP 1", DAY1, "08:00", "wiadomości lokalne"),
        hub_row(101, "archive", "fandom-archive", "TVP 1", "TVP 1", "1995-03-01", "19:30", "Wiadomości dawne"),
    ]


def test_empty_query_does_not_search(hub, web):
    result = ok("search", {"query": "   "})
    assert result["search_id"] is None
    assert result["status_text"] == "Wpisz frazę i naciśnij Szukaj."
    assert result["results_label"] == "Wyniki: 0"
    assert result["sources"] == [] and result["days"] == []
    assert web.requests == []


def test_online_search_registers_once_and_groups_results(hub, web):
    hub.rows = basic_rows()
    result = ok("search", {"query": "wiadomości"})
    assert result["search_id"] == "search-1"
    assert result["mode"] == "online"
    assert result["count"] == 5
    assert result["status_text"] == "Wyniki (online): 5"
    assert result["results_label"] == "Wyniki: 5"
    assert result["can_load_more"] is False and result["has_more"] is False
    assert result["cursor"] == 101
    assert result["warning"] is None
    # Rejestracja jak w HubClient: losowy identyfikator instalacji, wersja i system.
    [registration] = hub.registrations
    assert set(registration) == {"install_id", "app_version", "platform"}
    assert registration["app_version"] == "0.0.1-test"
    [payload] = hub.search_payloads
    assert payload == {
        "query": "wiadomości",
        "kinds": ["archive", "radio", "tv", "tv_accessibility"],
        "limit": 100,  # z archiwum strona ma 100 wyników
    }
    search_request = next(r for r in web.requests if r.url == f"{HUB}/search")
    assert search_request.headers[HUB_KEY_HEADER] == "klucz-testowy-0001"
    assert search_request.user_agent == "programista-ios/0.0.1-test (+ios)"
    # Trzy stacje „TVP 1” różnych typów dostają dopisek typu; sortowanie po nazwie.
    assert [(s["name"], s["kind_label"]) for s in result["sources"]] == [
        ("Polskie Radio Jedynka", "Radio"),
        ("TVP 1 (Archiwum)", "Archiwum"),
        ("TVP 1 (Telewizja)", "Telewizja"),
        ("TVP 1 (TV z udogodnieniami)", "TV z udogodnieniami"),
    ]
    tv = result["sources"][2]
    assert (tv["provider_id"], tv["id"], tv["days"]) == ("teleman", "TVP-1", [DAY1])
    assert [d["day"] for d in result["days"]] == ["1995-03-01", DAY1, DAY2]
    assert [s["name"] for s in result["days"][1]["sources"]] == ["TVP 1 (Telewizja)", "TVP 1 (TV z udogodnieniami)"]
    # Klucz API trafia do settings.json, jak na desktopie, ale get_settings go nie zwraca.
    settings = json.loads(open(bridge._runtime.paths.settings_file, encoding="utf-8").read())
    assert settings["hub_api_key"] == "klucz-testowy-0001"
    assert "hub_api_key" not in json.dumps(ok("get_settings"))
    ok("search", {"query": "wiadomości"})
    assert len(hub.registrations) == 1


def test_search_schedule_items_sorted_with_type(hub):
    hub.rows = basic_rows()
    result = ok("search", {"query": "wiadomości"})
    tv = result["sources"][2]
    schedule = ok("search_schedule", {"search_id": result["search_id"], "source": tv, "day": DAY1})
    assert [(i["start"], i["title"]) for i in schedule["items"]] == [
        ("08:00", "wiadomości lokalne"),
        ("19:30", "Wiadomości"),
    ]
    first = schedule["items"][1]
    assert first["kind"] == "tv" and first["kind_label"] == "Telewizja"
    assert first["source"]["name"] == "TVP 1 (Telewizja)"
    assert first["end"] is None
    assert (first["details_ref"], first["details_summary"], first["subtitle"]) == (
        "/tv/Wiadomosci-1", "Serwis informacyjny.", "magazyn"
    )
    a11y_source = result["sources"][3]
    a11y_items = ok("search_schedule", {"search_id": result["search_id"], "source": a11y_source, "day": DAY1})["items"]
    assert a11y_items[0]["accessibility"] == ["N", "JM"]
    missing = ok("search_schedule", {"search_id": result["search_id"], "source": tv, "day": DAY2})
    assert missing["items"] == []


def test_kinds_from_saved_filters_and_page_size(hub):
    hub.rows = basic_rows()
    ok("set_settings", {"search_kind_filters": {"archive": False, "radio": False}})
    result = ok("search", {"query": "wiadomości"})
    assert result["kinds"] == ["tv", "tv_accessibility"]
    assert result["page_size"] == 200
    assert hub.search_payloads[-1]["kinds"] == ["tv", "tv_accessibility"]
    assert hub.search_payloads[-1]["limit"] == 200
    # Żaden typ zaznaczony = wszystkie (`_UiFilters.selected`).
    ok("set_settings", {"search_kind_filters": {"tv": False, "radio": False, "tv_accessibility": False, "archive": False}})
    assert ok("search", {"query": "x"})["kinds"] == ["tv", "radio", "tv_accessibility", "archive"]
    # Jawne typy w argumencie mają pierwszeństwo; pusta lista = wszystkie.
    assert ok("search", {"query": "x", "kinds": ["radio"]})["kinds"] == ["radio"]
    assert ok("search", {"query": "x", "kinds": []})["page_size"] == 100


@pytest.mark.parametrize("kinds", ["tv", ["tv", "telegazeta"], [1]])
def test_bad_kinds(hub, kinds):
    assert error("search", {"query": "x", "kinds": kinds})["code"] == "bad_args"


def tv_rows(count: int, *, start_id: int = 1000) -> list[dict]:
    return [
        hub_row(start_id - i, "tv", "teleman", "TVP-1", "TVP 1", DAY1, f"{i // 60 % 24:02d}:{i % 60:02d}",
                f"Mecz {i:03d}")
        for i in range(count)
    ]


def test_cursor_paging_merges_and_stops_when_page_not_full(hub):
    hub.rows = tv_rows(250)
    first = ok("search", {"query": "mecz", "kinds": ["tv"]})
    assert first["count"] == 200
    assert first["has_more"] is True and first["can_load_more"] is True
    assert first["cursor"] == 801  # najmniejsze item_id strony
    assert first["status_text"] == "Wyniki (online): 200 • następna strona"
    more = ok("search_more", {"search_id": first["search_id"]})
    assert hub.search_payloads[-1]["cursor"] == 801
    assert more["count"] == 250
    assert more["has_more"] is False and more["cursor"] == 751
    assert more["status_text"] == "Wyniki (online): 250"
    # Bez następnej strony „Pokaż więcej” nic nie pobiera.
    requests_before = len(hub.search_payloads)
    assert ok("search_more", {"search_id": first["search_id"]})["count"] == 250
    assert len(hub.search_payloads) == requests_before


def test_full_page_without_item_ids_has_no_more(hub):
    rows = tv_rows(200)
    for row in rows:
        row["item_id"] = None
    hub.rows = rows
    # Atrapa sortuje po item_id, więc dla tego testu podstawiamy stronę wprost.
    hub.web.route(f"{HUB}/search", lambda _u, _p: rows, method="POST")
    result = ok("search", {"query": "mecz", "kinds": ["tv"]})
    assert (result["count"], result["cursor"], result["has_more"]) == (200, None, False)


def test_more_pages_are_deduplicated(hub, web):
    pages = iter(
        [
            [hub_row(10, "tv", "t", "A", "A", DAY1, "10:00", "Film")] * 1 + tv_rows(199, start_id=500),
            [hub_row(3, "tv", "t", "A", "A", DAY1, "10:00", "FILM"), hub_row(2, "tv", "t", "A", "A", DAY1, "11:00", "Film")],
        ]
    )
    web.route(f"{HUB}/search", lambda _u, _p: next(pages), method="POST")
    first = ok("search", {"query": "film", "kinds": ["tv"]})
    assert first["count"] == 200 and first["has_more"] is True
    more = ok("search_more", {"search_id": first["search_id"]})
    # „FILM” o tej samej godzinie, stacji i dniu to duplikat „Film” (porównanie bez wielkości liter).
    assert more["count"] == 201


def test_unit_paging_rules():
    def result(item_id):
        return SearchResult("tv", "t", "A", "A", date(2026, 12, 8), "10:00", f"T{item_id}", item_id=item_id)

    assert next_page_state([result(5), result(3), result(None)], 3) == (3, True)
    assert next_page_state([result(5), result(3)], 3) == (3, False)
    assert next_page_state([result(None)] * 3, 3) == (None, False)
    merged = merge_results([result(5)], [result(5), result(4)])
    assert [r.item_id for r in merged] == [5, 4]


def test_first_page_error_falls_back_to_local_index(hub, web):
    # Lokalny indeks zasilany przeglądaniem (jak na desktopie).
    source = Source(ProviderId("teleman"), SourceId("TVP-1"), "TVP 1")
    item = ScheduleItem(ProviderId("teleman"), source, date(2026, 12, 8), time(19, 30), None, "Wiadomości", None, None, None)
    bridge._runtime.search_index.add_items("tv", [item])
    hub.search_error = requests.ConnectionError("brak sieci")
    result = ok("search", {"query": "wiadomości"})
    assert result["mode"] == "local"
    assert result["warning"] == "Nie udało się połączyć z serwerem wyszukiwania."
    assert result["status_text"] == "Wyniki (lokalnie): 1 • Nie udało się połączyć z serwerem wyszukiwania."
    assert result["can_load_more"] is False and result["cursor"] is None
    assert [s["name"] for s in result["sources"]] == ["TVP 1"]
    items = ok("search_schedule", {"search_id": result["search_id"], "source": result["sources"][0], "day": DAY1})["items"]
    assert [(i["start"], i["title"], i["kind_label"]) for i in items] == [("19:30", "Wiadomości", "Telewizja")]


def test_local_fallback_without_results(hub):
    hub.search_error = 500
    result = ok("search", {"query": "nic takiego"})
    assert result["mode"] == "local"
    assert result["count"] == 0
    assert result["status_text"] == "Brak wyników (w pobranych danych)."
    assert result["warning"] == "Serwis zwrócił błąd HTTP 500: błąd po stronie serwisu, spróbuj później."


def test_no_api_key_falls_back_to_local(initialized, web):
    web.route(f"{HUB}/register", "{}", method="POST", status=500)
    result = ok("search", {"query": "x"})
    assert result["mode"] == "local"
    assert result["warning"] == "Brak klucza API."


def test_online_without_results(hub):
    result = ok("search", {"query": "nic"})
    assert result["mode"] == "online"
    assert result["status_text"] == "Brak wyników (online)."


def test_revoked_key_is_registered_again(hub):
    hub.rows = basic_rows()
    ok("search", {"query": "wiadomości"})
    hub.api_key = "klucz-testowy-0002"  # serwer unieważnił stary klucz
    result = ok("search", {"query": "wiadomości"})
    assert result["mode"] == "online"
    assert len(hub.registrations) == 2


def test_more_page_error_is_method_error_and_keeps_results(hub):
    hub.rows = tv_rows(250)
    first = ok("search", {"query": "mecz", "kinds": ["tv"]})
    hub.search_error = requests.Timeout("za długo")
    hub.search_error_after = len(hub.search_payloads)
    err = error("search_more", {"search_id": first["search_id"]})
    assert err["code"] == "network"
    assert err["message"] == "Przekroczono czas oczekiwania na serwer wyszukiwania."
    hub.search_error = None
    assert ok("search_more", {"search_id": first["search_id"]})["count"] == 250


def test_unknown_search_id_and_session_limit(hub):
    assert error("search_more", {"search_id": "search-9"})["code"] == "search_not_found"
    for _ in range(9):
        ok("search", {"query": "x"})
    err = error("search_schedule", {"search_id": "search-1", "source": {"provider_id": "a", "id": "b", "name": "c"}, "day": DAY1})
    assert err["code"] == "search_not_found"
    assert err["message"] == "Wyniki tego wyszukiwania wygasły. Wyszukaj ponownie."
    assert ok("search_more", {"search_id": "search-9"})["search_id"] == "search-9"


# --- szczegóły ------------------------------------------------------------------


def search_item(**changes) -> dict:
    item = {
        "provider_id": "teleman",
        "source": {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1 (Telewizja)"},
        "day": DAY1,
        "start": "19:30",
        "end": None,
        "title": "Wiadomości",
        "subtitle": "magazyn",
        "details_ref": "/tv/Wiadomosci-1",
        "details_summary": "Serwis informacyjny.",
        "accessibility": ["AD", "N"],
        "kind": "tv",
        "kind_label": "Telewizja",
    }
    item.update(changes)
    return item


def test_details_order_server_summary_subtitle_none(hub, web):
    hub.details[("teleman", "/tv/Wiadomosci-1")] = "Pełny opis z serwera."
    assert ok("search_details", {"item": search_item()}) == {"text": "Pełny opis z serwera.", "source": "server"}
    details_request = next(r for r in web.requests if r.url == f"{HUB}/details")
    assert details_request.json == {"provider_id": "teleman", "details_ref": "/tv/Wiadomosci-1"}
    # 404 na serwerze → skrót.
    assert ok("search_details", {"item": search_item(details_ref="/tv/Inne")}) == {
        "text": "Serwis informacyjny.", "source": "summary"
    }
    # Bez skrótu → podtytuł i udogodnienia.
    assert ok("search_details", {"item": search_item(details_ref=None, details_summary=None)}) == {
        "text": "magazyn\nUdogodnienia: audiodeskrypcja, napisy", "source": "local"
    }
    assert ok("search_details", {"item": search_item(details_ref=None, details_summary=None, subtitle=None, accessibility=[])}) == {
        "text": "Brak szczegółów.", "source": "none"
    }


def test_details_server_error_is_not_an_error(initialized, web):
    # Bez trasy /register i /details: błąd połączenia, a wynik ze skrótu (jak na desktopie).
    assert ok("search_details", {"item": search_item()})["text"] == "Serwis informacyjny."


def test_grouping_sorts_sources_by_name_and_labels_duplicates():
    def r(pid, sid, name, kind, day="2026-12-08", start="10:00", title="T"):
        return SearchResult(kind, pid, sid, name, date.fromisoformat(day), start, title)

    grouped = GroupedResults.build([
        r("b", "1", "beta", "radio"),
        r("a", "1", "Alfa", "tv"),
        r("c", "1", "ALFA", "archive", day="2026-12-09"),
        r("a", "1", "Alfa", "tv", start="", title="bez godziny"),
    ])
    # Sortowanie po etykiecie z dopiskiem typu, bez wielkości liter (jak `set_results`).
    assert [s.name for s in grouped.sources] == ["ALFA (Archiwum)", "Alfa (Telewizja)", "beta"]
    items = grouped.items_by_pair[("a", "1", date(2026, 12, 8))]
    assert [it.title for it in items] == ["bez godziny", "T"]  # brak godziny = przed innymi
    assert [s.name for s in grouped.sources_by_day[date(2026, 12, 8)]] == ["Alfa (Telewizja)", "beta"]


def test_counts_per_station_day_and_station_in_day(hub):
    """Krok 20 („Pokaż więcej” w trzecim teście): liczby wyników przy stacjach i dniach."""
    hub.rows = basic_rows()
    result = ok("search", {"query": "wiadomości"})
    counts = {s["name"]: s["count"] for s in result["sources"]}
    assert counts == {
        "Polskie Radio Jedynka": 1,
        "TVP 1 (Archiwum)": 1,
        "TVP 1 (Telewizja)": 2,
        "TVP 1 (TV z udogodnieniami)": 1,
    }
    assert sum(counts.values()) == result["count"]
    assert [(d["day"], d["count"]) for d in result["days"]] == [("1995-03-01", 1), (DAY1, 3), (DAY2, 1)]
    day1 = result["days"][1]
    assert [(s["name"], s["count"]) for s in day1["sources"]] == [("TVP 1 (Telewizja)", 2), ("TVP 1 (TV z udogodnieniami)", 1)]
    # `search_schedule` bez zmian: stacja bez liczby.
    tv = result["sources"][2]
    pair = ok("search_schedule", {"search_id": result["search_id"], "source": tv, "day": DAY1})
    assert "count" not in pair["source"] and pair["count"] == 2
