"""„Teraz w TV”, kategorie stacji i sport na żywo (krok 4).

Wzory: `gui/now_tv_dialog.py` i `TvTab` w `gui/schedule_tabs.py`. Dane z wbudowanego
`TelemanProvider` z HTML-em podstawionym pod `requests` (`FakeWeb`), w tym próbki
autora `tests/fixtures/teleman_teraz.html`, `teleman_sport_live.html` i
`teleman_moje_stacje.html` (tylko odczyt) — prawdziwe parsowanie, oba warianty parsera.
"""

from __future__ import annotations

from datetime import date, time, timedelta

import pytest

from programista_bridge import bridge
from programista_bridge.television import format_now_tv_item
from tests_ios.conftest import error, ok
from tests_ios.fakes import AUTHOR_FIXTURES, TELEMAN, TV_MODULE, FakeRelease, teleman_show_html, teleman_station_html
from tvguide_app.core.models import NowTvItem, ProviderId, Source, SourceId
from tvguide_app.core.providers.teleman import (
    parse_teleman_now_schedule,
    parse_teleman_sport_schedule,
    parse_teleman_tv_categories,
)

TODAY = date.today()
NOW_URL = TELEMAN + "/teraz"
CATEGORIES_URL = TELEMAN + "/moje-stacje"
SPORT_URL = TELEMAN + "/sport?live=1"


def fixture(name: str) -> str:
    return (AUTHOR_FIXTURES / name).read_text(encoding="utf-8")


def iso(offset: int) -> str:
    return (TODAY + timedelta(days=offset)).isoformat()


def sport_page(rows: str) -> str:
    return f"""
    <table id="sports-listing">
      <tr><th>Data</th><th>Godzina</th><th>Stacja</th><th>Tytuł</th><th>Kategoria</th></tr>
      {rows}
    </table>
    """


def sport_row(day_iso: str, station: str, name: str, start: str, end: str, title: str, slug: str) -> str:
    return f"""
    <tr><td>dziś</td><td>{start}</td>
      <td><a href="/program-tv/stacje/{station}?date={day_iso}">{name}</a></td>
      <td><a class="prog-title" href="/tv/{slug}" data-time="{start}-{end}">{title}</a>
        <em>transmisja</em></td><td>Piłka nożna</td></tr>
    """


LIVE_ROWS = (
    sport_row(iso(0), "TVP-Sport", "TVP Sport", "12:00", "13:30", "Mecz A", "Mecz-A-1")
    + sport_row(iso(1), "TVP-Sport", "TVP Sport", "18:00", "20:00", "Mecz B", "Mecz-B-2")
    + sport_row(iso(0), "Polsat-Sport", "Polsat Sport", "20:30", "22:30", "Mecz C", "Mecz-C-3")
)


# --- Teraz w TV -----------------------------------------------------------------


def test_now_tv_from_author_snapshot(initialized, web):
    html = fixture("teleman_teraz.html")
    web.route(NOW_URL, html)
    result = ok("now_tv")
    expected = parse_teleman_now_schedule(html)
    current = sum(1 for item in expected if item.is_current)
    assert result["count"] == len(expected) > 20
    assert result["current_count"] == current > 0
    assert result["upcoming_count"] == len(expected) - current
    assert result["status_text"] == f"Załadowano programy: {len(expected)}. Emitowane teraz: {current}."
    assert result["empty_message"] is None
    for data, item in zip(result["items"], expected, strict=True):
        assert data["title"] == item.title
        assert data["is_current"] is item.is_current
        assert data["status"] == ("Teraz" if item.is_current else "Za chwilę")
        assert data["summary"] == format_now_tv_item(item)
        assert data["source"] == {"provider_id": "teleman", "id": str(item.source.id), "name": item.source.name}


