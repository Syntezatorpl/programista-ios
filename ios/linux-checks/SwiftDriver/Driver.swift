// Kontrola na Linuksie przed przebiegiem macOS: ten sam kod mostu aplikacji
// (ios/Programista/Bridge/*.swift) skompilowany w trybie Swift 6 razem z ProgramistaKit
// i warstwą C (ProgramistaPython.c), uruchomiony:
// - na atrapie silnika (FakeEngine): błąd startu, mapowanie błędów warstwy C, brak
//   pamięci, anulowanie, kolejka, równoległość, wątek główny, start środowiska raz,
//   wariant z paczkami wbudowanymi, kopiowanie paczek wbudowanych;
// - na prawdziwym CPythonie 3.13 przez typowany `Backend` (`PythonBackend`).
//
// Użycie: AppBridgeCheck <zasoby> <katalog roboczy> [--fixtures <katalog>]
//         [--bundled-packs <katalog>] [--offline]

import Dispatch
import Foundation
import ProgramistaKit

@MainActor
final class Checker {
    private(set) var failures: [String] = []

    func check(_ condition: Bool, _ message: @autoclosure () -> String) {
        if condition {
            print("ok: \(message())")
        } else {
            print("BŁĄD: \(message())")
            failures.append(message())
        }
    }

    func section(_ title: String) {
        print("--- \(title) ---")
    }
}

func now() -> Double {
    Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
}

func seconds(_ value: Double) -> String {
    String(format: "%.3f s", value)
}

enum Fixtures {
    nonisolated(unsafe) static var directory: URL?

    /// Odpowiedź z przykładu (`{"method", "args", "response"}`) jako tekst JSON.
    static func response(_ name: String) -> String? {
        guard let directory,
              let data = try? Data(contentsOf: directory.appendingPathComponent("\(name).json")),
              let value = try? JSONValue(data: data),
              let response = value["response"],
              let encoded = try? response.data()
        else {
            return nil
        }
        return String(decoding: encoded, as: UTF8.self)
    }
}

@MainActor
@main
struct AppBridgeCheck {
    static func main() async {
        let arguments = CommandLine.arguments
        guard arguments.count >= 3 else {
            print("Użycie: AppBridgeCheck <zasoby> <katalog roboczy> [--fixtures <katalog>] [--bundled-packs <katalog>] [--offline]")
            exit(2)
        }
        let resources = arguments[1]
        let work = URL(fileURLWithPath: arguments[2], isDirectory: true)
        let offline = arguments.contains("--offline")
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        Fixtures.directory = value(after: "--fixtures").map { URL(fileURLWithPath: $0, isDirectory: true) }
        let bundledPacks = value(after: "--bundled-packs").map { URL(fileURLWithPath: $0, isDirectory: true) }

        let checker = Checker()
        await FakeChecks(checker: checker, work: work.appendingPathComponent("fake")).run()
        await RealChecks(
            checker: checker,
            resources: resources,
            work: work.appendingPathComponent("real"),
            offline: offline,
            bundledPacks: bundledPacks
        ).run()

        if checker.failures.isEmpty {
            print("Kontrola Swift (ProgramistaKit + most aplikacji + C + Python) na Linuksie: OK")
            exit(0)
        }
        print("NIEPOWODZENIA (\(checker.failures.count)):")
        for failure in checker.failures {
            print("- \(failure)")
        }
        exit(1)
    }
}

// MARK: - Atrapa silnika

@MainActor
struct FakeChecks {
    let checker: Checker
    let work: URL

    private var configuration: PythonInterpreter.Configuration {
        PythonInterpreter.Configuration(resourcePath: "/brak", pycachePath: nil)
    }

    func run() async {
        await startFailure()
        await layerErrors()
        await outOfMemory()
        await cancellation()
        await parallelismAndMainThread()
        await bundledUpdate()
        await startupOnce()
        bundledInstall()
        modeAndEnvironment()
    }

    private func check(_ condition: Bool, _ message: @autoclosure () -> String) {
        checker.check(condition, message())
    }

