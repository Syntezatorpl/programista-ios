import Foundation
import ProgramistaKit

/// Produkcyjne zaplecze aplikacji: typowany `Backend` z ProgramistaKit nad transportem
/// Pythona. Modele widoków dostają je przez `ModelContext(backend:)` i nie wiedzą nic
/// o Pythonie.
///
/// Przed pierwszą metodą inną niż `ping` i `init` transport czeka na start środowiska
/// (`BackendStartup`): katalogi, paczki wbudowane (w wariancie `bundled`), interpreter
/// i jedno `init` mostu. Modele nie muszą więc pilnować kolejności, a błąd startu
/// wraca jako błąd pierwszego wywołania i pokazuje się w treści ekranu.
struct PythonBackend: TransportBackend {
    let transport: any BridgeTransport
    let environment: AppEnvironment
    let interpreter: PythonInterpreter
    let startup: BackendStartup

    init(environment: AppEnvironment, interpreter: PythonInterpreter = .shared) {
        let raw = PythonTransport(
            interpreter: interpreter,
            configuration: environment.interpreterConfiguration,
            providerPacks: environment.providerPacks
        )
        let startup = BackendStartup(environment: environment, transport: raw)
        self.environment = environment
        self.interpreter = interpreter
        self.startup = startup
        self.transport = StartedTransport(base: raw, startup: startup)
    }
}

/// Transport, który przed metodami wymagającymi `init` czeka na start środowiska.
struct StartedTransport: BridgeTransport {
    let base: PythonTransport
    let startup: BackendStartup

    static let methodsWithoutStartup: Set<String> = [BridgeMethod.ping.rawValue, BridgeMethod.initialize.rawValue]

    func call(method: String, arguments: Data) async throws -> Data {
        if !Self.methodsWithoutStartup.contains(method) {
            _ = try await startup.run()
        }
        return try await base.call(method: method, arguments: arguments)
    }
}

/// Start środowiska Pythona — raz na proces (po błędzie można spróbować ponownie,
/// ale błąd startu samego interpretera jest trwały, bo CPython nie uruchamia się
/// drugi raz w tym samym procesie).
actor BackendStartup {
    struct Report: Sendable {
        var initResult: InitResult
        var interpreterStartSeconds: Double
        var initSeconds: Double
        var bundledPacks: BundledProviderPacks.Report?
    }

    let environment: AppEnvironment
    private let transport: PythonTransport
    private var completed: Report?
    private var inFlight: Task<Report, any Error>?

    init(environment: AppEnvironment, transport: PythonTransport) {
        self.environment = environment
        self.transport = transport
    }

    /// Wynik startu, jeśli już się udał.
    var report: Report? { completed }

    /// Czeka na start (wspólny dla wszystkich wołających). Anulowanie zadania
    /// wołającego zwalnia tylko jego; start trwa dalej dla pozostałych.
    func run() async throws -> Report {
        if let completed {
            return completed
        }
        let task: Task<Report, any Error>
        if let inFlight {
            task = inFlight
        } else {
            let environment = self.environment
            let transport = self.transport
            task = Task.detached(priority: .userInitiated) {
                try await Self.perform(environment: environment, transport: transport)
            }
            inFlight = task
        }
        do {
            let report = try await awaitCancellable(task)
            completed = report
            inFlight = nil
            return report
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if inFlight == task {
                inFlight = nil
            }
            throw BridgeError.wrapping(error)
        }
    }

    private static func perform(environment: AppEnvironment, transport: PythonTransport) async throws -> Report {
        do {
            try environment.prepareDirectories()
        } catch {
            throw BridgeError(
                code: .io,
                message: "Nie udało się przygotować katalogów aplikacji. Sprawdź, czy w telefonie jest wolne miejsce.",
                details: "\(error)"
            )
        }
        var bundled: BundledProviderPacks.Report?
        if environment.providerPacks == .bundled, let source = environment.bundledPacksDirectory {
            bundled = try BundledProviderPacks.install(from: source, to: environment.providersDirectory)
        }
        let startSeconds = try await transport.interpreter.start(environment.interpreterConfiguration)
        let backend = BridgeBackend(transport: transport)
        let started = DispatchTime.now().uptimeNanoseconds
        let initResult = try await backend.initialize(environment.initArguments)
        let initSeconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000_000
        return Report(
            initResult: initResult,
            interpreterStartSeconds: startSeconds,
            initSeconds: initSeconds,
            bundledPacks: bundled
        )
    }
}

/// Czeka na wynik zadania, ale anulowanie bieżącego zadania od razu zwalnia
/// czekającego (`CancellationError`); samo zadanie biegnie dalej.
func awaitCancellable<Value: Sendable>(_ task: Task<Value, any Error>) async throws -> Value {
    try Task.checkCancellation()
    let waiter = ResumeOnce<Value>()
    return try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Value, any Error>) in
            waiter.install(continuation)
            Task {
                let result = await task.result
                waiter.resume(with: result)
            }
        }
    } onCancel: {
        waiter.cancel()
    }
}
