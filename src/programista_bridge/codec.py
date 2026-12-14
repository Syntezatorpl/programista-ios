"""Argumenty wywołań i kształty JSON obiektów rdzenia (stacja, pozycja ramówki, ulubiona).

Kształty opisuje `docs/ios/bridge-api.md`. Zasada: Swift oddaje mostowi obiekty
stacji i pozycji dokładnie takie, jakie od niego dostał (nadmiarowe pola, np.
`is_favorite`, są pomijane), więc most nie musi niczego pamiętać między wywołaniami.
"""

from __future__ import annotations

import json
from datetime import date, time
from typing import Any

from tvguide_app.core.favorites import FavoriteEntry, FavoriteRef, encode_favorite_source_id
from tvguide_app.core.models import AccessibilityFeature, ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.util import parse_time_hhmm

from programista_bridge.errors import BAD_ARGS, BridgeError

ACCESSIBILITY_FEATURES: tuple[AccessibilityFeature, ...] = ("AD", "JM", "N")

# Prefiksy nazw stacji w ulubionych — jak `FavoritesProvider._entry_to_source` w rdzeniu
# (test `test_favorite_source_matches_core_provider` pilnuje zgodności).
FAVORITE_NAME_PREFIX = {"tv": "TV: ", "radio": "Radio: "}

# Szczegóły pozycji bez żadnego opisu — archiwum i wyniki wyszukiwania, jak na desktopie.
NO_DETAILS = "Brak szczegółów."


# --- argumenty ------------------------------------------------------------------


def parse_args(args_json: str | None) -> dict[str, Any]:
    if args_json is None or not str(args_json).strip():
        return {}
    try:
        args = json.loads(args_json)
    except json.JSONDecodeError as e:
        raise BridgeError(BAD_ARGS, f"Nieprawidłowy JSON argumentów: {e}") from e
    if not isinstance(args, dict):
        raise BridgeError(BAD_ARGS, "Argumenty muszą być obiektem JSON.")
    return args


def str_arg(args: dict[str, Any], name: str, *, required: bool = True) -> str | None:
    value = args.get(name)
    if value is None or (isinstance(value, str) and not value.strip()):
        if required:
            raise BridgeError(BAD_ARGS, f"Brak argumentu „{name}”.")
        return None
    if not isinstance(value, str):
        raise BridgeError(BAD_ARGS, f"Argument „{name}” musi być tekstem.")
    return value


def bool_arg(args: dict[str, Any], name: str, default: bool) -> bool:
    value = args.get(name, default)
    if not isinstance(value, bool):
        raise BridgeError(BAD_ARGS, f"Argument „{name}” musi być wartością logiczną.")
    return value


def date_from_json(value: Any, name: str) -> date:
    if not isinstance(value, str) or not value.strip():
        raise BridgeError(BAD_ARGS, f"Argument „{name}” musi być datą w formacie RRRR-MM-DD.")
    try:
        return date.fromisoformat(value.strip())
    except ValueError as e:
        raise BridgeError(
            BAD_ARGS, f"Argument „{name}” musi być datą w formacie RRRR-MM-DD, jest „{value}”."
        ) from e


def date_arg(args: dict[str, Any], name: str) -> date:
    if name not in args:
        raise BridgeError(BAD_ARGS, f"Brak argumentu „{name}”.")
    return date_from_json(args[name], name)


def object_arg(args: dict[str, Any], name: str) -> dict[str, Any]:
    value = args.get(name)
    if value is None:
        raise BridgeError(BAD_ARGS, f"Brak argumentu „{name}”.")
    if not isinstance(value, dict):
        raise BridgeError(BAD_ARGS, f"Argument „{name}” musi być obiektem JSON.")
    return value


def required_text(obj: dict[str, Any], key: str, where: str) -> str:
    value = obj.get(key)
    if not isinstance(value, str) or not value.strip():
        raise BridgeError(BAD_ARGS, f"Pole „{key}” w „{where}” musi być niepustym tekstem.")
    return value


def optional_text(obj: dict[str, Any], key: str, where: str) -> str | None:
    value = obj.get(key)
    if value is None:
        return None
    if not isinstance(value, str):
        raise BridgeError(BAD_ARGS, f"Pole „{key}” w „{where}” musi być tekstem albo null.")
    return value


