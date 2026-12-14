"""Błędy mostu: kody, polskie komunikaty i mapowanie wyjątków.

Każdy błąd wraca do Swifta jako `{"code": …, "message": …}`; `message` jest po
polsku i nadaje się do pokazania użytkownikowi oraz do odczytania przez VoiceOver.
Pełna lista kodów: `ERROR_CODES` i `docs/ios/bridge-api.md`.

Zasada komunikatów: krótkie zdanie dobrane do przyczyny (brak połączenia, przekroczony
czas, błąd HTTP z kodem, błąd bezpiecznego połączenia, inny błąd sieci, zmiana strony
serwisu, baza danych, plik, błąd aplikacji), bez adresów, nazw klas i tekstu wyjątku —
inaczej niż desktop, który pokazuje w panelu szczegółów surowy tekst wyjątku
(`str(wyjątek)`), np. „HTTPSConnectionPool(host=…): Max retries exceeded…”. Zostają
polskie komunikaty napisane celowo przez rdzeń, paczki dostawców i most (np. Teleman:
„Nie udało się połączyć z serwisem Teleman.pl…”) — `is_user_message`. Treść techniczna
zostaje w polach `type` i `details` (ślad stosu), a most zapisuje ją w logu, który
trafia do zgłoszeń.
"""

from __future__ import annotations

import errno
import http.client
import json
import re
import socket
import sqlite3
import ssl
import traceback
import urllib.error
from collections.abc import Callable
from typing import Any, TypeVar

BAD_ARGS = "bad_args"
UNKNOWN_METHOD = "unknown_method"
NOT_INITIALIZED = "not_initialized"
UNSUPPORTED = "unsupported"
NETWORK = "network"
PROVIDER = "provider"
PROVIDER_PACK = "provider_pack"
STORAGE = "storage"
IO = "io"
INTERNAL = "internal"
SELFTEST_FAILED = "selftest_failed"
INVALID_INPUT = "invalid_input"
A11Y_INDEX_NOT_READY = "a11y_index_not_ready"
JOB_NOT_FOUND = "job_not_found"
SEARCH_NOT_FOUND = "search_not_found"

# Kod → znaczenie (dokumentacja; test pilnuje zgodności z bridge-api.md).
ERROR_CODES: dict[str, str] = {
    BAD_ARGS: "Nieprawidłowe argumenty wywołania (błąd po stronie aplikacji).",
    UNKNOWN_METHOD: "Nieznana metoda mostu.",
    NOT_INITIALIZED: "Most nie jest zainicjowany; najpierw trzeba wywołać init.",
    UNSUPPORTED: "Rodzaj ramówki lub operacja nie jest obsługiwana.",
    INVALID_INPUT: "Dane wpisane przez użytkownika są niepełne (np. pusty tytuł zgłoszenia).",
    A11Y_INDEX_NOT_READY: "Indeks udogodnień nie jest gotowy; najpierw a11y_index_start.",
    JOB_NOT_FOUND: "Nieznane albo usunięte zadanie w tle.",
    SEARCH_NOT_FOUND: "Nieznane albo wygasłe wyszukiwanie; trzeba wyszukać ponownie.",
    NETWORK: "Błąd sieci: brak połączenia, przekroczony czas albo błąd HTTP serwisu.",
    PROVIDER: "Dostawca nie poradził sobie z odpowiedzią serwisu (np. zmiana strony).",
    PROVIDER_PACK: "Błąd paczki dostawców (format, suma SHA-256, zgodność wersji).",
    STORAGE: "Błąd bazy SQLite (cache albo indeks wyszukiwania).",
    IO: "Błąd odczytu lub zapisu pliku.",
    INTERNAL: "Nieoczekiwany błąd mostu.",
    SELFTEST_FAILED: "Test własny mostu wykrył niezgodność.",
}

# --- komunikaty dla użytkownika ------------------------------------------------------

