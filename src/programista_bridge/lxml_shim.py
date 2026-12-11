"""Obejście braku `lxml` na iOS.

`lxml` nie ma kół (wheels) dla iOS, a rdzeń aplikacji i paczki dostawców
wywołują `BeautifulSoup(html, "lxml")`. Ten moduł rejestruje w `bs4`
wbudowany parser `html.parser` pod nazwą `"lxml"`, dzięki czemu ten kod
działa bez żadnych zmian.

Użycie: wywołać `install()` raz, przy starcie, przed pierwszym parsowaniem.
Gdy prawdziwy `lxml` jest dostępny, `install()` nic nie robi, chyba że
obejście wymuszono parametrem `force=True` albo zmienną środowiskową
`PROGRAMISTA_FORCE_LXML_SHIM=1` (wariant porównawczy w testach).
"""

from __future__ import annotations

import os

from typing import Any

from bs4.builder import builder_registry
from bs4.builder._htmlparser import BeautifulSoupHTMLParser, HTMLParserTreeBuilder

FORCE_ENV_VAR = "PROGRAMISTA_FORCE_LXML_SHIM"

_TRUTHY = frozenset({"1", "true", "yes", "tak"})


class LxmlCompatTreeBuilder(HTMLParserTreeBuilder):
    """Parser `html.parser`, który w rejestrze `bs4` występuje jako `"lxml"`.

    Różnice wobec `lxml` znalezione na żywych stronach i wyrównane tutaj
    (raport: dziennik prac kroku 3 w prywatnym archiwum, `docs/ios/PLAN.md`, sekcja 2):

    - powtórzony atrybut w jednym znaczniku (np. dwa `class` w `<h2>` na
      telemagazyn.pl, z którego korzysta dostawca Kanału Zero): `lxml`, zgodnie
      ze specyfikacją HTML5, bierze pierwszą wartość, a `html.parser` w `bs4`
      domyślnie ostatnią. Obejście bierze pierwszą (`on_duplicate_attribute`).
    """

    NAME = "lxml"
    features = ["lxml", "html", "fast", "permissive"]

    def __init__(
        self,
        parser_args: Any = None,
        parser_kwargs: dict[str, Any] | None = None,
        **kwargs: Any,
    ) -> None:
        kwargs.setdefault("on_duplicate_attribute", BeautifulSoupHTMLParser.IGNORE)
        super().__init__(parser_args, parser_kwargs, **kwargs)


def lxml_available() -> bool:
    """Czy prawdziwy `lxml` (z modułem `etree`, którego używa `bs4`) da się zaimportować."""
    try:
        import lxml.etree  # noqa: F401
    except ImportError:
        return False
    return True


def force_requested() -> bool:
    """Czy zmienna środowiskowa `PROGRAMISTA_FORCE_LXML_SHIM` wymusza obejście."""
    return os.environ.get(FORCE_ENV_VAR, "").strip().lower() in _TRUTHY


def is_active() -> bool:
    """Czy `BeautifulSoup(..., "lxml")` użyje teraz obejścia."""
    return builder_registry.lookup("lxml") is LxmlCompatTreeBuilder


def install(force: bool | None = None) -> bool:
    """Rejestruje obejście w `bs4`, jeśli jest potrzebne.

    `force=None` (domyślnie) odczytuje zmienną `PROGRAMISTA_FORCE_LXML_SHIM`;
    jawne `True` albo `False` ma pierwszeństwo przed zmienną.

    Zwraca `True`, gdy po wywołaniu parser `"lxml"` to obejście.
    Wielokrotne wywołanie jest bezpieczne.
    """
    if force is None:
        force = force_requested()
    if not force and lxml_available():
        return is_active()
    if not is_active():
        # Zarejestrowana później klasa wygrywa wyszukiwanie po nazwie,
        # więc przy wymuszeniu obejście wyprzedza prawdziwy `lxml`.
        uninstall()
        builder_registry.register(LxmlCompatTreeBuilder)
    return True


def uninstall() -> None:
    """Usuwa obejście z rejestru `bs4` (przydatne w testach)."""
    while LxmlCompatTreeBuilder in builder_registry.builders:
        builder_registry.builders.remove(LxmlCompatTreeBuilder)
    for builders in builder_registry.builders_for_feature.values():
        while LxmlCompatTreeBuilder in builders:
            builders.remove(LxmlCompatTreeBuilder)