def test_now_tv_item_shape_and_summary(initialized, web):
    web.route(
        NOW_URL,
        """<table id="now"><tr><th>od 5 minut <span>08:25</span></th><td>
          <div><span class="bar" title="trwa"></span>
          <a class="prog-title" href="/tv/Ostry-Dyzur-1" data-time="8:25-9:25">Ostry dyżur</a>
          | <span class="genre"> serial obyczajowy </span> | <a href="/program-tv/stacje/AXN">AXN</a></div>
        </td></tr><tr><th>za chwilę <span>09:30</span></th><td>
          <div><a class="prog-title" href="/tv/Nadzieja-2" data-time="brak">Nadzieja</a>
          | <a href="/program-tv/stacje/TVP-1">TVP 1</a></div>
        </td></tr></table>""",
    )
    current, upcoming = ok("now_tv")["items"]
    assert current == {
        "provider_id": "teleman",
        "source": {"provider_id": "teleman", "id": "AXN", "name": "AXN"},
        "start": "08:25",
        "end": "09:25",
        "title": "Ostry dyżur",
        "subtitle": "serial obyczajowy",
        "details_ref": "/tv/Ostry-Dyzur-1",
        "is_current": True,
        "status": "Teraz",
        "summary": (
            "Status: Emitowany teraz\nStacja: AXN\nCzas: 08:25–09:25\nTytuł: Ostry dyżur\n"
            "Rodzaj lub opis: serial obyczajowy"
        ),
    }
    # Bez końca i bez rodzaju: „brak danych” i bez wiersza „Rodzaj lub opis”.
    assert upcoming["status"] == "Za chwilę"
    assert upcoming["summary"] == (
        "Status: Rozpocznie się za chwilę\nStacja: TVP 1\nCzas: 09:30–brak danych\nTytuł: Nadzieja"
    )


def test_format_now_tv_item_without_times():
    item = NowTvItem(ProviderId("teleman"), Source(ProviderId("teleman"), SourceId("X"), "X"), None, None, "T", None, None, False)
    assert format_now_tv_item(item) == (
        "Status: Rozpocznie się za chwilę\nStacja: X\nCzas: brak danych–brak danych\nTytuł: T"
    )


def test_now_tv_force_refresh_and_builtin_teleman_with_tv_pack(initialized, web, tmp_path, monkeypatch):
    # Paczka TV nie zmienia źródła „Teraz w TV”: na desktopie to zawsze Teleman z rdzenia.
    FakeRelease(tmp_path / "release", tv_module=TV_MODULE).install(monkeypatch, web)
    ok("update_providers")
    web.route(NOW_URL, fixture("teleman_teraz.html"))
    ok("now_tv")
    ok("now_tv")
    assert web.count(NOW_URL) == 1  # strona „teraz” ma cache 60 s
    ok("now_tv", {"force_refresh": True})
    assert web.count(NOW_URL) == 2


def test_now_tv_changed_page_has_core_message(initialized, web):
    web.route(NOW_URL, "<html><p>Inny układ</p></html>")
    err = error("now_tv")
    assert err["code"] == "provider"
    assert err["message"] == (
        "Nie udało się odczytać sekcji „Teraz w TV” z serwisu Teleman.pl. Układ strony mógł się zmienić."
    )


def test_now_tv_network_error_keeps_teleman_message(initialized, web):
    err = error("now_tv")
    assert err["code"] == "network"
    assert err["message"] == "Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem."


def test_now_tv_error_without_text_uses_dialog_message(initialized, monkeypatch):
    def broken(*, force_refresh=False):  # noqa: ARG001
        raise RuntimeError("  ")

    monkeypatch.setattr(bridge._runtime.teleman_provider, "get_now_schedule", broken)
    err = error("now_tv")
    assert err["code"] == "provider"
    assert err["message"] == "Nieznany błąd. Sprawdź połączenie z internetem i spróbuj ponownie."


def now_item(**changes) -> dict:
    item = {
        "provider_id": "teleman",
        "source": {"provider_id": "teleman", "id": "AXN", "name": "AXN"},
        "start": "08:25",
        "end": "09:25",
        "title": "Ostry dyżur",
        "subtitle": "serial obyczajowy",
        "details_ref": "/tv/Ostry-Dyzur-1",
        "is_current": True,
        "status": "Teraz",
        "summary": "…",
    }
    item.update(changes)
    return item