NETWORK_CONNECTION_MESSAGE = "Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem."
NETWORK_TIMEOUT_MESSAGE = "Przekroczono czas oczekiwania na odpowiedź serwisu."
NETWORK_TLS_MESSAGE = "Nie udało się nawiązać bezpiecznego połączenia z serwisem."
NETWORK_OTHER_MESSAGE = "Nie udało się pobrać danych z serwisu."
PROVIDER_MESSAGE = "Nie udało się odczytać danych z serwisu. Układ strony mógł się zmienić."
PACK_NEWER_APP_MESSAGE = "Paczka dostawców wymaga nowszej wersji aplikacji."
PACK_INCOMPATIBLE_MESSAGE = "Paczka dostawców nie pasuje do tej wersji aplikacji."
PACK_DAMAGED_MESSAGE = "Pobrana paczka dostawców jest uszkodzona."
PACK_FORMAT_MESSAGE = "Paczka dostawców ma nieprawidłowy format."
PACK_LOAD_MESSAGE = "Nie udało się wczytać paczki dostawców."
STORAGE_MESSAGE = "Nie udało się odczytać lub zapisać bazy danych aplikacji."
IO_NO_SPACE_MESSAGE = "Za mało wolnego miejsca w pamięci telefonu."
IO_ACCESS_MESSAGE = "Brak dostępu do pliku aplikacji."
IO_MESSAGE = "Nie udało się odczytać lub zapisać pliku aplikacji."
INTERNAL_MESSAGE = "Nieoczekiwany błąd aplikacji. Spróbuj ponownie, a jeśli błąd się powtórzy, zgłoś go."


def http_error_message(status: int | None) -> str:
    """„Serwis zwrócił błąd HTTP 404: strony nie znaleziono.” — kod i krótkie wyjaśnienie."""
    if status is None:
        return "Serwis zwrócił błąd HTTP."
    if status in (404, 410):
        reason = "strony nie znaleziono"
    elif status in (401, 403):
        reason = "odmowa dostępu"
    elif status == 429:
        reason = "zbyt wiele zapytań, spróbuj później"
    elif 500 <= status <= 599:
        reason = "błąd po stronie serwisu, spróbuj później"
    else:
        return f"Serwis zwrócił błąd HTTP {status}."
    return f"Serwis zwrócił błąd HTTP {status}: {reason}."


