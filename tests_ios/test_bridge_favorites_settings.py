"""Ulubione i ustawienia w moście (krok 3).

Format plików `favorites.json` i `settings.json` musi zostać taki jak w wersji
desktop — most zapisuje je wyłącznie przez `FavoritesStore` i `SettingsStore` rdzenia.
"""

from __future__ import annotations

import json
from datetime import date, timedelta
from pathlib import Path

import pytest

from programista_bridge import bridge
from tests_ios.conftest import error, ok
from tests_ios.fakes import AUTHOR_FIXTURES, TELEMAN, teleman_show_html, teleman_station_html

TODAY = date.today()


def iso(offset: int) -> str:
    return (TODAY + timedelta(days=offset)).isoformat()


@pytest.fixture
def stations(initialized, web) -> dict[str, dict]:
    web.route(TELEMAN + "/", (AUTHOR_FIXTURES / "teleman_moje_stacje.html").read_text(encoding="utf-8"))
    tv = {s["name"]: s for s in ok("list_sources", {"kind": "tv"})["sources"]}
    radio = {s["name"]: s for s in ok("list_sources", {"kind": "radio"})["sources"]}
    return {"TVP 1": tv["TVP 1"], "TVN": tv["TVN"], "Jedynka": radio["Jedynka"], "Trójka": radio["Trójka"]}


def favorites_file(initialized) -> Path:
    return Path(initialized["paths"]["favorites_file"])


# --- ulubione -------------------------------------------------------------------


def test_favorites_start_empty(initialized):
    assert ok("favorites_list") == {"count": 0, "favorites": []}
    assert ok("list_sources", {"kind": "favorites"}) == {"kind": "favorites", "count": 0, "sources": []}
    # Bez ulubionych nie ma dni (FavoritesProvider.list_days).
    assert ok("list_days", {"kind": "favorites"})["days"] == []


def test_add_favorites_and_flag_on_stations(stations):
    added = ok("favorite_add", {"kind": "tv", "source": stations["TVP 1"]})
    assert added == {
        "changed": True,
        "is_favorite": True,
        "message": "Dodano do ulubionych: TVP 1",
        "favorite": {"kind": "tv", "provider_id": "teleman", "source_id": "TVP-1", "name": "TVP 1"},
        "count": 1,
    }
    again = ok("favorite_add", {"kind": "tv", "source": stations["TVP 1"]})
    assert (again["changed"], again["message"], again["count"]) == (False, None, 1)
    ok("favorite_add", {"kind": "radio", "source": stations["Jedynka"]})

    tv = {s["name"]: s["is_favorite"] for s in ok("list_sources", {"kind": "tv"})["sources"]}
    assert tv["TVP 1"] is True and tv["TVN"] is False
    radio = {s["name"]: s["is_favorite"] for s in ok("list_sources", {"kind": "radio"})["sources"]}
    assert radio == {"Jedynka": True, "Dwójka": False, "Trójka": False, "Czwórka": False,
                     "Radio Poland": False, "PR24": False}
    # Ta sama informacja przy stacjach z innych metod.
    assert ok("days_for_source", {"kind": "tv", "source": stations["TVP 1"]})["source"]["is_favorite"] is True
    by_day = ok("sources_for_day", {"kind": "radio", "day": iso(0)})["sources"]
    assert [s["name"] for s in by_day if s["is_favorite"]] == ["Jedynka"]


def test_radio_and_tv_favorites_are_separate(stations):
    # Ta sama para dostawca/stacja w TV i w radiu to dwa różne wpisy (klucz zawiera rodzaj).
    ok("favorite_add", {"kind": "radio", "source": stations["Jedynka"]})
    tv_lookalike = {**stations["Jedynka"]}
    assert ok("favorite_add", {"kind": "tv", "source": tv_lookalike})["changed"] is True
    assert ok("favorites_list")["count"] == 2


def test_favorites_kind_lists_prefixed_names(stations):
    ok("favorite_add", {"kind": "tv", "source": stations["TVP 1"]})
    ok("favorite_add", {"kind": "radio", "source": stations["Trójka"]})
    ok("favorite_add", {"kind": "radio", "source": stations["Jedynka"]})
    result = ok("list_sources", {"kind": "favorites"})
    assert [s["name"] for s in result["sources"]] == ["Radio: Jedynka", "Radio: Trójka", "TV: TVP 1"]
    tvp = result["sources"][2]
    assert tvp["provider_id"] == "favorites"
    assert tvp["is_favorite"] is True
    assert tvp["favorite"] == {"kind": "tv", "provider_id": "teleman", "source_id": "TVP-1", "name": "TVP 1"}
    assert json.loads(tvp["id"]) == {"k": "tv", "p": "teleman", "s": "TVP-1"}

    listed = ok("favorites_list")
    assert listed["count"] == 3
    assert [f["source"] for f in listed["favorites"]] == [
        {k: s[k] for k in ("provider_id", "id", "name")} for s in result["sources"]
    ]


