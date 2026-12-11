"""Telewizja poza zwykłą ramówką: „Teraz w TV”, kategorie stacji, sport na żywo.

Jak w wersji desktop (`gui/main_frame.py`), dane pochodzą z wbudowanego w rdzeń
`TelemanProvider` (`Runtime.teleman_provider`), a nie z paczek dostawców:
`TvTab(now_tv_provider=teleman, category_provider=teleman)`.

Wzory:

- `gui/now_tv_dialog.py` — okno „Teraz w TV”: status „Teraz”/„Za chwilę”, liczniki,
  `format_now_tv_item`, reguła odrzucania opisu równego tytułowi lub podtytułowi;
- `TvTab` w `gui/schedule_tabs.py` — widok „wg kategorii” (kategorie i dni z Teleman,
  ramówki i szczegóły z `category_provider`, czyli z Teleman bez cache ramówek)
  oraz filtr „Pokaż tylko programy na żywo” w kategorii `sport`: lista stacji i dni
  pochodzi wtedy z transmisji, a ramówka stacji i dnia jest wycinkiem tej listy.

Ostatnia lista transmisji jest pamiętana jak w zakładce desktopu (pamięć list,
`listings.py`), żeby wycinki ramówek nie pobierały jej od nowa.
"""

from __future__ import annotations

from datetime import date
from typing import Any

from tvguide_app.core.models import NowTvItem, ProviderId, ScheduleItem, Source

from programista_bridge import clock, full_day, past_days
from programista_bridge.codec import (
    bool_arg,
    date_arg,
    item_from_json,
    item_to_json,
    object_arg,
    optional_text,
    required_text,
    source_from_json,
    source_to_json,
    str_arg,
    time_from_json,
    time_to_json,
)
from programista_bridge.errors import BAD_ARGS, BridgeError
from programista_bridge.registry import method

SPORT_CATEGORY_ID = "sport"
LIVE_SPORT_MEMO = "live_sport"

# Teksty okna „Teraz w TV” (`gui/now_tv_dialog.py`).
NOW_TV_EMPTY = "Teleman.pl nie zwrócił żadnych programów."
NOW_TV_UNKNOWN_ERROR = "Nieznany błąd. Sprawdź połączenie z internetem i spróbuj ponownie."
# Teksty widoku kategorii (`TvTab`).
CATEGORIES_EMPTY = "Teleman.pl nie zwrócił żadnych kategorii kanałów."
LIVE_SPORT_EMPTY = "Teleman.pl nie zwrócił transmisji na żywo."
LIVE_SPORT_PAIR_EMPTY = "Brak transmisji na żywo dla wybranego kanału i dnia."


def _methods():
    from programista_bridge import methods  # cykl importów: methods importuje bridge

    return methods


def _tv_source_json(rt: Any, source: Source) -> dict[str, Any]:
    methods = _methods()
    return methods._source_json(rt, methods.KINDS["tv"], source)  # noqa: SLF001


# --- Teraz w TV -----------------------------------------------------------------


def _format_time(value: Any) -> str:
    return value.strftime("%H:%M") if value else ""


def format_now_tv_item(item: NowTvItem) -> str:
    """Kopia `format_now_tv_item` z `gui/now_tv_dialog.py` (moduł GUI importuje wx)."""
    status = "Emitowany teraz" if item.is_current else "Rozpocznie się za chwilę"
    start = _format_time(item.start_time) or "brak danych"
    end = _format_time(item.end_time) or "brak danych"
    lines = [
        f"Status: {status}",
        f"Stacja: {item.source.name}",
        f"Czas: {start}–{end}",
        f"Tytuł: {item.title}",
    ]
    if item.subtitle:
        lines.append(f"Rodzaj lub opis: {item.subtitle}")
    return "\n".join(lines)


def now_item_to_json(item: NowTvItem) -> dict[str, Any]:
    return {
        "provider_id": str(item.provider_id),
        "source": source_to_json(item.source),
        "start": time_to_json(item.start_time),
        "end": time_to_json(item.end_time),
        "title": item.title,
        "subtitle": item.subtitle,
        "details_ref": item.details_ref,
        "is_current": item.is_current,
        # Kolumna „Status” okna desktopu.
        "status": "Teraz" if item.is_current else "Za chwilę",
        # Panel szczegółów przed pobraniem opisu (`format_now_tv_item`).
        "summary": format_now_tv_item(item),
    }


