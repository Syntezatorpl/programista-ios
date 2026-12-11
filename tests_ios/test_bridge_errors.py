"""Komunikaty błędów dla użytkownika (krok 17, punkty 7 i 72 testu na telefonie).

Właściciel usłyszał na telefonie „Błąd: Błąd sieci: HTTPSConnectionPool(host=…): Max
retries exceeded… (Caused by NameResolutionError(…))”. Most ma podawać krótkie polskie
zdanie dobrane do przyczyny, bez adresów, nazw klas i tekstu wyjątku; treść techniczna
zostaje w `details`. Polskie komunikaty napisane celowo przez rdzeń i dostawców zostają.
"""

from __future__ import annotations

import errno
import socket
import sqlite3
import ssl
import urllib.error

import pytest
import requests

from programista_bridge import errors
from programista_bridge.errors import ProviderFailure, classify, error_from_exception
from tvguide_app.core.provider_packs.schema import PackFormatError

# Tekst z telefonu właściciela (punkt 7 listy kontrolnej), skrócony o nazwę stacji.
OWNER_TEXT = (
    "HTTPSConnectionPool(host='www.teleman.pl', port=443): Max retries exceeded with url: "
    "/program-tv/stacje/Animal-Planet-HD?date=2026-12-13 (Caused by NameResolutionError("
    "\"HTTPSConnection(host='www.teleman.pl', port=443): Failed to resolve 'www.teleman.pl' "
    "([Errno 8] nodename nor servname provided, or not known)\"))"
)


def raised(exc: BaseException, cause: BaseException | None = None) -> BaseException:
    """Wyjątek z łańcuchem `__cause__`, jak po `raise … from …`."""
    try:
        if cause is not None:
            raise exc from cause
        raise exc
    except BaseException as caught:  # noqa: BLE001
        return caught


def http_error(status: int | None) -> requests.HTTPError:
    response = None
    if status is not None:
        response = requests.Response()
        response.status_code = status
        response.url = "https://example.invalid/strona"
    return requests.HTTPError(f"{status} Server Error: for url: https://example.invalid/strona", response=response)


def assert_no_technical_text(message: str) -> None:
    for fragment in ("://", "Errno", "Pool", "Caused by", "Error(", "host=", "www."):
        assert fragment not in message, f"treść techniczna „{fragment}” w komunikacie: {message}"


# --- sieć --------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("exc", "expected"),
    [
        (requests.ConnectionError(OWNER_TEXT), errors.NETWORK_CONNECTION_MESSAGE),
        (requests.ConnectionError("brak połączenia"), errors.NETWORK_CONNECTION_MESSAGE),
        (requests.Timeout("Read timed out. (read timeout=15)"), errors.NETWORK_TIMEOUT_MESSAGE),
        # `ConnectTimeout` jest też `ConnectionError` — liczy się przekroczony czas.
        (requests.ConnectTimeout("Connection to www.teleman.pl timed out."), errors.NETWORK_TIMEOUT_MESSAGE),
        # `SSLError` jest też `ConnectionError` — liczy się błąd bezpiecznego połączenia.
        (requests.exceptions.SSLError("[SSL: CERTIFICATE_VERIFY_FAILED] certificate verify failed"), errors.NETWORK_TLS_MESSAGE),
        (requests.TooManyRedirects("Exceeded 30 redirects."), errors.NETWORK_OTHER_MESSAGE),
        (requests.exceptions.ChunkedEncodingError("Connection broken: IncompleteRead"), errors.NETWORK_OTHER_MESSAGE),
        (http_error(404), "Serwis zwrócił błąd HTTP 404: strony nie znaleziono."),
        (http_error(403), "Serwis zwrócił błąd HTTP 403: odmowa dostępu."),
        (http_error(429), "Serwis zwrócił błąd HTTP 429: zbyt wiele zapytań, spróbuj później."),
        (http_error(503), "Serwis zwrócił błąd HTTP 503: błąd po stronie serwisu, spróbuj później."),
        (http_error(418), "Serwis zwrócił błąd HTTP 418."),
        (http_error(None), "Serwis zwrócił błąd HTTP."),
        # `urllib` (paczki RMF pobierają dane przez `urllib.request`).
        (urllib.error.URLError(socket.gaierror(8, "nodename nor servname provided, or not known")), errors.NETWORK_CONNECTION_MESSAGE),
        (urllib.error.URLError(ConnectionRefusedError(61, "Connection refused")), errors.NETWORK_CONNECTION_MESSAGE),
        (urllib.error.URLError(TimeoutError("timed out")), errors.NETWORK_TIMEOUT_MESSAGE),
        (urllib.error.URLError(ssl.SSLError(1, "[SSL] record layer failure")), errors.NETWORK_TLS_MESSAGE),
        (urllib.error.HTTPError("https://example.invalid", 500, "Internal Server Error", None, None), "Serwis zwrócił błąd HTTP 500: błąd po stronie serwisu, spróbuj później."),
        (socket.timeout("timed out"), errors.NETWORK_TIMEOUT_MESSAGE),
        (ConnectionResetError(54, "Connection reset by peer"), errors.NETWORK_CONNECTION_MESSAGE),
    ],
)
def test_network_errors_have_message_for_cause(exc, expected):
    for wrapped in (exc, ProviderFailure(exc)):
        code, message = classify(wrapped)
        assert code == errors.NETWORK
        assert message == expected
        assert_no_technical_text(message)