def test_favorite_source_matches_core_provider(stations):
    """Kształt stacji ulubionej w moście = `FavoritesProvider.list_sources` rdzenia."""
    from programista_bridge.codec import source_to_json

    ok("favorite_add", {"kind": "tv", "source": stations["TVN"]})
    ok("favorite_add", {"kind": "radio", "source": stations["Trójka"]})
    core = [source_to_json(s) for s in bridge._runtime.favorites_provider.list_sources()]
    assert [f["source"] for f in ok("favorites_list")["favorites"]] == core


def test_favorites_days_are_union_of_tv_and_radio_from_today(stations):
    ok("favorite_add", {"kind": "radio", "source": stations["Jedynka"]})
    # TV: Teleman, 14 dni od dziś; radio: Polskie Radio od dziś → suma = 14 dni od dziś.
    days = ok("list_days", {"kind": "favorites"})["days"]
    assert days == [iso(i) for i in range(14)]
    # Ulubione nie mają dni per dostawca: każda stacja dostaje wszystkie dni (jak FavoritesTab).
    source = ok("list_sources", {"kind": "favorites"})["sources"][0]
    assert ok("days_for_source", {"kind": "favorites", "source": source})["days"] == days
    names = [s["name"] for s in ok("sources_for_day", {"kind": "favorites", "day": iso(13)})["sources"]]
    assert names == ["Radio: Jedynka"]


def test_favorites_schedule_and_details_go_through_delegate(stations, web):
    ok("favorite_add", {"kind": "tv", "source": stations["TVP 1"]})
    fav = ok("list_sources", {"kind": "favorites"})["sources"][0]
    web.route(
        f"{TELEMAN}/program-tv/stacje/TVP-1?date={iso(0)}",
        teleman_station_html([("20:00", "Film", "/tv/Film-9", "Opis filmu.")]),
    )
    web.route(TELEMAN + "/tv/Film-9", teleman_show_html("Dramat."))
    schedule = ok("get_schedule", {"kind": "favorites", "source": fav, "day": iso(0)})
    item = schedule["items"][0]
    assert item["provider_id"] == "favorites"
    assert item["source"] == {k: fav[k] for k in ("provider_id", "id", "name")}
    assert (item["start"], item["title"]) == ("20:00", "Film")
    assert ok("get_details", {"kind": "favorites", "item": item})["text"] == "Opis:\nDramat."
    # Zakładka Ulubione nie dopisuje do indeksu wyszukiwania (search_kind=None na desktopie).
    assert bridge._runtime.search_index.search("film", kinds={"tv", "radio"}) == []


def test_remove_favorite_from_station_and_from_favorites_view(stations):
    ok("favorite_add", {"kind": "tv", "source": stations["TVP 1"]})
    ok("favorite_add", {"kind": "radio", "source": stations["Jedynka"]})

    removed = ok("favorite_remove", {"kind": "tv", "source": stations["TVP 1"]})
    assert removed == {
        "changed": True,
        "is_favorite": False,
        "message": "Usunięto z ulubionych: TVP 1",
        "favorite": {"kind": "tv", "provider_id": "teleman", "source_id": "TVP-1"},
        "count": 1,
    }
    fav = ok("list_sources", {"kind": "favorites"})["sources"][0]
    # Z zakładki Ulubione komunikat zawiera nazwę z prefiksem, jak na desktopie.
    removed = ok("favorite_remove", {"kind": "favorites", "source": fav})
    assert (removed["changed"], removed["message"], removed["count"]) == (
        True, "Usunięto z ulubionych: Radio: Jedynka", 0
    )
    again = ok("favorite_remove", {"kind": "radio", "source": stations["Jedynka"]})
    assert (again["changed"], again["message"]) == (False, None)


def test_favorite_kind_errors(stations):
    fav_like = {"provider_id": "favorites", "id": "nie-json", "name": "TV: X"}
    assert error("favorite_remove", {"kind": "favorites", "source": fav_like})["code"] == "bad_args"
    err = error("favorite_add", {"kind": "favorites", "source": fav_like})
    assert err["code"] == "unsupported"
    assert error("favorite_add", {"kind": "tv"})["code"] == "bad_args"
    assert error("favorite_add", {"kind": "tv_accessibility", "source": fav_like})["code"] == "unsupported"


