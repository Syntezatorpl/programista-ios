"""Blokada czytelników i pisarza chroniąca podmianę środowiska mostu.

Most jest wołany równolegle z wielu wątków Swifta. Zwykłe metody korzystają
z obiektów rdzenia, które same pilnują wątków (`SqliteCache`, `SearchIndex`,
`FavoritesStore`, `SettingsStore` i opakowania dostawców mają `RLock`;
`HttpClient` trzyma osobną sesję `requests` na wątek), więc mogą biec naraz
jako „czytelnicy”. Wyłączności („pisarz”) wymaga tylko podmiana środowiska
w `init` (zamyka bazy SQLite, z których mogą korzystać inne wątki).

Pisarz ma pierwszeństwo: gdy czeka, nowe wywołania czekają na niego, więc
`init` nie zagłodzi się przy ciągłym ruchu.
"""

from __future__ import annotations

import threading
from collections.abc import Iterator
from contextlib import contextmanager


class RuntimeGate:
    def __init__(self) -> None:
        self._cond = threading.Condition(threading.Lock())
        self._readers = 0
        self._writer = False
        self._writers_waiting = 0

    @contextmanager
    def shared(self) -> Iterator[None]:
        with self._cond:
            while self._writer or self._writers_waiting:
                self._cond.wait()
            self._readers += 1
        try:
            yield
        finally:
            with self._cond:
                self._readers -= 1
                if self._readers == 0:
                    self._cond.notify_all()

    @contextmanager
    def exclusive(self) -> Iterator[None]:
        with self._cond:
            self._writers_waiting += 1
            try:
                while self._writer or self._readers:
                    self._cond.wait()
            finally:
                self._writers_waiting -= 1
            self._writer = True
        try:
            yield
        finally:
            with self._cond:
                self._writer = False
                self._cond.notify_all()

    def snapshot(self) -> dict[str, int | bool]:
        """Stan blokady (diagnostyka i testy)."""
        with self._cond:
            return {
                "readers": self._readers,
                "writer": self._writer,
                "writers_waiting": self._writers_waiting,
            }
