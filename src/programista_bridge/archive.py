"""Zakładka „Programy archiwalne”: rok → miesiąc → dzień → stacja → programy.

Wzór: `ArchiveTab` w `src/tvguide_app/gui/schedule_tabs.py` i funkcja
`_format_archive_item_details`. Dostawca: `Runtime.archive_provider`
(paczka `archive` albo wbudowane archiwum Fandom, z cache ramówek 365 dni).

- Lata od najnowszego (desktop pokazuje `reversed(list_years())`), miesiące 1–12
  z polskimi nazwami w mianowniku.
- Tytuł pozycji na liście: „tytuł — podtytuł” (`_show_schedule`).
- Szczegóły bez sieci: godzina, tytuł z podtytułem, skrót (gdy różny od podtytułu),
  a bez niczego „Brak szczegółów.”.
- Każda pobrana ramówka trafia do lokalnego indeksu wyszukiwania jako `archive`.
"""

from __future__ import annotations

from typing import Any

from tvguide_app.core.models import ScheduleItem
from tvguide_app.core.util import POLISH_MONTHS_NOMINATIVE

from programista_bridge.codec import bool_arg, date_arg, item_to_json, source_from_json, source_to_json
from programista_bridge.errors import BAD_ARGS, BridgeError
from programista_bridge.registry import method

NO_DETAILS = "Brak szczegółów."


def archive_title(item: ScheduleItem) -> str:
    """Kolumna „Tytuł” listy programów archiwalnych (`ArchiveTab._show_schedule`)."""
    return f"{item.title} — {item.subtitle}" if item.subtitle else item.title


def format_archive_item_details(item: ScheduleItem) -> str:
    """Kopia `_format_archive_item_details` z `gui/schedule_tabs.py` (moduł GUI importuje wx)."""
    parts: list[str] = []
    if item.start_time:
        parts.append(item.start_time.strftime("%H:%M"))
    title = item.title
    if item.subtitle:
        title = f"{title} — {item.subtitle}"
    if title:
        parts.append(title)
    if item.details_summary:
        summary = item.details_summary.strip()
        if summary and summary != (item.subtitle or "").strip():
            parts.append(summary)
    return "\n".join([p for p in parts if p]).strip() or NO_DETAILS


def _methods():
    from programista_bridge import methods  # cykl importów: methods importuje bridge

    return methods


def _int_arg(args: dict[str, Any], name: str, low: int, high: int) -> int:
    value = args.get(name)
    if isinstance(value, bool) or not isinstance(value, int):
        raise BridgeError(BAD_ARGS, f"Argument „{name}” musi być liczbą całkowitą.")
    if not low <= value <= high:
        raise BridgeError(BAD_ARGS, f"Argument „{name}” musi być w zakresie {low}–{high}.")
    return value


@method("archive_years", summary="Lata archiwum (od najnowszego) i nazwy miesięcy.")
def archive_years(rt: Any, args: dict[str, Any]) -> dict[str, Any]:  # noqa: ARG001
    provider = rt.archive_provider
    years = _methods().provider_call(provider.list_years)
    ordered = list(reversed(list(years)))
    return {
        "count": len(ordered),
        "years": ordered,
        "months": [{"month": m, "name": POLISH_MONTHS_NOMINATIVE[m]} for m in range(1, 13)],
    }


@method("archive_days_in_month", network=True, summary="Dni archiwum w miesiącu.")
def archive_days_in_month(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    year = _int_arg(args, "year", 1, 9999)
    month = _int_arg(args, "month", 1, 12)
    force = bool_arg(args, "force_refresh", False)
    provider = rt.archive_provider
    days = _methods().provider_call(
        lambda: provider.list_days_in_month(year, month, force_refresh=force)
    )
    return {
        "year": year,
        "month": month,
        "month_name": POLISH_MONTHS_NOMINATIVE[month],
        "count": len(days),
        "days": [d.isoformat() for d in days],
    }


@method("archive_sources_for_day", network=True, summary="Stacje archiwum w danym dniu.")
def archive_sources_for_day(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    day = date_arg(args, "day")
    force = bool_arg(args, "force_refresh", False)
    provider = rt.archive_provider
    sources = _methods().provider_call(lambda: provider.list_sources_for_day(day, force_refresh=force))
    return {
        "day": day.isoformat(),
        "count": len(sources),
        "sources": [source_to_json(s) for s in sources],
    }


@method("archive_schedule", network=True, summary="Programy archiwalne stacji w danym dniu.")
def archive_schedule(rt: Any, args: dict[str, Any]) -> dict[str, Any]:
    source = source_from_json(args.get("source"))
    day = date_arg(args, "day")
    force = bool_arg(args, "force_refresh", False)
    methods = _methods()
    provider = rt.archive_provider
    items = methods.provider_call(lambda: provider.get_schedule(source, day, force_refresh=force))
    # `ArchiveTab._load_schedule`: ramówka archiwalna trafia do lokalnego indeksu.
    methods.add_to_search_index(rt, "archive", items)
    return {
        "source": source_to_json(source),
        "day": day.isoformat(),
        "count": len(items),
        "items": [
            {
                **item_to_json(item),
                "display_title": archive_title(item),
                "details_text": format_archive_item_details(item),
            }
            for item in items
        ],
    }