# --- stacja ---------------------------------------------------------------------


def _plain(value: Any) -> str:
    # ProviderId i SourceId to NewType nad str; rdzeń dopuszcza też obiekty z `.value`.
    return str(getattr(value, "value", value))


def source_to_json(source: Source) -> dict[str, Any]:
    return {"provider_id": _plain(source.provider_id), "id": _plain(source.id), "name": source.name}


def source_from_json(value: Any, where: str = "source") -> Source:
    if not isinstance(value, dict):
        raise BridgeError(BAD_ARGS, f"Argument „{where}” musi być obiektem stacji.")
    return Source(
        provider_id=ProviderId(required_text(value, "provider_id", where)),
        id=SourceId(required_text(value, "id", where)),
        # Nazwa jest potrzebna dostawcom (np. Polskie Radio wybiera kanał po nazwie,
        # ulubione zdejmują z niej prefiks „TV: ”/„Radio: ”).
        name=required_text(value, "name", where),
    )


# --- pozycja ramówki ------------------------------------------------------------


def time_to_json(value: time | None) -> str | None:
    # Ten sam format co cache ramówek rdzenia (`schedule_cache._encode_schedule_items`).
    return value.strftime("%H:%M") if value else None


def time_from_json(obj: dict[str, Any], key: str, where: str = "item") -> time | None:
    value = obj.get(key)
    if value is None or value == "":
        return None
    parsed = parse_time_hhmm(value) if isinstance(value, str) else None
    if parsed is None:
        raise BridgeError(BAD_ARGS, f"Pole „{key}” w „{where}” musi mieć format GG:MM, jest „{value}”.")
    return parsed


def item_to_json(item: ScheduleItem) -> dict[str, Any]:
    return {
        "provider_id": _plain(item.provider_id),
        "source": source_to_json(item.source),
        "day": item.day.isoformat(),
        "start": time_to_json(item.start_time),
        "end": time_to_json(item.end_time),
        "title": item.title,
        "subtitle": item.subtitle,
        "details_ref": item.details_ref,
        "details_summary": item.details_summary,
        "accessibility": [str(f) for f in item.accessibility] if item.accessibility else [],
    }


def item_from_json(value: Any) -> ScheduleItem:
    if not isinstance(value, dict):
        raise BridgeError(BAD_ARGS, "Argument „item” musi być obiektem pozycji ramówki.")
    raw_features = value.get("accessibility") or []
    if not isinstance(raw_features, list) or any(f not in ACCESSIBILITY_FEATURES for f in raw_features):
        raise BridgeError(
            BAD_ARGS, "Pole „accessibility” w „item” musi być listą wartości AD, JM, N."
        )
    title = value.get("title")
    if not isinstance(title, str):
        raise BridgeError(BAD_ARGS, "Pole „title” w „item” musi być tekstem.")
    return ScheduleItem(
        provider_id=ProviderId(required_text(value, "provider_id", "item")),
        source=source_from_json(value.get("source"), "item.source"),
        day=date_from_json(value.get("day"), "item.day"),
        start_time=time_from_json(value, "start"),
        end_time=time_from_json(value, "end"),
        title=title,
        subtitle=optional_text(value, "subtitle", "item"),
        details_ref=optional_text(value, "details_ref", "item"),
        details_summary=optional_text(value, "details_summary", "item"),
        accessibility=tuple(raw_features),
    )


# --- ulubione -------------------------------------------------------------------


def favorite_ref_to_json(ref: FavoriteRef) -> dict[str, Any]:
    data: dict[str, Any] = {
        "kind": ref.kind,
        "provider_id": ref.provider_id,
        "source_id": ref.source_id,
    }
    if isinstance(ref, FavoriteEntry):
        data["name"] = ref.name
    return data


def favorite_source(entry: FavoriteEntry) -> Source:
    """Stacja rodzaju `favorites` dla wpisu — jak `FavoritesProvider._entry_to_source`."""
    return Source(
        provider_id=ProviderId("favorites"),
        id=SourceId(encode_favorite_source_id(entry)),
        name=f"{FAVORITE_NAME_PREFIX[entry.kind]}{entry.name}",
    )
