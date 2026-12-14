"""Wcześniejsze programy w dzisiejszej ramówce — rozszerzenie spoza wersji desktop.

Spośród dostawców ucina dzisiejszy dzień tylko Teleman.pl: dla dzisiejszej daty strona
stacji (`/program-tv/stacje/<stacja>?date=<dziś>`) zaczyna się od trwającego programu
(„OD TERAZ”), a z `&hour=-1` (przełącznik „CAŁY DZIEŃ”) daje całą dobę; ucięta lista to
dokładnie końcówka pełnej (te same godziny, tytuły, `details_ref`). Jutro i dalsze dni są
od razu pełne. Desktop zachowuje się tak samo (ten sam rdzeń i ta sama paczka `tv`).

Na prośbę (`full_day: true` w `get_schedule` i `category_schedule`) most dokleja przed
zwykłą listą wcześniejsze pozycje doby, bez zmian w rdzeniu i paczkach: całą dobę pobiera
klient HTTP rdzenia z własnym kluczem cache (`ios:teleman:station-full:…`, 1 godzina jak
strona stacji), parsuje niezmieniony parser rdzenia (`parse_teleman_station_schedule`),
a doklejone są tylko pozycje wcześniejsze niż pierwsza pozycja zwykłej listy. Dostają one
stację, dostawcę i dzień pierwszej pozycji zwykłej listy (w zakładce Ulubione — stację
ulubionych), więc szczegóły i przypomnienia działają jak dla pozostałych.
"""

from __future__ import annotations

from dataclasses import replace
from datetime import date
from typing import Any

from tvguide_app.core.favorites import decode_favorite_source_id
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.teleman import TELEMAN_BASE, parse_teleman_station_schedule

from programista_bridge import clock
from programista_bridge.errors import provider_call

TELEMAN_PROVIDER_ID = "teleman"
FULL_DAY_TTL_SECONDS = 60 * 60


def full_day_url(station_id: str, day: date) -> str:
    """Strona stacji z całą dobą (`hour=-1` — przełącznik „CAŁY DZIEŃ” Telemana)."""
    # Identyfikator jak w rdzeniu i paczce (`TelemanProvider.get_schedule`), bez kodowania.
    return f"{TELEMAN_BASE}/program-tv/stacje/{station_id}?date={day.isoformat()}&hour=-1"


def full_day_cache_key(station_id: str, day: date) -> str:
    """Własny klucz — strona ucięta zostaje pod kluczem rdzenia i paczki (`teleman:station:…`)."""
    return f"ios:teleman:station-full:{station_id}:{day.isoformat()}"


def teleman_station(kind: str, source: Source) -> Source | None:
    """Stacja Teleman.pl za stacją rodzaju (`tv`, telewizyjna stacja `favorites`, widok
    kategorii `category`) albo `None`, gdy dostawca nie ucina dzisiejszego dnia (także dla
    każdego innego rodzaju, np. wycinka transmisji na żywo)."""
    if kind == "favorites":
        ref = decode_favorite_source_id(str(source.id))
        if ref is None or ref.kind != "tv":
            return None
        station = Source(provider_id=ProviderId(ref.provider_id), id=SourceId(ref.source_id), name=source.name)
    elif kind in ("tv", "category"):
        station = source
    else:
        return None
    if str(station.provider_id) != TELEMAN_PROVIDER_ID:
        return None
    return station


def can_load_earlier(kind: str, source: Source, day: date, today: date) -> bool:
    """Czy pokazać „Pokaż wcześniejsze programy”: dzisiejsza ramówka stacji Teleman.pl."""
    return day == today and teleman_station(kind, source) is not None


def fetch_full_day(rt: Any, station: Source, day: date, *, force: bool) -> list[Any]:
    """Cała doba stacji jako pozycje parsera rdzenia (`_TelemanParsedItem`)."""
    html = rt.http.get_text(
        full_day_url(str(station.id), day),
        cache_key=full_day_cache_key(str(station.id), day),
        ttl_seconds=FULL_DAY_TTL_SECONDS,
        force_refresh=force,
    )
    return parse_teleman_station_schedule(html)


def earlier_items(
    regular: list[ScheduleItem], full_day: list[Any], *, source: Source, day: date
) -> list[ScheduleItem]:
    """Pozycje całej doby przed pierwszą pozycją zwykłej listy.

    Pierwsza pozycja zwykłej listy jest szukana w całej dobie po godzinie i tytule; gdyby jej
    nie było (strona zmieniła się między pobraniami), granicą jest pierwsza pozycja o godzinie
    nie wcześniejszej niż jej godzina. Pusta zwykła lista — cała doba.
    """
    if regular:
        first = regular[0]
        index = next(
            (i for i, p in enumerate(full_day) if p.start_time == first.start_time and p.title == first.title),
            None,
        )
        if index is None:
            index = next(
                (
                    i
                    for i, p in enumerate(full_day)
                    if p.start_time is None or first.start_time is None or p.start_time >= first.start_time
                ),
                len(full_day),
            )
        template = first
    else:
        index = len(full_day)
        template = ScheduleItem(
            provider_id=ProviderId(TELEMAN_PROVIDER_ID),
            source=source,
            day=day,
            start_time=None,
            end_time=None,
            title="",
            subtitle=None,
            details_ref=None,
            details_summary=None,
        )
    return [
        replace(
            template,
            start_time=p.start_time,
            end_time=p.end_time,
            title=p.title,
            subtitle=p.subtitle,
            details_ref=p.details_ref,
            details_summary=p.summary,
            accessibility=(),
        )
        for p in full_day[:index]
    ]


def with_earlier(
    rt: Any,
    kind: str,
    source: Source,
    day: date,
    items: list[ScheduleItem],
    *,
    requested: bool,
    force: bool,
) -> tuple[list[ScheduleItem], dict[str, Any]]:
    """Ramówka z doklejonymi wcześniejszymi programami (gdy `requested`) i pola wyniku.

    Pola: `can_load_earlier` — czy prośba może coś dołożyć (bez niej), `full_day` — czy lista
    jest pełną dobą, `earlier_count` — ile pozycji doklejono.
    """
    station = teleman_station(kind, source)
    possible = can_load_earlier(kind, source, day, clock.today())
    earlier: list[ScheduleItem] = []
    if requested and possible and station is not None:
        parsed = provider_call(lambda: fetch_full_day(rt, station, day, force=force))
        earlier = earlier_items(items, parsed, source=source, day=day)
    fields = {
        "can_load_earlier": possible and not requested,
        "full_day": requested and possible,
        "earlier_count": len(earlier),
    }
    return earlier + items, fields