def test_favorites_file_format_matches_desktop(initialized, stations):
    ok("favorite_add", {"kind": "tv", "source": stations["TVP 1"]})
    ok("favorite_add", {"kind": "radio", "source": stations["Trójka"]})
    path = favorites_file(initialized)
    text = path.read_text(encoding="utf-8")
    assert json.loads(text) == {
        "version": 1,
        "favorites": [
            {"kind": "radio", "provider_id": "polskieradio", "source_id": "Trójka", "name": "Trójka"},
            {"kind": "tv", "provider_id": "teleman", "source_id": "TVP-1", "name": "TVP 1"},
        ],
    }
    assert "Trójka" in text  # bez \u-ucieczek, wcięcie 2 — jak FavoritesStore._save_locked
    assert text.startswith('{\n  "version": 1,')


def test_desktop_favorites_file_is_read(clean_bridge, app_dirs):
    data_dir = Path(app_dirs["data_dir"])
    data_dir.mkdir(parents=True)
    (data_dir / "favorites.json").write_text(
        json.dumps(
            {
                "version": 1,
                "favorites": [
                    {"kind": "tv", "provider_id": "teleman", "source_id": "Polsat", "name": "Polsat"},
                    {"kind": "radio", "provider_id": "rmffm", "source_id": "rmffm", "name": "RMF FM"},
                ],
            },
            ensure_ascii=False,
            indent=2,
        ),
        encoding="utf-8",
    )
    ok("init", app_dirs)
    names = [s["name"] for s in ok("list_sources", {"kind": "favorites"})["sources"]]
    assert names == ["Radio: RMF FM", "TV: Polsat"]


# --- ustawienia -----------------------------------------------------------------


def test_settings_defaults(initialized):
    assert ok("get_settings") == {
        "tv_accessibility_filters": {"ad": True, "jm": True, "n": True},
        "search_kind_filters": {"tv": True, "radio": True, "tv_accessibility": True, "archive": True},
    }


def test_set_settings_merges_and_persists(initialized, app_dirs):
    result = ok("set_settings", {"tv_accessibility_filters": {"jm": False}})
    assert result["tv_accessibility_filters"] == {"ad": True, "jm": False, "n": True}
    result = ok("set_settings", {"search_kind_filters": {"archive": False, "radio": False}})
    assert result == {
        "tv_accessibility_filters": {"ad": True, "jm": False, "n": True},
        "search_kind_filters": {"tv": True, "radio": False, "tv_accessibility": True, "archive": False},
    }
    path = Path(initialized["paths"]["settings_file"])
    assert json.loads(path.read_text(encoding="utf-8")) == {
        "tv_accessibility_filters": {"ad": True, "jm": False, "n": True},
        "search_kind_filters": {"tv": True, "radio": False, "tv_accessibility": True, "archive": False},
    }
    ok("init", {**app_dirs, "reinit": True})
    assert ok("get_settings") == result


@pytest.mark.parametrize(
    "args",
    [
        {"motyw": "ciemny"},
        {"tv_accessibility_filters": {"ad": "tak"}},
        {"tv_accessibility_filters": {"xx": True}},
        {"tv_accessibility_filters": True},
        {"search_kind_filters": {"tv": False}, "tv_accessibility_filters": {"n": 1}},
    ],
)
def test_set_settings_rejects_bad_values_without_saving(initialized, args):
    err = error("set_settings", args)
    assert err["code"] == "bad_args"
    assert ok("get_settings")["search_kind_filters"]["tv"] is True
    assert not Path(initialized["paths"]["settings_file"]).exists()


def test_settings_keep_other_desktop_keys_and_hide_secrets(clean_bridge, app_dirs):
    data_dir = Path(app_dirs["data_dir"])
    data_dir.mkdir(parents=True)
    (data_dir / "settings.json").write_text(
        json.dumps({"hub_install_id": "abc", "hub_api_key": "tajny-klucz"}), encoding="utf-8"
    )
    ok("init", app_dirs)
    settings = ok("get_settings")
    assert "tajny-klucz" not in json.dumps(settings)
    ok("set_settings", {"tv_accessibility_filters": {"ad": False}})
    saved = json.loads((data_dir / "settings.json").read_text(encoding="utf-8"))
    assert saved["hub_install_id"] == "abc"
    assert saved["hub_api_key"] == "tajny-klucz"
    assert saved["tv_accessibility_filters"] == {"ad": False, "jm": True, "n": True}