    private func startFailure() async {
        checker.section("atrapa: błąd startu interpretera")
        let engine = FakeEngine(startError: "ModuleNotFoundError: No module named 'programista_bridge'")
        let interpreter = PythonInterpreter(engine: engine)
        let backend = BridgeBackend(transport: PythonTransport(interpreter: interpreter, configuration: configuration))
        for attempt in 1...2 {
            do {
                _ = try await backend.ping()
                check(false, "próba \(attempt): oczekiwano błędu startu")
            } catch let error as BridgeError {
                check(error.code == .transport, "próba \(attempt): kod transport (\(error.code))")
                check(error.message == PythonFailure.startFailedMessage, "próba \(attempt): polski komunikat startu")
                check(error.details?.contains("ModuleNotFoundError") == true, "próba \(attempt): opis z warstwy C w details")
            } catch {
                check(false, "próba \(attempt): nieoczekiwany błąd \(error)")
            }
        }
        check(engine.starts == 1, "interpreter uruchamiany raz (startów: \(engine.starts))")
        check(engine.methods.isEmpty, "po błędzie startu nic nie trafia do Pythona")
        check(interpreter.metrics.startError != nil, "błąd startu w pomiarach")
    }

    private func layerErrors() async {
        checker.section("atrapa: błędy warstwy C i mostu")
        let engine = FakeEngine { method, _ in
            switch method {
            case "c_not_started": return #"{"ok": false, "error": {"code": "python_not_started", "message": "Interpreter Pythona nie został uruchomiony."}}"#
            case "c_bridge": return #"{"ok": false, "error": {"code": "bridge_unavailable", "message": "Traceback: ImportError"}}"#
            case "c_exception": return #"{"ok": false, "error": {"code": "python_exception", "message": "Traceback (most recent call last):\nUnicodeDecodeError"}}"#
            case "c_bad": return #"{"ok": false, "error": {"code": "bad_response", "message": "Most nie zwrócił tekstu."}}"#
            case "unknown": return #"{"ok": false, "error": {"code": "unknown_method", "message": "Nieznana metoda mostu: „unknown”."}}"#
            case "garbage": return "to nie jest JSON"
            default: return #"{"ok": true, "result": {"x": 1}}"#
            }
        }
        let transport = PythonTransport(interpreter: PythonInterpreter(engine: engine), configuration: configuration)
        let expectations: [(String, BridgeErrorCode, String)] = [
            ("c_not_started", .transport, PythonFailure.startFailedMessage),
            ("c_bridge", .transport, PythonFailure.bridgeUnavailableMessage),
            ("c_exception", .internalError, PythonFailure.pythonExceptionMessage),
            ("c_bad", .badResponse, PythonFailure.unreadableMessage),
        ]
        for (method, code, message) in expectations {
            do {
                _ = try await transport.call(method: method, arguments: Data("{}".utf8))
                check(false, "\(method): oczekiwano błędu")
            } catch let error as BridgeError {
                check(error.code == code && error.message == message, "\(method) → \(error.code): \(error.message)")
                check(error.details?.isEmpty == false, "\(method): opis techniczny tylko w details")
                check(!error.message.contains("Traceback"), "\(method): komunikat bez śladu stosu")
            } catch {
                check(false, "\(method): nieoczekiwany błąd \(error)")
            }
        }
        do {
            let data = try await transport.call(method: "unknown", arguments: Data())
            _ = try BridgeCoding.decodeResult(JSONValue.self, from: data, method: "unknown")
            check(false, "błąd kontraktu: oczekiwano BridgeError")
        } catch let error as BridgeError {
            check(error.code == .unknownMethod && error.message.hasPrefix("Nieznana metoda"), "błąd mostu przechodzi bez zmian: \(error.code)")
        } catch {
            check(false, "błąd kontraktu: nieoczekiwany \(error)")
        }
        do {
            let data = try await transport.call(method: "garbage", arguments: Data())
            _ = try BridgeCoding.decodeResult(JSONValue.self, from: data, method: "garbage")
            check(false, "nieczytelna odpowiedź: oczekiwano błędu")
        } catch let error as BridgeError {
            check(
                error.code == .badResponse && error.message.hasPrefix("Nie udało się odczytać odpowiedzi metody „garbage”"),
                "błąd dekodowania z polskim komunikatem: \(error.message)"
            )
        } catch {
            check(false, "nieczytelna odpowiedź: nieoczekiwany \(error)")
        }
        let empty = engine.arguments(of: "unknown").first
        check(empty == "{}", "puste argumenty wysyłane jako {} (\(empty ?? "-"))")
    }

