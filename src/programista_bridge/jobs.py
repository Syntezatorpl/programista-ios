"""Długie operacje mostu jako zadania w tle: identyfikator, postęp, anulowanie.

`call` jest synchroniczne, a analiza udogodnień (`a11y.py`) trwa od sekund do
minut. Dlatego metoda „start” zakłada zadanie w osobnym wątku i od razu zwraca
jego identyfikator, a Swift odpytuje stan metodą „status” (z opcjonalnym
czekaniem do `wait_ms`, żeby nie odpytywać w ciasnej pętli) i może zadanie
anulować. Kontrakt: `docs/ios/bridge-api.md`, „Zadania w tle”.

Anulowanie jest kooperacyjne: zadanie sprawdza flagę między krokami (Python nie
przerywa rozpoczętego zapytania HTTP), więc kończy się po bieżących zapytaniach.

Wątki zadań nie trzymają blokady `RuntimeGate`. `Runtime.close()` (nowe `init`)
anuluje zadania i czeka na ich wątki, zanim zamknie bazy SQLite.
"""

from __future__ import annotations

import itertools
import logging
import threading
import time
from collections import OrderedDict
from collections.abc import Callable
from typing import Any

from programista_bridge.errors import JOB_NOT_FOUND, BridgeError, error_from_exception

_LOG = logging.getLogger("programista.bridge")

RUNNING = "running"
DONE = "done"
FAILED = "failed"
CANCELLED = "cancelled"
FINAL_STATES = (DONE, FAILED, CANCELLED)

# Najdłuższe czekanie w jednym wywołaniu „status”: `init` z nową konfiguracją
# czeka na trwające wywołania, więc nie może to być długo.
MAX_WAIT_MS = 5000
# Ile zakończonych zadań pamiętać (starsze dają `job_not_found`).
KEEP_FINISHED = 10


class JobCancelled(Exception):
    """Rzucany w wątku zadania, gdy zauważy anulowanie."""


