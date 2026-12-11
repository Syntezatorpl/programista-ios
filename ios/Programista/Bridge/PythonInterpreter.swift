import Dispatch
import Foundation
import ProgramistaKit

/// Jedyny osadzony interpreter Pythona w procesie: uruchamianie (raz, poza wątkiem
/// głównym) i wykonawca wywołań mostu w tle.
///
/// Zasady (`docs/ios/bridge-api.md`, „Współbieżność”):
/// - start i wywołania biegną na własnej puli długo żyjących wątków w tle
///   (`PythonWorkerPool`): najwyżej `maxConcurrentCalls` wywołań naraz w Pythonie,
///   reszta czeka w kolejce bez zajmowania wątków. Nie kolejka GCD: jej pula na
///   blokujących wywołaniach daje tylko tyle wątków, ile rdzeni (kontrola na Linuksie:
///   3 zamiast 8), a wątki GCD mają mały stos (512 KB), za mały na rekurencję parsera
///   HTML. Wątki puli żyją do końca procesu, więc `HttpClient` rdzenia (osobna sesja
///   `requests` na wątek) zachowuje połączenia między wywołaniami;
/// - wszyscy, którzy czekają na start, dostają ten sam wynik; CPython nie pozwala
///   uruchomić się drugi raz, więc błąd startu jest trwały do końca procesu;
/// - blokadę GIL bierze warstwa C przy każdym wywołaniu, a Python zwalnia ją na czas
///   sieci i SQLite, więc długie wywołanie nie blokuje krótkich. Wzajemne oczekiwanie
///   wynika już tylko z mostu (blokada czytelników i pisarza przy `init`, pojedyncze
///   `update_providers`, GIL przy parsowaniu);
/// - żadne wywołanie nie wykonuje się na wątku głównym (liczone w `metrics`);
/// - anulowanie zadania Swift od razu zwalnia czekającego (`CancellationError`).
///   Wywołanie, które jeszcze nie weszło do Pythona, w ogóle się nie wykona.
///   Wywołania, które już trwa w Pythonie, nie da się przerwać (Python nie ma
///   bezpiecznego przerywania wątku): kończy się w tle, a jego wynik jest odrzucany.
///   Zapytanie HTTP rdzenia ma limit 15–20 s, więc taki „sierota” zajmuje miejsce
///   w kolejce najwyżej tyle, ile trwa jedno wywołanie.
final class PythonInterpreter: @unchecked Sendable {
    /// Ustawienia startu. Liczy się konfiguracja pierwszego wywołania `start`.
    struct Configuration: Sendable, Hashable {
        /// Katalog zasobów aplikacji z `python/`, `app/` i `app_packages/`.
        var resourcePath: String
        /// Katalog na `.pyc` poza paczką aplikacji (`nil` — bez zapisu kodu bajtowego).
        var pycachePath: String?
    }

    /// Pomiary do diagnostyki i testów.
    struct Metrics: Sendable, Hashable {
        /// Czas `Py_InitializeFromConfig` z importem mostu.
        var startSeconds: Double?
        /// Opis błędu startu z warstwy C (ślad stosu; tylko do logów).
        var startError: String?
        /// Czas pierwszego wywołania mostu po starcie.
        var firstCallSeconds: Double?
        /// Wywołania, które weszły do Pythona i się zakończyły.
        var completedCalls = 0
        /// Wywołania wykonane na wątku głównym — zawsze ma być 0.
        var callsOnMainThread = 0
        /// Start na wątku głównym — zawsze ma być `false`.
        var startedOnMainThread = false
        /// Najwięcej wywołań jednocześnie w Pythonie.
        var maxConcurrentCalls = 0
        /// Wywołania anulowane, zanim weszły do Pythona (nie wykonały się wcale).
        var skippedCancelledCalls = 0
        /// Wywołania anulowane w trakcie, których wynik odrzucono.
        var discardedResults = 0
    }

    static let shared = PythonInterpreter(engine: CPythonEngine())

    /// Ile wywołań może być jednocześnie w Pythonie. Most zaleca najwyżej 4 wywołania
    /// sieciowe naraz; 8 zostawia miejsce na krótkie wywołania (ulubione, ustawienia,
    /// odpytywanie postępu) obok nich.
    static let defaultMaxConcurrentCalls = 8

    private let engine: any PythonEngine
    private let lock = NSLock()
    private let workers: PythonWorkerPool

    // Pod `lock`:
    private var startLaunched = false
    private var startOutcome: Result<Double, BridgeError>?
    private var startWaiters: [ResumeOnce<Double>] = []
    private var running = 0
    private var state = Metrics()

    init(engine: any PythonEngine, maxConcurrentCalls: Int = PythonInterpreter.defaultMaxConcurrentCalls) {
        self.engine = engine
        self.workers = PythonWorkerPool(maxThreads: maxConcurrentCalls)
    }

    var metrics: Metrics {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    /// Czy start już się zakończył (powodzeniem albo błędem).
    var hasStarted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return startOutcome != nil
    }