    private func outOfMemory() async {
        checker.section("atrapa: brak pamięci w warstwie C")
        let engine = FakeEngine { _, _ in nil }
        let transport = PythonTransport(interpreter: PythonInterpreter(engine: engine), configuration: configuration)
        do {
            _ = try await transport.call(method: "ping", arguments: Data())
            check(false, "oczekiwano błędu braku pamięci")
        } catch let error as BridgeError {
            check(error.code == .transport && error.message == PythonFailure.outOfMemoryMessage, "brak pamięci → \(error.message)")
        } catch {
            check(false, "nieoczekiwany błąd \(error)")
        }
    }

    private func cancellation() async {
        checker.section("atrapa: anulowanie zwalnia czekającego")
        let engine = FakeEngine(delays: ["slow": 1.0])
        let interpreter = PythonInterpreter(engine: engine, maxConcurrentCalls: 1)
        let configuration = self.configuration
        let running = Task {
            try await interpreter.call(method: "slow", argumentsJSON: "{}", configuration: configuration)
        }
        try? await Task.sleep(for: .milliseconds(200))
        let queued = Task {
            try await interpreter.call(method: "queued", argumentsJSON: "{}", configuration: configuration)
        }
        try? await Task.sleep(for: .milliseconds(100))
        let cancelledAt = now()
        running.cancel()
        queued.cancel()
        for (name, task) in [("trwające", running), ("w kolejce", queued)] {
            do {
                _ = try await task.value
                check(false, "\(name): oczekiwano CancellationError")
            } catch is CancellationError {
                let waited = now() - cancelledAt
                check(waited < 0.3, "\(name): czekający zwolniony po \(seconds(waited))")
            } catch {
                check(false, "\(name): nieoczekiwany błąd \(error)")
            }
        }
        // Wywołanie w Pythonie kończy się w tle; jego wynik jest odrzucany.
        try? await Task.sleep(for: .milliseconds(1_200))
        let metrics = interpreter.metrics
        check(metrics.discardedResults == 1, "wynik anulowanego wywołania odrzucony (\(metrics.discardedResults))")
        check(metrics.skippedCancelledCalls == 1, "anulowane przed startem nie weszło do Pythona (\(metrics.skippedCancelledCalls))")
        check(engine.methods == ["slow"], "Python wykonał tylko trwające wywołanie: \(engine.methods)")
        do {
            let response = try await interpreter.call(method: "after", argumentsJSON: "{}", configuration: configuration)
            check(response.contains("\"ok\": true"), "po anulowaniu kolejne wywołania działają")
        } catch {
            check(false, "po anulowaniu: \(error)")
        }
    }

    private func parallelismAndMainThread() async {
        checker.section("atrapa: równoległość i wątek główny")
        let engine = FakeEngine(delays: ["slow": 0.4, "long": 1.0])
        let interpreter = PythonInterpreter(engine: engine)
        let configuration = self.configuration
        let started = now()
        let results = await withTaskGroup(of: Bool.self) { group -> [Bool] in
            for _ in 0..<8 {
                group.addTask {
                    (try? await interpreter.call(method: "slow", argumentsJSON: "{}", configuration: configuration)) != nil
                }
            }
            var collected: [Bool] = []
            for await result in group {
                collected.append(result)
            }
            return collected
        }
        let elapsed = now() - started
        check(results.count == 8 && results.allSatisfy { $0 }, "8 wywołań po 0,4 s zakończonych")
        check(elapsed < 1.2, "8 wywołań biegło równolegle: \(seconds(elapsed)) (szeregowo byłoby 3,2 s)")
        check(interpreter.metrics.maxConcurrentCalls == 8, "najwięcej naraz: \(interpreter.metrics.maxConcurrentCalls)")

        // Krótkie wywołanie nie czeka na długie.
        let long = Task {
            try await interpreter.call(method: "long", argumentsJSON: "{}", configuration: configuration)
        }
        try? await Task.sleep(for: .milliseconds(100))
        let shortStarted = now()
        _ = try? await interpreter.call(method: "short", argumentsJSON: "{}", configuration: configuration)
        let shortElapsed = now() - shortStarted
        check(shortElapsed < 0.3, "krótkie wywołanie w trakcie długiego: \(seconds(shortElapsed))")

        // Wątek główny nie jest blokowany: licznik na głównym aktorze tyka w czasie długiego wywołania.
        var ticks = 0
        var maxGap = 0.0
        var last = now()
        while !Task.isCancelled, now() - shortStarted < 0.7 {
            try? await Task.sleep(for: .milliseconds(10))
            let current = now()
            maxGap = max(maxGap, current - last)
            last = current
            ticks += 1
        }
        _ = try? await long.value
        check(ticks >= 20, "główny aktor działał w czasie wywołania: \(ticks) tyknięć, najdłuższa przerwa \(seconds(maxGap))")
        check(engine.callsOnMainThread == 0, "żadne wywołanie nie wykonało się na wątku głównym")
        check(interpreter.metrics.callsOnMainThread == 0 && !interpreter.metrics.startedOnMainThread, "pomiary: 0 wywołań i start poza wątkiem głównym")
    }