def now_item_from_json(value: Any) -> NowTvItem:
    if not isinstance(value, dict):
        raise BridgeError(BAD_ARGS, "Argument „item” musi być obiektem pozycji „Teraz w TV”.")
    title = value.get("title")
    if not isinstance(title, str):
        raise BridgeError(BAD_ARGS, "Pole „title” w „item” musi być tekstem.")
    is_current = value.get("is_current")
    if not isinstance(is_current, bool):
        raise BridgeError(BAD_ARGS, "Pole „is_current” w „item” musi być wartością logiczną.")
    return NowTvItem(
        provider_id=ProviderId(required_text(value, "provider_id", "item")),
        source=source_from_json(value.get("source"), "item.source"),
        start_time=time_from_json(value, "start"),
        end_time=time_from_json(value, "end"),
        title=title,
        subtitle=optional_text(value, "subtitle", "item"),
        details_ref=optional_text(value, "details_ref", "item"),
        is_current=is_current,
    )


@method("now_tv", network=True, summary="Programy emitowane teraz i za chwilę (Teleman.pl).")
def now_tv(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    force = bool_arg(args, "force_refresh", False)
    provider = rt.teleman_provider
    items = _methods().provider_call(
        lambda: provider.get_now_schedule(force_refresh=force),
        friendly_empty=NOW_TV_UNKNOWN_ERROR,
    )
    current_count = sum(1 for item in items if item.is_current)
    return {
        "count": len(items),
        "current_count": current_count,
        "upcoming_count": len(items) - current_count,
        # Pasek stanu okna desktopu po wczytaniu.
        "status_text": f"Załadowano programy: {len(items)}. Emitowane teraz: {current_count}.",
        "empty_message": NOW_TV_EMPTY if not items else None,
        "items": [now_item_to_json(item) for item in items],
    }


@method("now_tv_details", network=True, summary="Opis pozycji „Teraz w TV”.")
def now_tv_details(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    item = now_item_from_json(args.get("item"))
    force = bool_arg(args, "force_refresh", False)
    summary = format_now_tv_item(item)
    if not item.details_ref:
        # Bez odnośnika desktop nie pyta sieci i pokazuje sam skrót.
        return {"summary": summary, "details": None, "text": summary, "fetched": False}
    provider = rt.teleman_provider
    text = _methods().provider_call(
        lambda: provider.get_now_item_details(item, force_refresh=force),
        friendly_empty=NOW_TV_UNKNOWN_ERROR,
    )
    details = str(text or "").strip()
    # `_on_details_loaded`: opis pusty albo równy tytułowi lub podtytułowi to brak opisu
    # (dostawca zwraca wtedy tekst zastępczy).
    local_fallbacks = {item.title.strip(), (item.subtitle or "").strip()}
    if not details or details in local_fallbacks:
        return {"summary": summary, "details": None, "text": summary, "fetched": True}
    return {"summary": summary, "details": details, "text": f"{summary}\n\n{details}", "fetched": True}


# --- kategorie i sport na żywo --------------------------------------------------


@method("tv_categories", network=True, summary="Kategorie stacji i dni widoku „wg kategorii”.")
def tv_categories(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    force = bool_arg(args, "force_refresh", False)
    provider = rt.teleman_provider
    methods = _methods()
    # `_start_category_metadata_load`: kategorie i dni z tego samego dostawcy.
    categories = methods.provider_call(lambda: provider.list_tv_categories(force_refresh=force))
    days = methods.provider_call(lambda: provider.list_days(force_refresh=force))
    today = clock.today()
    return {
        "today": today.isoformat(),
        "count": len(categories),
        "empty_message": CATEGORIES_EMPTY if not categories else None,
        # Dni wszystkich stacji kategorii (poza „sport” z filtrem na żywo).
        "days": [d.isoformat() for d in days],
        # Krok 28: minione dni Teleman.pl (przycisk „Pokaż wcześniejsze dni”, `past_days.py`).
        "earlier_days": [d.isoformat() for d in past_days.teleman_earlier_days(today) if d not in days],
        "categories": [
            {
                "id": category.id,
                "name": category.name,
                "live_filter": category.id == SPORT_CATEGORY_ID,
                "count": len(category.sources),
                "sources": [_tv_source_json(rt, s) for s in category.sources],
            }
            for category in categories
        ],
    }


def _live_sources_and_days(items: list[ScheduleItem]) -> list[tuple[Source, list[date]]]:
    """`_category_sources` i `_category_days_for_source` dla sportu z filtrem na żywo."""
    sources: list[Source] = []
    seen: set[tuple[str, str]] = set()
    for item in items:
        key = (str(item.source.provider_id), str(item.source.id))
        if key in seen:
            continue
        seen.add(key)
        sources.append(item.source)
    out = []
    for source in sources:
        days = sorted(
            {
                item.day
                for item in items
                if item.source.provider_id == source.provider_id and item.source.id == source.id
            }
        )
        out.append((source, days))
    return out


def _fetch_live_sport(rt: Any, *, force: bool) -> list[ScheduleItem]:
    today = clock.today()
    generation = rt.listings.generation()
    provider = rt.teleman_provider
    items = _methods().provider_call(lambda: provider.get_live_sport_schedule(force_refresh=force))
    rt.listings.put(LIVE_SPORT_MEMO, "tv", today, items, generation=generation)
    return items


def _remembered_live_sport(rt: Any, *, force: bool) -> list[ScheduleItem]:
    remembered = None if force else rt.listings.get(LIVE_SPORT_MEMO, "tv", clock.today())
    return remembered if remembered is not None else _fetch_live_sport(rt, force=force)


@method("live_sport", network=True, summary="Transmisje sportowe na żywo (Teleman.pl).")
def live_sport(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    force = bool_arg(args, "force_refresh", False)
    # Jak `_start_live_sport_load`: zawsze pyta Teleman (strony mają cache 60 s).
    items = _fetch_live_sport(rt, force=force)
    return {
        "today": clock.today().isoformat(),
        "count": len(items),
        # Pasek stanu desktopu po wczytaniu i komunikat przy pustej liście.
        "status_text": f"Pobrano transmisje na żywo: {len(items)}.",
        "empty_message": LIVE_SPORT_EMPTY if not items else None,
        # Stacje kategorii „sport” z filtrem na żywo, w kolejności transmisji, z ich dniami.
        "sources": [
            {**_tv_source_json(rt, source), "days": [d.isoformat() for d in days]}
            for source, days in _live_sources_and_days(items)
        ],
        "items": [item_to_json(item) for item in items],
    }


@method("category_schedule", network=True, summary="Ramówka stacji w widoku „wg kategorii”.")
def category_schedule(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    category_id = str_arg(args, "category_id")
    source = source_from_json(args.get("source"))
    day = date_arg(args, "day")
    live_only = bool_arg(args, "live_only", False)
    force = bool_arg(args, "force_refresh", False)
    wants_full_day = bool_arg(args, "full_day", False)
    methods = _methods()
    live = live_only and category_id == SPORT_CATEGORY_ID
    earlier: list[Any] = []
    # Krok 20: wcześniejsze programy dzisiejszej ramówki (jak `get_schedule`); nie przy wycinku
    # transmisji na żywo — ten pochodzi z listy transmisji, nie ze strony stacji.
    station = None if live else full_day.teleman_station("category", source)
    earlier_possible = station is not None and day == clock.today()
    if live:
        # `TvTab._load_schedule` z filtrem na żywo: wycinek listy transmisji.
        items = [
            item
            for item in _remembered_live_sport(rt, force=force)
            if item.day == day
            and item.source.provider_id == source.provider_id
            and item.source.id == source.id
        ]
    else:
        provider = rt.teleman_provider
        items = methods.provider_call(lambda: provider.get_schedule(source, day, force_refresh=force))
        if wants_full_day and station is not None and earlier_possible:
            parsed = methods.provider_call(lambda: full_day.fetch_full_day(rt, station, day, force=force))
            earlier = full_day.earlier_items(items, parsed, source=source, day=day)
            items = earlier + items
    methods.add_to_search_index(rt, "tv", items)
    return {
        "category_id": category_id,
        "live_only": live,
        "source": _tv_source_json(rt, source),
        "day": day.isoformat(),
        "count": len(items),
        "empty_message": LIVE_SPORT_PAIR_EMPTY if live and not items else None,
        "items": [item_to_json(item) for item in items],
        "can_load_earlier": earlier_possible and not wants_full_day,
        "full_day": wants_full_day and earlier_possible,
        "earlier_count": len(earlier),
    }


@method("category_details", network=True, summary="Opis pozycji z widoku „wg kategorii”.")
def category_details(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    item = item_from_json(object_arg(args, "item"))
    force = bool_arg(args, "force_refresh", False)
    provider = rt.teleman_provider
    text = _methods().provider_call(lambda: provider.get_item_details(item, force_refresh=force))
    return {"text": text or ""}