class BridgeError(Exception):
    """Błąd z kodem i komunikatem po polsku, zwracany do Swifta bez śladu stosu."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        self.code = code
        self.message = message


class ProviderFailure(Exception):
    """Opakowanie wyjątku zgłoszonego przez dostawcę (kod rdzenia albo paczki).

    Odróżnia błąd dostawcy (`provider`, `network`) od błędu samego mostu (`internal`).
    Okno „Teraz w TV” na desktopie pokazuje błąd przez `_friendly_error_message`:
    białe znaki zwinięte do spacji, a bez opisu własny tekst. `friendly_empty`
    włącza to zachowanie i podaje ten tekst.
    """

    def __init__(self, original: BaseException, *, friendly_empty: str | None = None) -> None:
        super().__init__(str(original))
        self.original = original
        self.friendly_empty = friendly_empty


T = TypeVar("T")


def provider_call(fn: Callable[[], T], *, friendly_empty: str | None = None) -> T:
    """Wywołanie kodu dostawcy: jego wyjątki stają się błędami `provider`/`network`."""
    try:
        return fn()
    except BridgeError:
        raise
    except Exception as e:  # noqa: BLE001 - każdy błąd dostawcy wraca do Swifta jako JSON
        raise ProviderFailure(e, friendly_empty=friendly_empty) from e


# --- rozpoznawanie komunikatów napisanych dla użytkownika -----------------------------

_POLISH_LETTERS = frozenset("ąćęłńóśźżĄĆĘŁŃÓŚŹŻ")
# Częste polskie słowa w komunikatach bez polskich liter („Nie znaleziono strony dnia
# w archiwum.”, „Brak klucza API.”). Celowo bez słów, które bywają angielskie.
_POLISH_WORDS = frozenset({"nie", "brak", "jest", "w", "z", "na", "dla", "lub", "oraz"})
# Ślady treści technicznej: adresy, numery błędów systemu, nazwy klas `urllib3`,
# ślad stosu, opisy błędów Pythona, znaczniki HTML, adresy pamięci.
_TECHNICAL = re.compile(
    r"://|Errno|Traceback|ConnectionPool|Caused by|NoneType|object has no attribute"
    r"|\bline \d+|<[A-Za-z/!]|\b0x[0-9a-fA-F]{4,}"
)
_MAX_USER_MESSAGE = 300
# Wyjątki z błędów programu, nie z opisu sytuacji: ich tekst nigdy nie jest komunikatem.
_PROGRAMMING_ERRORS: tuple[type[BaseException], ...] = (
    AttributeError,
    KeyError,
    IndexError,
    TypeError,
    NameError,
    ImportError,
    AssertionError,
    ArithmeticError,
    RecursionError,
    NotImplementedError,
    UnicodeError,
    json.JSONDecodeError,
)


def _collapsed(text: str) -> str:
    return " ".join(text.split())


def is_user_message(text: str) -> bool:
    """Czy tekst wygląda na polski komunikat napisany dla użytkownika.

    Tak: „Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.”,
    „Serwis stacji zmienił układ strony.”. Nie: „HTTPSConnectionPool(host=…): Max
    retries exceeded…”, „'NoneType' object has no attribute 'find'”, „Invalid JSON
    response (expected object).”.
    """
    text = _collapsed(text)
    if not text or len(text) > _MAX_USER_MESSAGE or _TECHNICAL.search(text):
        return False
    if any(ch in _POLISH_LETTERS for ch in text):
        return True
    words = {word.lower() for word in re.findall(r"[A-Za-z]+", text)}
    return bool(words & _POLISH_WORDS)


def user_text(text: str, fallback: str) -> str:
    """Tekst, jeśli jest komunikatem dla użytkownika (`is_user_message`), inaczej `fallback`."""
    collapsed = _collapsed(text)
    return collapsed if is_user_message(collapsed) else fallback


def _exception_user_text(exc: BaseException) -> str | None:
    """Tekst wyjątku, jeśli nadaje się do pokazania (nie błąd programu, nie treść techniczna)."""
    if isinstance(exc, _PROGRAMMING_ERRORS):
        return None
    text = _collapsed(str(exc))
    return text if is_user_message(text) else None


# --- łańcuch wyjątków i rozpoznawanie przyczyny -----------------------------------------


def _exception_chain(exc: BaseException) -> list[BaseException]:
    chain: list[BaseException] = []
    current: BaseException | None = exc
    while current is not None and current not in chain and len(chain) < 10:
        chain.append(current)
        current = current.__cause__ or current.__context__
    return chain


def _requests() -> Any:
    try:
        import requests
    except ImportError:  # pragma: no cover - requests jest zależnością aplikacji
        return None
    return requests


def _is_network_exception(exc: BaseException) -> bool:
    requests = _requests()
    if requests is not None and isinstance(exc, requests.RequestException):
        return True
    return isinstance(
        exc,
        (
            urllib.error.URLError,
            socket.timeout,
            TimeoutError,
            ConnectionError,
            socket.gaierror,
            ssl.SSLError,
            http.client.HTTPException,
        ),
    )


def _http_status(exc: BaseException) -> int | None:
    if isinstance(exc, urllib.error.HTTPError):
        return exc.code
    response = getattr(exc, "response", None)
    status = getattr(response, "status_code", None)
    return status if isinstance(status, int) else None


def _is_http_error(exc: BaseException) -> bool:
    requests = _requests()
    if requests is not None and isinstance(exc, requests.HTTPError):
        return True
    return isinstance(exc, urllib.error.HTTPError)


def _is_tls_error(exc: BaseException) -> bool:
    requests = _requests()
    if requests is not None and isinstance(exc, requests.exceptions.SSLError):
        return True
    if isinstance(exc, ssl.SSLError):
        return True
    return isinstance(exc, urllib.error.URLError) and isinstance(exc.reason, ssl.SSLError)


def _is_timeout(exc: BaseException) -> bool:
    requests = _requests()
    if requests is not None and isinstance(exc, requests.Timeout):
        return True
    if isinstance(exc, (socket.timeout, TimeoutError)):
        return True
    return isinstance(exc, urllib.error.URLError) and isinstance(exc.reason, (socket.timeout, TimeoutError))


def _is_connection_error(exc: BaseException) -> bool:
    requests = _requests()
    if requests is not None and isinstance(exc, requests.ConnectionError):
        return True
    if isinstance(exc, (ConnectionError, socket.gaierror)):
        return True
    return isinstance(exc, urllib.error.URLError) and not isinstance(exc, urllib.error.HTTPError)


def network_message(chain: list[BaseException]) -> str:
    """Komunikat błędu sieci według przyczyny w łańcuchu wyjątków.

    Kolejność ma znaczenie: w `requests` błąd TLS i przekroczenie czasu połączenia są
    też błędami połączenia (`SSLError` i `ConnectTimeout` dziedziczą po `ConnectionError`).
    """
    for exc in chain:
        if _is_http_error(exc):
            return http_error_message(_http_status(exc))
    if any(_is_tls_error(exc) for exc in chain):
        return NETWORK_TLS_MESSAGE
    if any(_is_timeout(exc) for exc in chain):
        return NETWORK_TIMEOUT_MESSAGE
    if any(_is_connection_error(exc) for exc in chain):
        return NETWORK_CONNECTION_MESSAGE
    return NETWORK_OTHER_MESSAGE


def _is_pack_error(exc: BaseException) -> bool:
    try:
        from tvguide_app.core.provider_packs.schema import PackFormatError
    except ImportError:  # pragma: no cover
        return False
    return isinstance(exc, PackFormatError)


def pack_message(text: str) -> str:
    """Komunikat błędu paczki dostawców z tekstu `PackFormatError` rdzenia."""
    if _collapsed(text) == PACK_NEWER_APP_MESSAGE:
        return PACK_NEWER_APP_MESSAGE
    if "provider_api_version" in text:
        return PACK_INCOMPATIBLE_MESSAGE
    if "SHA256" in text or "nie zgadza się z latest.json" in text:
        return PACK_DAMAGED_MESSAGE
    return PACK_FORMAT_MESSAGE


_PACK_TECHNICAL = re.compile(r"pack\.json|latest\.json|provider_api_version|SHA256|[Ee]ntrypoint|implementuje")


def pack_load_message(text: str) -> str:
    """Błąd wczytania paczki (`ProviderPackService.last_load_errors` rdzenia trzyma sam
    tekst wyjątku) jako komunikat dla użytkownika; surowy tekst zostaje w `providers_status`."""
    if _PACK_TECHNICAL.search(text):
        return pack_message(text)
    return user_text(text, PACK_LOAD_MESSAGE)


def _io_message(exc: OSError) -> str:
    if exc.errno == errno.ENOSPC:
        return IO_NO_SPACE_MESSAGE
    if isinstance(exc, PermissionError) or exc.errno in (errno.EACCES, errno.EPERM):
        return IO_ACCESS_MESSAGE
    return IO_MESSAGE


def classify(exc: BaseException) -> tuple[str, str]:
    """Zwraca `(kod, komunikat dla użytkownika)` dla wyjątku innego niż `BridgeError`."""
    from_provider = isinstance(exc, ProviderFailure)
    inner = exc.original if isinstance(exc, ProviderFailure) else exc
    friendly = exc.friendly_empty if isinstance(exc, ProviderFailure) else None
    chain = _exception_chain(inner)
    own_text = _exception_user_text(inner)

    if friendly is not None and not _collapsed(str(inner)):
        # Jak `_friendly_error_message` w `gui/now_tv_dialog.py`: wyjątek bez opisu.
        code = NETWORK if any(_is_network_exception(e) for e in chain) else PROVIDER
        return code, friendly
    for e in chain:
        if _is_pack_error(e):
            return PROVIDER_PACK, pack_message(str(e))
    if any(_is_network_exception(e) for e in chain):
        if own_text is not None and not _is_network_exception(inner):
            # Dostawca opisał błąd sieci sam, po polsku
            # (np. Teleman: „Nie udało się połączyć z serwisem Teleman.pl…”).
            return NETWORK, own_text
        return NETWORK, network_message(chain)
    if isinstance(inner, sqlite3.Error):
        return STORAGE, STORAGE_MESSAGE
    if from_provider:
        return PROVIDER, own_text or PROVIDER_MESSAGE
    if isinstance(inner, OSError):
        return IO, _io_message(inner)
    return INTERNAL, INTERNAL_MESSAGE


def error_from_exception(exc: BaseException) -> dict[str, Any]:
    """Słownik błędu dla odpowiedzi JSON, ze śladem stosu w `details` (do logów).

    `details` zawiera pełną treść techniczną (typ i tekst każdego wyjątku w łańcuchu),
    której nie ma w `message`.
    """
    inner = exc.original if isinstance(exc, ProviderFailure) else exc
    code, message = classify(exc)
    details = "".join(traceback.format_exception(type(inner), inner, inner.__traceback__))
    return {"code": code, "message": message, "type": type(inner).__name__, "details": details}