SUMMARY = (
    "Status: Emitowany teraz\nStacja: AXN\nCzas: 08:25–09:25\nTytuł: Ostry dyżur\n"
    "Rodzaj lub opis: serial obyczajowy"
)


def test_now_tv_details_appends_description(initialized, web):
    web.route(TELEMAN + "/tv/Ostry-Dyzur-1", teleman_show_html("Lekarze z Chicago."))
    result = ok("now_tv_details", {"item": now_item()})
    assert result == {
        "summary": SUMMARY,
        "details": "Opis:\nLekarze z Chicago.",
        "text": SUMMARY + "\n\nOpis:\nLekarze z Chicago.",
        "fetched": True,
    }


def test_now_tv_details_without_link_does_not_use_network(initialized, web):
    result = ok("now_tv_details", {"item": now_item(details_ref=None)})
    assert result == {"summary": SUMMARY, "details": None, "text": SUMMARY, "fetched": False}
    assert web.requests == []


@pytest.mark.parametrize("fallback", ["title", "subtitle"])
def test_now_tv_details_equal_to_title_or_subtitle_is_dropped(initialized, web, fallback):
    # Strona bez opisu: Teleman zwraca wtedy podtytuł albo tytuł — desktop to odrzuca.
    web.route(TELEMAN + "/tv/Ostry-Dyzur-1", "<html><body>bez opisu</body></html>")
    item = now_item() if fallback == "subtitle" else now_item(subtitle=None)
    result = ok("now_tv_details", {"item": item})
    assert result["details"] is None
    assert result["text"] == result["summary"]
    assert web.count("/tv/Ostry-Dyzur-1") == 1


def test_now_tv_details_error_and_force_refresh(initialized, web):
    err = error("now_tv_details", {"item": now_item()})
    assert err["code"] == "network"
    web.route(TELEMAN + "/tv/Ostry-Dyzur-1", teleman_show_html("Opis."))
    ok("now_tv_details", {"item": now_item()})
    ok("now_tv_details", {"item": now_item()})
    assert web.count("/tv/Ostry-Dyzur-1") == 2  # pierwszy raz błąd, potem cache 30 dni
    ok("now_tv_details", {"item": now_item(), "force_refresh": True})
    assert web.count("/tv/Ostry-Dyzur-1") == 3


@pytest.mark.parametrize(
    "item",
    [None, "x", {"title": "T"}, now_item(is_current="tak"), now_item(start="8 rano"), now_item(source={})],
)
def test_now_tv_details_bad_item(initialized, item):
    assert error("now_tv_details", {"item": item})["code"] == "bad_args"


# --- kategorie ------------------------------------------------------------------


def test_tv_categories_from_author_snapshot(initialized, web):
    html = fixture("teleman_moje_stacje.html")
    web.route(CATEGORIES_URL, html)
    result = ok("tv_categories")
    expected = parse_teleman_tv_categories(html)
    assert result["count"] == len(expected) > 3
    assert result["today"] == TODAY.isoformat()
    assert result["days"] == [iso(i) for i in range(14)]  # dni Teleman: dziś + 13
    assert result["empty_message"] is None
    assert [(c["id"], c["name"], c["count"]) for c in result["categories"]] == [
        (c.id, c.name, len(c.sources)) for c in expected
    ]
    sport = next(c for c in result["categories"] if c["id"] == "sport")
    assert sport["live_filter"] is True
    assert all(not c["live_filter"] for c in result["categories"] if c["id"] != "sport")
    assert sport["sources"][0]["provider_id"] == "teleman"
    assert set(sport["sources"][0]) == {"provider_id", "id", "name", "is_favorite"}


def test_tv_categories_mark_favorites_and_use_cache(initialized, web):
    web.route(CATEGORIES_URL, fixture("teleman_moje_stacje.html"))
    first = ok("tv_categories")
    source = first["categories"][0]["sources"][0]
    ok("favorite_add", {"kind": "tv", "source": source})
    again = ok("tv_categories")
    assert again["categories"][0]["sources"][0]["is_favorite"] is True
    assert web.count(CATEGORIES_URL) == 1  # cache 7 dni
    ok("tv_categories", {"force_refresh": True})
    assert web.count(CATEGORIES_URL) == 2