class Job:
    def __init__(self, job_id: str, kind: str, messages: dict[str, str]) -> None:
        self.id = job_id
        self.kind = kind
        self._messages = messages
        self._cond = threading.Condition()
        self._cancel = threading.Event()
        self.state = RUNNING
        self.phase = "start"
        self.done = 0
        self.total = 0
        self.result: dict[str, Any] | None = None
        self.error: dict[str, Any] | None = None
        self.started_monotonic = time.monotonic()
        self.elapsed_ms: int | None = None
        self.thread: threading.Thread | None = None

    # --- wątek zadania ---------------------------------------------------------

    def cancelled(self) -> bool:
        return self._cancel.is_set()

    def check_cancelled(self) -> None:
        if self._cancel.is_set():
            raise JobCancelled()

    def set_phase(self, phase: str, *, total: int | None = None) -> None:
        with self._cond:
            self.phase = phase
            if total is not None:
                self.total = total
            self._cond.notify_all()

    def add_total(self, count: int) -> None:
        with self._cond:
            self.total += count
            self._cond.notify_all()

    def advance(self, count: int = 1) -> None:
        with self._cond:
            self.done += count
            self._cond.notify_all()

    def _finish(self, state: str, *, result: Any = None, error: Any = None) -> None:
        with self._cond:
            self.state = state
            self.phase = state
            self.result = result
            self.error = error
            self.elapsed_ms = round((time.monotonic() - self.started_monotonic) * 1000)
            self._cond.notify_all()

    # --- wywołania mostu ------------------------------------------------------

    def launch(self) -> None:
        if self.thread is not None and self.thread.ident is None:
            self.thread.start()

    def request_cancel(self) -> None:
        self._cancel.set()
        with self._cond:
            self._cond.notify_all()

    def wait(self, timeout_s: float) -> None:
        """Czeka, aż zadanie się skończy, najwyżej `timeout_s` sekund."""
        deadline = time.monotonic() + max(0.0, timeout_s)
        with self._cond:
            while self.state == RUNNING:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    return
                self._cond.wait(remaining)

    def snapshot(self) -> dict[str, Any]:
        with self._cond:
            percent = 100 if self.state == DONE else (
                min(99, self.done * 100 // self.total) if self.total else 0
            )
            message = self._messages.get(self.state, "")
            if self.state == FAILED and self.error:
                message = self.error["message"]
            return {
                "job_id": self.id,
                "kind": self.kind,
                "state": self.state,
                "phase": self.phase,
                "done": self.done,
                "total": self.total,
                "percent": percent,
                "cancel_requested": self._cancel.is_set(),
                "message": message,
                "elapsed_ms": self.elapsed_ms,
                "error": dict(self.error) if self.error else None,
                "result": self.result,
            }


class JobRegistry:
    """Zadania jednego środowiska (`Runtime`)."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._jobs: OrderedDict[str, Job] = OrderedDict()
        self._counter = itertools.count(1)
        self._closed = False

    def start(
        self,
        kind: str,
        work: Callable[[Job], dict[str, Any]],
        *,
        messages: dict[str, str],
        on_done: Callable[[Job, dict[str, Any]], None] | None = None,
        launch: bool = True,
    ) -> Job:
        """Zakłada zadanie. Z `launch=False` wątek rusza dopiero po `Job.launch()` —
        dzięki temu odpowiedź metody „start” opisuje zadanie w chwili założenia,
        a nie przypadkowy moment jego pracy."""
        with self._lock:
            job = Job(f"{kind}-{next(self._counter)}", kind, messages)
            self._jobs[job.id] = job
            self._forget_old_locked()
            if self._closed:
                job.request_cancel()

        def runner() -> None:
            try:
                job.check_cancelled()
                result = work(job)
                job.check_cancelled()
                if on_done is not None:
                    on_done(job, result)
                job._finish(DONE, result=result)  # noqa: SLF001
                _LOG.info("Zadanie %s: gotowe (%s ms)", job.id, job.elapsed_ms)
            except JobCancelled:
                job._finish(CANCELLED)  # noqa: SLF001
                _LOG.info("Zadanie %s: anulowane", job.id)
            except Exception as e:  # noqa: BLE001 - błąd zadania wraca w stanie, nie jako wyjątek
                if job.cancelled():
                    job._finish(CANCELLED)  # noqa: SLF001
                    return
                error = error_from_exception(e)
                _LOG.warning("Zadanie %s: %s %s", job.id, error["code"], error["message"])
                _LOG.warning("%s", error.get("details", ""))
                error.pop("details", None)
                job._finish(FAILED, error=error)  # noqa: SLF001

        thread = threading.Thread(target=runner, name=f"programista-zadanie-{job.id}", daemon=True)
        job.thread = thread
        if launch:
            thread.start()
        return job

    def get(self, job_id: str) -> Job:
        with self._lock:
            job = self._jobs.get(job_id)
        if job is None:
            raise BridgeError(
                JOB_NOT_FOUND,
                f"Nie ma zadania „{job_id}”. Mogło zostać usunięte po ponownym uruchomieniu.",
            )
        return job

    def _forget_old_locked(self) -> None:
        finished = [j for j in self._jobs.values() if j.state in FINAL_STATES]
        for job in finished[: max(0, len(finished) - KEEP_FINISHED)]:
            del self._jobs[job.id]

    def close(self, *, timeout_s: float = 30.0) -> None:
        """Anuluje wszystkie zadania i czeka na ich wątki (przed zamknięciem baz)."""
        with self._lock:
            self._closed = True
            jobs = list(self._jobs.values())
        for job in jobs:
            job.request_cancel()
        deadline = time.monotonic() + timeout_s
        for job in jobs:
            if job.thread is not None and job.thread.ident is not None:
                job.thread.join(max(0.0, deadline - time.monotonic()))
                if job.thread.is_alive():
                    _LOG.warning("Zadanie %s nie zakończyło się przed zamknięciem.", job.id)