    private func bundledUpdate() async {
        checker.section("atrapa: update_providers w wariancie z paczkami wbudowanymi")
        guard let status = Fixtures.response("providers_status") else {
            check(false, "brak przykładu providers_status (--fixtures)")
            return
        }
        let engine = FakeEngine { method, _ in
            method == "providers_status" ? status : #"{"ok": false, "error": {"code": "network", "message": "Błąd sieci"}}"#
        }
        let transport = PythonTransport(
            interpreter: PythonInterpreter(engine: engine),
            configuration: configuration,
            providerPacks: .bundled
        )
        let backend = BridgeBackend(transport: transport)
        do {
            let result = try await backend.updateProviders(forceCheck: true)
            check(result.message == ProviderPacksMode.bundledUpdateMessage, "komunikat: \(result.message)")
            check(!result.changed && result.updated.isEmpty, "bez zmian paczek")
            check(!result.status.kinds.isEmpty, "stan paczek z providers_status (\(result.status.kinds.count) rodzaje)")
        } catch {
            check(false, "update_providers (wbudowane): \(error)")
        }
        check(!engine.methods.contains("update_providers"), "update_providers nie trafiło do Pythona: \(engine.methods)")
    }

    private func startupOnce() async {
        checker.section("atrapa: start środowiska raz, przed pierwszą metodą")
        guard let initResponse = Fixtures.response("init"), let sources = Fixtures.response("list_sources--radio"),
              let ping = Fixtures.response("ping")
        else {
            check(false, "brak przykładów init, ping i list_sources--radio (--fixtures)")
            return
        }
        let engine = FakeEngine(delays: ["init": 0.2]) { method, _ in
            switch method {
            case "init": return initResponse
            case "ping": return ping
            case "list_sources": return sources
            default: return #"{"ok": true, "result": {}}"#
            }
        }
        let root = work.appendingPathComponent("startup", isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        let environment = AppEnvironment(
            resourcePath: "/brak",
            supportDirectory: root.appendingPathComponent("Application Support"),
            cachesRoot: root.appendingPathComponent("Caches"),
            appVersion: "9.9.9",
            providerPacks: .live
        )
        let backend = PythonBackend(environment: environment, interpreter: PythonInterpreter(engine: engine))
        let counts = await withTaskGroup(of: Int.self) { group -> [Int] in
            for _ in 0..<5 {
                group.addTask { (try? await backend.listSources(kind: .radio, forceRefresh: false))?.count ?? -1 }
            }
            var collected: [Int] = []
            for await count in group {
                collected.append(count)
            }
            return collected
        }
        check(counts.count == 5 && counts.allSatisfy { $0 > 0 }, "5 równoległych list_sources po starcie: \(counts)")
        let inits = engine.arguments(of: "init")
        check(inits.count == 1, "init wywołane raz (\(inits.count))")
        check(engine.methods.first == "init", "init przed pierwszą metodą: \(engine.methods.prefix(2))")
        if let arguments = inits.first, let object = try? JSONValue(data: Data(arguments.utf8)) {
            check(object["data_dir"]?.stringValue == environment.dataDirectory.path, "init: data_dir")
            check(object["cache_dir"]?.stringValue == environment.cachesDirectory.path, "init: cache_dir")
            check(object["log_dir"]?.stringValue == environment.logsDirectory.path, "init: log_dir")
            check(object["app_version"]?.stringValue == "9.9.9", "init: app_version")
            check(object["reinit"] == .bool(false), "init: reinit false")
        } else {
            check(false, "init: argumenty nieczytelne")
        }
        let fileManager = FileManager.default
        for directory in [environment.dataDirectory, environment.providersDirectory, environment.cachesDirectory, environment.logsDirectory, environment.pycacheDirectory] {
            check(fileManager.fileExists(atPath: directory.path), "katalog utworzony: \(directory.lastPathComponent)")
        }
        do {
            _ = try await backend.ping()
            check(engine.methods.filter { $0 == "init" }.count == 1, "ping po starcie nie woła init ponownie")
        } catch {
            check(false, "ping: \(error)")
        }
        let report = await backend.startup.report
        check(report?.initResult.bridgeApiVersion == BridgeMethod.contractVersion, "raport startu z wersją kontraktu")
    }

    private func bundledInstall() {
        checker.section("paczki wbudowane: kopiowanie do <data_dir>/providers")
        let fileManager = FileManager.default
        let root = work.appendingPathComponent("bundled", isDirectory: true)
        try? fileManager.removeItem(at: root)
        let source = root.appendingPathComponent("provider_packs", isDirectory: true)
        let providers = root.appendingPathComponent("providers", isDirectory: true)
        func writePack(kind: String, version: String) throws {
            let directory = source.appendingPathComponent(kind).appendingPathComponent(version)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(#"{"kind": "\#(kind)", "version": "\#(version)"}"#.utf8).write(to: directory.appendingPathComponent("pack.json"))
        }
        func writeManifest(_ versions: [String: String]) throws {
            let packs = versions.map { "\"\($0.key)\": {\"version\": \"\($0.value)\"}" }.joined(separator: ", ")
            try Data("{\"format\": 1, \"packs\": {\(packs)}}".utf8).write(to: source.appendingPathComponent(BundledProviderPacks.manifestName))
        }
        do {
            try writePack(kind: "tv", version: "1.0.0")
            try writePack(kind: "radio", version: "1.0.0")
            try writeManifest(["tv": "1.0.0", "radio": "1.0.0"])
            try fileManager.createDirectory(at: providers, withIntermediateDirectories: true)
            try Data(#"{"archive": "0.9.0"}"#.utf8).write(to: providers.appendingPathComponent("active.json"))

            let first = try BundledProviderPacks.install(from: source, to: providers)
            check(first.copied && first.versions == ["tv": "1.0.0", "radio": "1.0.0"], "pierwsze uruchomienie kopiuje paczki")
            let active = BundledProviderPacks.activeVersions(in: providers)
            check(active == ["tv": "1.0.0", "radio": "1.0.0", "archive": "0.9.0"], "active.json: wbudowane + inne rodzaje bez zmian: \(active)")
            check(fileManager.fileExists(atPath: providers.appendingPathComponent("tv/1.0.0/pack.json").path), "paczka w układzie PackStore")

            let second = try BundledProviderPacks.install(from: source, to: providers)
            check(!second.copied, "kolejne uruchomienie tej samej wersji niczego nie kopiuje")

            try writePack(kind: "radio", version: "1.1.0")
            try writeManifest(["tv": "1.0.0", "radio": "1.1.0"])
            let third = try BundledProviderPacks.install(from: source, to: providers)
            check(third.copied && BundledProviderPacks.activeVersions(in: providers)["radio"] == "1.1.0", "nowa wersja aplikacji podmienia paczki")
        } catch {
            check(false, "paczki wbudowane: \(error)")
        }
        do {
            _ = try BundledProviderPacks.install(from: root.appendingPathComponent("brak"), to: providers)
            check(false, "brak paczek: oczekiwano błędu")
        } catch let error as BridgeError {
            check(error.code == .providerPack && error.message == BundledProviderPacks.missingMessage, "brak paczek → \(error.message)")
        } catch {
            check(false, "brak paczek: nieoczekiwany \(error)")
        }
    }

    private func modeAndEnvironment() {
        checker.section("flaga paczek i układ katalogów")
        let cases: [(Any?, ProviderPacksMode)] = [
            ("live", .live), ("bundled", .bundled), (" Bundled ", .bundled), (nil, .live),
            ("$(PROGRAMISTA_PROVIDER_PACKS)", .live), (5, .live),
        ]
        for (value, expected) in cases {
            check(ProviderPacksMode(infoValue: value) == expected, "ProgramistaProviderPacks=\(String(describing: value)) → \(expected)")
        }
        let root = URL(fileURLWithPath: "/kontener/Library", isDirectory: true)
        let environment = AppEnvironment(
            resourcePath: "/App.app",
            supportDirectory: root.appendingPathComponent("Application Support"),
            cachesRoot: root.appendingPathComponent("Caches"),
            appVersion: "0.0.3",
            providerPacks: .bundled
        )
        check(environment.dataDirectory.path == "/kontener/Library/Application Support/Programista", "dane w Application Support")
        check(environment.cachesDirectory.path == "/kontener/Library/Caches/Programista", "cache w Caches")
        check(environment.logsDirectory.path == "/kontener/Library/Caches/Programista/logs", "logi w Caches")
        check(environment.pycacheDirectory.path == "/kontener/Library/Caches/Programista/pycache", "kod bajtowy w Caches")
        check(environment.providersDirectory.path == "/kontener/Library/Application Support/Programista/providers", "paczki jak providers_dir mostu")
        check(environment.bundledPacksDirectory?.path == "/App.app/provider_packs", "paczki wbudowane w zasobach aplikacji")
        check(environment.interpreterConfiguration.pycachePath == environment.pycacheDirectory.path, "interpreter dostaje katalog .pyc")
    }
}

// MARK: - Prawdziwy CPython

@MainActor
struct RealChecks {
    let checker: Checker
    let resources: String
    let work: URL
    let offline: Bool
    let bundledPacks: URL?

    private func check(_ condition: Bool, _ message: @autoclosure () -> String) {
        checker.check(condition, message())
    }

    func run() async {
        checker.section("prawdziwy CPython: PythonBackend")
        // Serwer wyszukiwania autora zablokowany w tym procesie: rdzeń czyta adres
        // z PROGRAMISTA_HUB_BASE_URL przy imporcie, czyli przy starcie interpretera.
        setenv("PROGRAMISTA_HUB_BASE_URL", "http://127.0.0.1:9/programista-zablokowany", 1)
        try? FileManager.default.removeItem(at: work)
        let interpreter = PythonInterpreter(engine: CPythonEngine())
        let environment = AppEnvironment(
            resourcePath: resources,
            supportDirectory: work.appendingPathComponent("Application Support"),
            cachesRoot: work.appendingPathComponent("Caches"),
            appVersion: "linux-check",
            providerPacks: .live
        )
        let backend = PythonBackend(environment: environment, interpreter: interpreter)
        do {
            try await basics(backend: backend, environment: environment, interpreter: interpreter)
            if !offline {
                try await online(backend: backend, interpreter: interpreter)
            }
            if let bundledPacks {
                try await bundled(interpreter: interpreter, packs: bundledPacks)
            }
        } catch {
            check(false, "nieoczekiwany błąd: \(error)")
        }
    }

    private func basics(backend: PythonBackend, environment: AppEnvironment, interpreter: PythonInterpreter) async throws {
        let ping = try await backend.ping()
        check(ping.pythonVersion.hasPrefix("3.13."), "Python \(ping.pythonVersion)")
        check(ping.lxmlShimActive, "obejście lxml aktywne")
        check(!ping.dontWriteBytecode, "zapis .pyc włączony (do katalogu cache)")
        let metrics = interpreter.metrics
        print("start interpretera: \(seconds(metrics.startSeconds ?? -1)); pierwsze wywołanie: \(seconds(metrics.firstCallSeconds ?? -1))")

        let report = try await backend.startup.run()
        print("init: \(seconds(report.initSeconds))")
        check(report.initResult.paths.dataDir == environment.dataDirectory.path, "init: data_dir")
        check(report.initResult.paths.providersDir == environment.providersDirectory.path, "init: providers_dir jak w Swifcie")
        check(report.initResult.paths.logDir == environment.logsDirectory.path, "init: log_dir")
        check(report.initResult.appVersion == "linux-check", "init: wersja aplikacji")
        check(report.initResult.userAgent.hasPrefix("programista-ios/linux-check"), "User-Agent: \(report.initResult.userAgent)")

        let cache = try await backend.selftestCache()
        check(cache.jsonRoundtrip && cache.compressedRoundtrip, "cache SQLite: zapis i odczyt")

        let sources = try await backend.listSources(kind: .radio, forceRefresh: false)
        check(sources.count == 6, "6 wbudowanych stacji radiowych: \(sources.count)")
        let days = try await backend.listDays(kind: .radio, forceRefresh: false, pastDays: false)
        check(days.days.first == days.today, "dni radia od dziś")
        if let station = sources.sources.first {
            let stationDays = try await backend.daysForSource(kind: .radio, source: station, forceRefresh: false, pastDays: false)
            check(!stationDays.days.isEmpty, "days_for_source: \(stationDays.count)")
            let dayStations = try await backend.sourcesForDay(kind: .radio, day: days.today, forceRefresh: false, pastDays: false)
            check(dayStations.count > 0, "sources_for_day: \(dayStations.count)")

            let added = try await backend.favoriteAdd(kind: .radio, source: station)
            check(added.changed && added.isFavorite, "ulubione: dodano \(station.name)")
            let list = try await backend.favoritesList()
            check(list.favorites.contains { $0.sourceId == station.sourceId }, "ulubione: na liście")
            let favorites = try await backend.listSources(kind: .favorites, forceRefresh: false)
            check(favorites.sources.contains { $0.name == "Radio: \(station.name)" }, "ulubione: zakładka Ulubione z prefiksem")
            let removed = try await backend.favoriteRemove(kind: .radio, source: station)
            check(removed.changed && !removed.isFavorite, "ulubione: usunięto")
            let after = try await backend.favoritesList()
            check(after.count == 0, "ulubione: lista pusta")
        }

        let settings = try await backend.settings()
        let flipped = !settings.tvAccessibilityFilters.ad
        let updated = try await backend.updateSettings(SettingsUpdate(tvAccessibilityFilters: .init(ad: flipped)))
        check(updated.tvAccessibilityFilters.ad == flipped, "ustawienia: zapis filtra AD")
        let restored = try await backend.updateSettings(SettingsUpdate(tvAccessibilityFilters: .init(ad: settings.tvAccessibilityFilters.ad)))
        check(restored == settings, "ustawienia: przywrócone")

        let status = try await backend.providersStatus()
        check(status.providersDir == environment.providersDirectory.path, "providers_status: katalog paczek")
        check(status.kinds.first { $0.kind == .radio }?.source == .builtin, "radio z dostawcy wbudowanego przed aktualizacją")

        // Błędy przez typowane zaplecze.
        do {
            _ = try await backend.listSources(kind: ScheduleKind(rawValue: "telegazeta"), forceRefresh: false)
            check(false, "zły rodzaj: oczekiwano błędu")
        } catch let error as BridgeError {
            check(error.code == .badArgs, "zły rodzaj → bad_args: \(error.message)")
        }
        do {
            let data = try await backend.transport.call(method: "nie_ma_takiej_metody", arguments: Data())
            _ = try BridgeCoding.decodeResult(JSONValue.self, from: data, method: "nie_ma_takiej_metody")
            check(false, "nieznana metoda: oczekiwano błędu")
        } catch let error as BridgeError {
            check(error.code == .unknownMethod, "nieznana metoda → \(error.message)")
        }
        do {
            let data = try await backend.transport.call(method: "list_sources", arguments: Data(#"{"kind": "radio"}"#.utf8))
            _ = try BridgeCoding.decodeResult(PingInfo.self, from: data, method: "list_sources")
            check(false, "zły typ wyniku: oczekiwano błędu dekodowania")
        } catch let error as BridgeError {
            check(error.code == .badResponse && error.message.hasPrefix("Nie udało się odczytać odpowiedzi metody"), "błąd dekodowania → \(error.message)")
        }

        // Równoległe wywołania z prawdziwym GIL.
        let counts = await withTaskGroup(of: Int.self) { group -> [Int] in
            for index in 0..<16 {
                group.addTask {
                    if index % 2 == 0 {
                        return (try? await backend.listSources(kind: .radio, forceRefresh: false))?.count ?? -1
                    }
                    return (try? await backend.favoritesList()) != nil ? 6 : -1
                }
            }
            var collected: [Int] = []
            for await count in group {
                collected.append(count)
            }
            return collected
        }
        check(counts.count == 16 && counts.allSatisfy { $0 == 6 }, "16 równoległych wywołań: \(counts)")
        let parallel = interpreter.metrics
        // Wywołania trwają tu ułamki milisekundy, więc to, ile nałoży się w czasie, zależy
        // od przypadku — tylko wypis. Równoległość sprawdza deterministycznie atrapa
        // (8 naraz) i test na symulatorze z długim wywołaniem sieciowym.
        print("wywołania naraz w Pythonie: \(parallel.maxConcurrentCalls)")
        check(parallel.callsOnMainThread == 0 && !parallel.startedOnMainThread, "nic na wątku głównym (\(parallel.completedCalls) wywołań)")

        // Kod bajtowy w Caches, nie obok źródeł.
        let pycache = environment.pycacheDirectory
        let pycFiles = (FileManager.default.enumerator(atPath: pycache.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".pyc") }
        check(!pycFiles.isEmpty, "pliki .pyc w katalogu cache: \(pycFiles.count)")
    }

    private func online(backend: PythonBackend, interpreter: PythonInterpreter) async throws {
        checker.section("prawdziwy CPython: z siecią")
        // Anulowanie wywołania, które trwa w Pythonie (zapytanie HTTPS): czekający
        // jest zwalniany od razu, a Python kończy zapytanie w tle.
        let request = Task { try await backend.selftestHTTPS(url: nil) }
        try? await Task.sleep(for: .milliseconds(30))
        let cancelledAt = now()
        request.cancel()
        do {
            _ = try await request.value
            check(false, "anulowane HTTPS: oczekiwano CancellationError")
        } catch is CancellationError {
            check(now() - cancelledAt < 0.3, "anulowane HTTPS: zwolnione po \(seconds(now() - cancelledAt))")
        } catch {
            check(false, "anulowane HTTPS: \(error)")
        }
        let ping = try await backend.ping()
        check(ping.initialized, "po anulowaniu most działa")

        let https = try await backend.selftestHTTPS(url: nil)
        check(https.requests.ok && https.urllib.ok, "HTTPS przez requests i urllib")

        let started = now()
        let update = try await backend.updateProviders(forceCheck: true)
        print("update_providers: \(update.message) (\(seconds(now() - started)))")
        check(update.loadErrors.isEmpty, "paczki załadowane bez błędów: \(update.loadErrors)")
        check(update.status.kinds.first { $0.kind == .radio }?.source == .pack, "radio z pobranej paczki")
        let sources = try await backend.listSources(kind: .radio, forceRefresh: false)
        check(sources.count > 6, "po aktualizacji więcej stacji: \(sources.count)")

        // Wyszukiwanie lokalne: po obejrzeniu ramówki, z zablokowanym serwerem autora.
        let days = try await backend.listDays(kind: .radio, forceRefresh: false, pastDays: false)
        var title: String?
        for station in sources.sources.prefix(8) where title == nil {
            if let schedule = try? await backend.schedule(kind: .radio, source: station, day: days.today, forceRefresh: false),
               let item = schedule.items.first(where: { $0.title.count >= 4 }) {
                title = item.title
            }
        }
        if let title {
            let word = String(title.split(separator: " ").max { $0.count < $1.count } ?? Substring(title))
            let results = try await backend.search(query: word, kinds: nil)
            check(results.mode == .local, "wyszukiwanie lokalne (serwer zablokowany): \(results.mode?.rawValue ?? "-")")
            check(results.count > 0, "wyszukiwanie „\(word)”: \(results.count) wyników, \(results.statusText)")
            check(results.warning != nil, "ostrzeżenie o serwerze: \(results.warning ?? "-")")
        } else {
            print("UWAGA: żadna z 8 stacji radiowych nie dała ramówki — wyszukiwanie lokalne pominięte (serwisy niedostępne?)")
        }
        print("Pomiary: \(interpreter.metrics)")
    }

    private func bundled(interpreter: PythonInterpreter, packs: URL) async throws {
        checker.section("prawdziwy CPython: paczki wbudowane (bez sieci)")
        let root = work.appendingPathComponent("bundled", isDirectory: true)
        var environment = AppEnvironment(
            resourcePath: resources,
            supportDirectory: root.appendingPathComponent("Application Support"),
            cachesRoot: root.appendingPathComponent("Caches"),
            appVersion: "linux-check-bundled",
            providerPacks: .bundled
        )
        environment.bundledPacksDirectory = packs
        let backend = PythonBackend(environment: environment, interpreter: interpreter)
        let report = try await backend.startup.run()
        check(report.bundledPacks?.copied == true, "paczki wbudowane skopiowane: \(report.bundledPacks?.versions ?? [:])")
        let radio = report.initResult.providers.kinds.first { $0.kind == .radio }
        check(radio?.source == .pack && radio?.activeVersion == report.bundledPacks?.versions["radio"], "radio z paczki wbudowanej \(radio?.activeVersion ?? "-") bez aktualizacji")
        check(report.initResult.providers.kinds.allSatisfy { $0.loadError == nil }, "paczki wbudowane ładują się bez błędów")
        let sources = try await backend.listSources(kind: .radio, forceRefresh: false)
        check(sources.count > 6, "stacje radiowe z paczki wbudowanej: \(sources.count)")
        let update = try await backend.updateProviders(forceCheck: true)
        check(update.message == ProviderPacksMode.bundledUpdateMessage && !update.changed, "update_providers: \(update.message)")
    }
}