def test_tv_categories_changed_page_has_core_message(initialized, web):
    web.route(CATEGORIES_URL, "<html><body>brak formularza</body></html>")
    err = error("tv_categories")
    assert err["code"] == "provider"
    assert err["message"] == (
        "Nie udało się odczytać kategorii stacji z serwisu Teleman.pl. Układ strony mógł się zmienić."
    )


def test_category_schedule_comes_from_teleman_without_schedule_cache(initialized, web, tmp_path, monkeypatch):
    # Paczka TV jest załadowana, a widok kategorii i tak czyta Teleman z rdzenia.
    FakeRelease(tmp_path / "release", tv_module=TV_MODULE).install(monkeypatch, web)
    ok("update_providers")
    source = {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"}
    url = f"{TELEMAN}/program-tv/stacje/TVP-1?date={iso(0)}"
    web.route(url, teleman_station_html([("06:00", "Kawa czy herbata?", "/tv/Kawa-1", "Poranek.")]))
    args = {"category_id": "popularne", "source": source, "day": iso(0)}
    result = ok("category_schedule", args)
    assert result["live_only"] is False
    assert result["empty_message"] is None
    assert result["source"]["is_favorite"] is False
    assert [i["title"] for i in result["items"]] == ["Kawa czy herbata?"]
    ok("category_schedule", args)
    assert web.count(url) == 1  # cache HTTP Teleman (1 h)
    ok("category_schedule", {**args, "force_refresh": True})
    assert web.count(url) == 2
    # Widok kategorii też zasila lokalny indeks wyszukiwania (rodzaj tv).
    found = bridge._runtime.search_index.search("kawa", kinds={"tv"})
    assert [r.title for r in found] == ["Kawa czy herbata?"]
    # Szczegóły z tego samego dostawcy co ramówka.
    web.route(TELEMAN + "/tv/Kawa-1", teleman_show_html("Magazyn."))
    assert ok("category_details", {"item": result["items"][0]}) == {"text": "Opis:\nMagazyn."}


# --- sport na żywo --------------------------------------------------------------


def test_live_sport_from_author_snapshot(initialized, web):
    html = fixture("teleman_sport_live.html")
    web.route(SPORT_URL, html)
    web.route(SPORT_URL + "&page=2", sport_page(""))  # próbka ma odnośnik do drugiej strony
    result = ok("live_sport")
    expected = parse_teleman_sport_schedule(html, reference_date=TODAY)
    assert result["count"] == len(expected) == 20
    assert result["status_text"] == "Pobrano transmisje na żywo: 20."
    assert result["empty_message"] is None
    assert [i["title"] for i in result["items"]] == [i.title for i in expected]
    # Stacje w kolejności pierwszego wystąpienia, każda ze swoimi dniami.
    order: list[str] = []
    for item in expected:
        if str(item.source.id) not in order:
            order.append(str(item.source.id))
    assert [s["id"] for s in result["sources"]] == order
    for source in result["sources"]:
        days = sorted({i.day.isoformat() for i in expected if str(i.source.id) == source["id"]})
        assert source["days"] == days


def test_live_sport_sources_days_and_schedule_slices(initialized, web):
    web.route(SPORT_URL, sport_page(LIVE_ROWS))
    result = ok("live_sport")
    assert [(s["id"], s["days"]) for s in result["sources"]] == [
        ("TVP-Sport", [iso(0), iso(1)]),
        ("Polsat-Sport", [iso(0)]),
    ]
    tvp_sport = result["sources"][0]
    args = {"category_id": "sport", "source": tvp_sport, "day": iso(1), "live_only": True}
    sliced = ok("category_schedule", args)
    assert sliced["live_only"] is True
    assert [(i["title"], i["start"], i["end"]) for i in sliced["items"]] == [("Mecz B", "18:00", "20:00")]
    assert sliced["empty_message"] is None
    # Wycinek nie pobiera listy transmisji ponownie (pamięć jak w zakładce desktopu).
    assert web.count("sport?live=1") == 1
    empty = ok("category_schedule", {**args, "day": iso(5)})
    assert empty["items"] == []
    assert empty["empty_message"] == "Brak transmisji na żywo dla wybranego kanału i dnia."
    # Transmisje też trafiają do lokalnego indeksu wyszukiwania.
    assert [r.title for r in bridge._runtime.search_index.search("mecz b", kinds={"tv"})] == ["Mecz B"]


def test_live_only_applies_only_to_sport_category(initialized, web):
    web.route(SPORT_URL, sport_page(LIVE_ROWS))
    source = {"provider_id": "teleman", "id": "TVP-Sport", "name": "TVP Sport"}
    web.route(
        f"{TELEMAN}/program-tv/stacje/TVP-Sport?date={iso(0)}",
        teleman_station_html([("12:00", "Mecz A", "/tv/Mecz-A-1", None), ("15:00", "Studio", "/tv/S-1", None)]),
    )
    result = ok("category_schedule", {"category_id": "popularne", "source": source, "day": iso(0), "live_only": True})
    assert result["live_only"] is False
    assert [i["title"] for i in result["items"]] == ["Mecz A", "Studio"]
    assert web.count("sport?live=1") == 0


def test_live_schedule_without_previous_list_fetches_it(initialized, web):
    web.route(SPORT_URL, sport_page(LIVE_ROWS))
    source = {"provider_id": "teleman", "id": "Polsat-Sport", "name": "Polsat Sport"}
    args = {"category_id": "sport", "source": source, "day": iso(0), "live_only": True}
    assert [i["title"] for i in ok("category_schedule", args)["items"]] == ["Mecz C"]
    assert web.count("sport?live=1") == 1
    ok("category_schedule", {**args, "force_refresh": True})
    assert web.count("sport?live=1") == 2


def test_live_sport_empty_and_changed_page(initialized, web):
    web.route(SPORT_URL, sport_page(""))
    result = ok("live_sport")
    assert result["count"] == 0
    assert result["empty_message"] == "Teleman.pl nie zwrócił transmisji na żywo."
    web.route(SPORT_URL, "<html>inny układ</html>")
    err = error("live_sport", {"force_refresh": True})
    assert err["code"] == "provider"
    assert err["message"] == (
        "Nie udało się odczytać listy transmisji sportowych z serwisu Teleman.pl. Układ strony mógł się zmienić."
    )


def test_live_sport_memory_is_cleared_with_cache(initialized, web):
    web.route(SPORT_URL, sport_page(LIVE_ROWS))
    ok("live_sport")
    ok("clear_cache")
    source = {"provider_id": "teleman", "id": "TVP-Sport", "name": "TVP Sport"}
    ok("category_schedule", {"category_id": "sport", "source": source, "day": iso(0), "live_only": True})
    assert web.count("sport?live=1") == 2


@pytest.mark.parametrize(
    "args",
    [
        {"source": {"provider_id": "teleman", "id": "A", "name": "A"}, "day": "2026-12-08"},
        {"category_id": "sport", "day": "2026-12-08"},
        {"category_id": "sport", "source": {"provider_id": "teleman", "id": "A", "name": "A"}, "day": "jutro"},
    ],
)
def test_category_schedule_bad_args(initialized, args):
    assert error("category_schedule", args)["code"] == "bad_args"


def test_category_details_needs_item(initialized):
    assert error("category_details", {})["code"] == "bad_args"


def test_now_item_times_are_minutes(initialized, web):
    web.route(
        NOW_URL,
        """<table id="now"><tr><th>od 1 minuty <span>23.55</span></th><td><div>
          <a data-time="23.55 – 1:15" href="/tv/Nocny-Film-123">Nocny film</a>
          <a href="/program-tv/stacje/Kino-TV">Kino TV</a></div></td></tr></table>""",
    )
    [item] = ok("now_tv")["items"]
    assert (item["start"], item["end"]) == ("23:55", "01:15")
    assert item["is_current"] is True  # nagłówek „od …”
    assert time(23, 55).strftime("%H:%M") == item["start"]