def test_owner_message_from_phone_becomes_connection_message():
    error = error_from_exception(ProviderFailure(raised(requests.ConnectionError(OWNER_TEXT))))
    assert error["code"] == "network"
    assert error["message"] == "Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem."
    assert error["type"] == "ConnectionError"
    # Treść techniczna — w logu i w diagnostyce zgłoszenia.
    assert "HTTPSConnectionPool" in error["details"]


def test_network_error_wrapped_without_text_by_provider_uses_cause():
    # Dostawca opakował błąd sieci bez własnego komunikatu (albo po angielsku).
    inner = raised(ValueError("Failed to fetch schedule"), cause=requests.Timeout("timed out"))
    assert classify(ProviderFailure(inner)) == (errors.NETWORK, errors.NETWORK_TIMEOUT_MESSAGE)
    inner = raised(RuntimeError(OWNER_TEXT), cause=requests.ConnectionError(OWNER_TEXT))
    assert classify(ProviderFailure(inner)) == (errors.NETWORK, errors.NETWORK_CONNECTION_MESSAGE)


@pytest.mark.parametrize(
    "text",
    [
        "Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.",
        "Przekroczono czas oczekiwania na odpowiedź serwisu Teleman.pl.",
        "Serwis Teleman.pl zwrócił błąd HTTP 503.",
        "Nie udało się połączyć z serwerem wyszukiwania.",
    ],
)
def test_polish_network_message_from_core_is_kept(text):
    inner = raised(RuntimeError(text), cause=requests.ConnectionError(OWNER_TEXT))
    assert classify(ProviderFailure(inner)) == (errors.NETWORK, text)


# --- dostawcy ------------------------------------------------------------------------


@pytest.mark.parametrize(
    "text",
    [
        "Serwis stacji zmienił układ strony.",
        "Nie znaleziono strony dnia w archiwum.",
        "Brak klucza API.",
        "Nie udało się pobrać ramówki Kanału Zero z Telemagazynu ani Jina Reader",
        "Nie udało się odczytać sekcji „Teraz w TV” z serwisu Teleman.pl. Układ strony mógł się zmienić.",
    ],
)
def test_polish_provider_message_is_kept(text):
    assert classify(ProviderFailure(RuntimeError(text))) == (errors.PROVIDER, text)


@pytest.mark.parametrize(
    "exc",
    [
        ValueError("Invalid JSON response (expected object)."),
        AttributeError("'NoneType' object has no attribute 'find_all'"),
        KeyError("title"),
        IndexError("list index out of range"),
        TypeError("unsupported operand type(s) for +: 'int' and 'str'"),
        ValueError("invalid literal for int() with base 10: 'xx'"),
        RuntimeError("Unexpected page layout at https://www.teleman.pl/"),
        # Polski tekst, ale z błędu programu — też nie jest komunikatem.
        KeyError("Brak pola w odpowiedzi"),
    ],
)
def test_technical_provider_error_has_generic_message(exc):
    code, message = classify(ProviderFailure(exc))
    assert code == errors.PROVIDER
    assert message == "Nie udało się odczytać danych z serwisu. Układ strony mógł się zmienić."