    /// Uruchamia interpreter (tylko raz na proces) i zwraca czas startu w sekundach.
    @discardableResult
    func start(_ configuration: Configuration) async throws -> Double {
        try Task.checkCancellation()
        let waiter = ResumeOnce<Double>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Double, any Error>) in
                waiter.install(continuation)
                lock.lock()
                if let outcome = startOutcome {
                    lock.unlock()
                    waiter.resume(with: outcome.mapError { $0 as any Error })
                    return
                }
                startWaiters.append(waiter)
                let launch = !startLaunched
                startLaunched = true
                lock.unlock()
                if launch {
                    workers.submit { self.performStart(configuration) }
                }
            }
        } onCancel: {
            waiter.cancel()
        }
    }

    /// Wywołuje metodę mostu (po starcie, jeśli trzeba) i zwraca surową odpowiedź JSON.
    /// Rzuca `CancellationError` po anulowaniu zadania, `BridgeError` przy błędzie startu
    /// i braku pamięci. Odpowiedzi warstwy C z błędem (`python_exception` i podobne)
    /// zwraca jak każdą inną — rozpoznaje je `PythonTransport`.
    func call(method: String, argumentsJSON: String, configuration: Configuration) async throws -> String {
        try await start(configuration)
        try Task.checkCancellation()
        let waiter = ResumeOnce<String>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, any Error>) in
                waiter.install(continuation)
                workers.submit { [self] in
                    guard !waiter.isFinished else {
                        // Anulowane, zanim przyszła kolej: Python tego wywołania nie zobaczy.
                        record { $0.skippedCancelledCalls += 1 }
                        return
                    }
                    let result = perform(method: method, argumentsJSON: argumentsJSON)
                    if !waiter.resume(with: result) {
                        record { $0.discardedResults += 1 }
                    }
                }
            }
        } onCancel: {
            waiter.cancel()
        }
    }

    // MARK: - W tle

    private func performStart(_ configuration: Configuration) {
        let onMain = Thread.isMainThread
        let started = DispatchTime.now().uptimeNanoseconds
        let error = engine.start(resourcePath: configuration.resourcePath, pycachePath: configuration.pycachePath)
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000_000
        let outcome: Result<Double, BridgeError>
        if let error {
            outcome = .failure(PythonFailure.startFailed(details: error))
        } else {
            outcome = .success(seconds)
        }
        lock.lock()
        startOutcome = outcome
        state.startedOnMainThread = onMain
        state.startSeconds = error == nil ? seconds : nil
        state.startError = error
        let waiters = startWaiters
        startWaiters = []
        lock.unlock()
        for waiter in waiters {
            waiter.resume(with: outcome.mapError { $0 as any Error })
        }
    }

    private func perform(method: String, argumentsJSON: String) -> Result<String, any Error> {
        let onMain = Thread.isMainThread
        record {
            if onMain { $0.callsOnMainThread += 1 }
        }
        lock.lock()
        running += 1
        state.maxConcurrentCalls = max(state.maxConcurrentCalls, running)
        lock.unlock()

        let started = DispatchTime.now().uptimeNanoseconds
        let response = engine.call(method: method, argumentsJSON: argumentsJSON)
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000_000

        lock.lock()
        running -= 1
        state.completedCalls += 1
        if state.firstCallSeconds == nil {
            state.firstCallSeconds = seconds
        }
        lock.unlock()

        guard let response else {
            return .failure(PythonFailure.outOfMemory())
        }
        return .success(response)
    }

    private func record(_ change: (inout Metrics) -> Void) {
        lock.lock()
        change(&state)
        lock.unlock()
    }
}

/// Jednorazowe wznowienie kontynuacji: wynik albo anulowanie — co przyjdzie pierwsze.
/// Kontynuację można podać po wyniku (wtedy wznawia się od razu).
final class ResumeOnce<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, any Error>?
    private var pending: Result<Value, any Error>?
    private var finished = false

    var isFinished: Bool {
        lock.lock()
        defer { lock.unlock() }
        return finished
    }

    func install(_ continuation: CheckedContinuation<Value, any Error>) {
        lock.lock()
        if let pending {
            self.pending = nil
            lock.unlock()
            continuation.resume(with: pending)
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    /// Zwraca `false`, gdy wynik przyszedł za późno (np. po anulowaniu) i został odrzucony.
    @discardableResult
    func resume(with result: Result<Value, any Error>) -> Bool {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return false
        }
        finished = true
        if let continuation {
            self.continuation = nil
            lock.unlock()
            continuation.resume(with: result)
        } else {
            pending = result
            lock.unlock()
        }
        return true
    }

    func cancel() {
        resume(with: .failure(CancellationError()))
    }
}

/// Pula długo żyjących wątków dla wywołań Pythona: wątki powstają w miarę potrzeby
/// (do `maxThreads`) i czekają na kolejne zadania. Zadania wykonują się w kolejności
/// zgłoszenia.
final class PythonWorkerPool: @unchecked Sendable {
    /// Stos wątku: Python i parser HTML potrzebują więcej niż 512 KB wątków GCD
    /// (CPython na platformach Apple daje własnym wątkom 16 MB).
    static let stackSize = 8 * 1024 * 1024

    let maxThreads: Int
    private let condition = NSCondition()
    // Pod `condition`:
    private var jobs: [@Sendable () -> Void] = []
    private var threads = 0
    private var idle = 0

    init(maxThreads: Int) {
        self.maxThreads = max(1, maxThreads)
    }

    func submit(_ job: @escaping @Sendable () -> Void) {
        condition.lock()
        jobs.append(job)
        // Nowy wątek, gdy zadań czeka więcej, niż jest wolnych wątków.
        let spawn = jobs.count > idle && threads < maxThreads
        if spawn {
            threads += 1
        }
        let number = threads
        condition.signal()
        condition.unlock()
        if spawn {
            let thread = Thread { [self] in work() }
            thread.name = "programista-python-\(number)"
            thread.stackSize = Self.stackSize
            thread.qualityOfService = .userInitiated
            thread.start()
        }
    }

    private func work() {
        while true {
            condition.lock()
            while jobs.isEmpty {
                idle += 1
                condition.wait()
                idle -= 1
            }
            let job = jobs.removeFirst()
            condition.unlock()
            job()
        }
    }
}