def test_friendly_empty_text_is_kept_for_now_tv():
    friendly = "Nieznany błąd. Sprawdź połączenie z internetem i spróbuj ponownie."
    assert classify(ProviderFailure(RuntimeError("  "), friendly_empty=friendly)) == (errors.PROVIDER, friendly)
    # Z opisem technicznym — komunikat według przyczyny, nie surowy tekst.
    code, message = classify(ProviderFailure(requests.ConnectionError(OWNER_TEXT), friendly_empty=friendly))
    assert (code, message) == (errors.NETWORK, errors.NETWORK_CONNECTION_MESSAGE)


# --- paczki, baza, pliki, błędy mostu -----------------------------------------------------


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("Paczka dostawców wymaga nowszej wersji aplikacji.", errors.PACK_NEWER_APP_MESSAGE),
        ("Niekompatybilna wersja provider_api_version w pack.json.", errors.PACK_INCOMPATIBLE_MESSAGE),
        ("Nie zgadza się SHA256 paczki dostawców.", errors.PACK_DAMAGED_MESSAGE),
        ("pack.json nie zgadza się z latest.json.", errors.PACK_DAMAGED_MESSAGE),
        ("Nieprawidłowy JSON: Expecting value: line 1 column 1 (char 0)", errors.PACK_FORMAT_MESSAGE),
        ("Brak/nieprawidłowe packs.tv.version w latest.json.", errors.PACK_FORMAT_MESSAGE),
    ],
)
def test_pack_errors(text, expected):
    code, message = classify(PackFormatError(text))
    assert (code, message) == (errors.PROVIDER_PACK, expected)


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("celowo zepsuta paczka", errors.PACK_LOAD_MESSAGE),
        ("No module named 'programista_providers_radio.nowy'", errors.PACK_LOAD_MESSAGE),
        ("Entrypoint nie jest funkcją.", errors.PACK_FORMAT_MESSAGE),
        ("Dostawca nie implementuje ScheduleProvider.", errors.PACK_FORMAT_MESSAGE),
        ("Paczka dostawców wymaga nowszej wersji aplikacji.", errors.PACK_NEWER_APP_MESSAGE),
        ("Nie udało się uruchomić dostawcy Radia Gdańsk.", "Nie udało się uruchomić dostawcy Radia Gdańsk."),
    ],
)
def test_pack_load_messages(text, expected):
    assert errors.pack_load_message(text) == expected


def test_storage_io_and_internal_messages():
    assert classify(sqlite3.OperationalError("database is locked")) == (errors.STORAGE, errors.STORAGE_MESSAGE)
    assert classify(ProviderFailure(sqlite3.DatabaseError("database disk image is malformed")))[1] == errors.STORAGE_MESSAGE
    denied = PermissionError(13, "Permission denied", "/var/mobile/Containers/Data/cache.sqlite3")
    assert classify(denied) == (errors.IO, errors.IO_ACCESS_MESSAGE)
    assert classify(OSError(errno.ENOSPC, "No space left on device")) == (errors.IO, errors.IO_NO_SPACE_MESSAGE)
    assert classify(FileNotFoundError(2, "No such file or directory", "/tmp/x")) == (errors.IO, errors.IO_MESSAGE)
    assert classify(KeyError("kinds")) == (errors.INTERNAL, errors.INTERNAL_MESSAGE)
    assert classify(RuntimeError("Coś się zepsuło w moście.")) == (errors.INTERNAL, errors.INTERNAL_MESSAGE)


def test_details_keep_technical_text():
    error = error_from_exception(raised(sqlite3.OperationalError("database is locked")))
    assert error["message"] == errors.STORAGE_MESSAGE
    assert error["type"] == "OperationalError"
    assert "database is locked" in error["details"]


# --- rozpoznawanie komunikatów ---------------------------------------------------------------


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("Serwis stacji zmienił układ strony.", True),
        ("Brak programów.", True),
        ("Nie znaleziono strony dnia w archiwum.", True),
        ("coś poszło nie tak", True),
        ("", False),
        ("   ", False),
        ("timed out", False),
        ("Invalid JSON response (expected object).", False),
        (OWNER_TEXT, False),
        ("Nie udało się pobrać https://www.teleman.pl/", False),
        ("Błąd: [Errno 13] Permission denied", False),
        ("Nie udało się: <html><body>", False),
        ("Nie " + "bardzo długi komunikat " * 20, False),
    ],
)
def test_is_user_message(text, expected):
    assert errors.is_user_message(text) is expected
