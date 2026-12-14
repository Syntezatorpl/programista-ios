import Foundation
import ProgramistaKit
import XCTest
@testable import Programista

/// Testy integracyjne kroku 6 na symulatorze: prawdziwy osadzony CPython przez
/// `PythonBackend` (typowany `Backend` z ProgramistaKit nad `PythonTransport`).
///
/// Testy z kroku 2 (ping, cache SQLite, HTTPS, pobranie paczek) są przeniesione na
/// nowe zaplecze. Testy zależne od żywych serwisów odróżniają „serwis niedostępny”
/// od błędu aplikacji (`Live`). Serwer wyszukiwania autora jest zablokowany
/// (`TestBackend.blockedHubURL`): wyszukiwanie sprawdzane jest wyłącznie lokalnie.
///
/// Każdy pomiar trafia do wiersza `PROGRAMISTA-METRYKA` w logu przebiegu CI.
/// XCTest wykonuje metody w kolejności nazw (test01…, test02…).
final class PythonBackendIntegrationTests: XCTestCase {
    private var backend: PythonBackend { TestBackend.shared }
    private var environment: AppEnvironment { TestBackend.shared.environment }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    // MARK: - Start

    func test01_interpreterStartsOnceOffMainThread() async throws {
        let configuration = environment.interpreterConfiguration
        let seconds = try await TestBackend.interpreter.start(configuration)
        TestLog.metric("start_interpretera_s", seconds)
        let again = try await TestBackend.interpreter.start(configuration)
        XCTAssertEqual(again, seconds, "drugi start zwraca wynik pierwszego (interpreter uruchamiany raz)")
        XCTAssertFalse(TestBackend.interpreter.metrics.startedOnMainThread, "start poza wątkiem głównym")
    }

    func test02_pingReportsPythonModulesAndBytecodeCache() async throws {
        let ping = try await backend.ping()
        if let first = TestBackend.interpreter.metrics.firstCallSeconds {
            TestLog.metric("pierwsze_wywolanie_mostu_s", first)
        }
        XCTAssertTrue(ping.pythonVersion.hasPrefix("3.13."), ping.pythonVersion)
        XCTAssertEqual(ping.platform, "ios")
        XCTAssertEqual(ping.coreVersion, "0.2.0")
        XCTAssertTrue(ping.lxmlShimActive, "na iOS nie ma lxml, obejście powinno być aktywne")
        XCTAssertTrue(ping.sslCertFileSetByBridge, "SSL_CERT_FILE: \(ping.sslCertFile ?? "brak")")
        XCTAssertTrue(ping.sslCertFile?.hasSuffix("/app_packages/certifi/cacert.pem") ?? false, ping.sslCertFile ?? "brak")
        XCTAssertFalse(ping.dontWriteBytecode, "kod bajtowy zapisywany (do katalogu w Caches)")
        XCTAssertEqual(Set(ping.modules.map(\.name)), ["ssl", "hashlib", "sqlite3", "zlib", "xml.etree.ElementTree", "bs4"])
        for module in ping.modules {
            XCTAssertTrue(module.ok, "\(module.name): \(module.detail)")
        }
        XCTAssertEqual(Set(ping.methods), Set(BridgeMethod.allCases.map(\.rawValue)), "metody mostu zgodne z pakietem")
        TestLog.note("PING", "Python \(ping.pythonVersion), \(ping.os.system) \(ping.os.release), model \(ping.os.model ?? "-")")
    }

    func test03_startupInitializesOnceWithPathsAndBackupExclusion() async throws {
        let report = try await TestLog.timed("start_srodowiska_s") { try await backend.startup.run() }
        TestLog.metric("init_s", report.initSeconds)
        let paths = report.initResult.paths
        XCTAssertTrue(paths.dataDir.hasSuffix("/Library/Application Support/Programista"), paths.dataDir)
        XCTAssertTrue(paths.cacheDir.hasSuffix("/Library/Caches/Programista"), paths.cacheDir)
        XCTAssertTrue(paths.logDir.hasSuffix("/Library/Caches/Programista/logs"), paths.logDir)
        XCTAssertEqual(paths.providersDir, environment.providersDirectory.path)
        let bundlePath = Bundle.main.bundlePath
        for path in [paths.dataDir, paths.cacheDir, paths.logDir, paths.providersDir, paths.cacheDb, paths.searchDb] {
            XCTAssertFalse(path.hasPrefix(bundlePath), "nic w paczce aplikacji: \(path)")
        }
        XCTAssertEqual(AppEnvironment.isExcludedFromBackup(environment.providersDirectory), true, "paczki dostawców poza kopią zapasową")
        XCTAssertEqual(report.initResult.appVersion, environment.appVersion)
        XCTAssertTrue(report.initResult.userAgent.hasPrefix("programista-ios/"), report.initResult.userAgent)
        XCTAssertEqual(report.initResult.bridgeApiVersion, BridgeMethod.contractVersion)
        XCTAssertEqual(environment.providerPacks, .live, "testy budują wariant domyślny")

        // Ponowny start i `init` z tymi samymi argumentami nie tworzą nowego środowiska.
        let again = try await backend.startup.run()
        XCTAssertEqual(again.initResult.paths, report.initResult.paths)
        let reused = try await backend.initialize(environment.initArguments)
        XCTAssertTrue(reused.reused, "init z tymi samymi argumentami: reused")
    }

    func test04_sqliteCacheWriteAndRead() async throws {
        let result = try await backend.selftestCache()
        XCTAssertTrue(result.jsonRoundtrip)
        XCTAssertTrue(result.compressedRoundtrip)
        XCTAssertTrue(result.path.contains("/Library/Caches/Programista/"), result.path)
        XCTAssertGreaterThan(result.sizeBytes, 0)
    }

    func test05_realHttpsRequest() async throws {
        let result = try await TestLog.timed("https_s") { try await backend.selftestHTTPS(url: nil) }
        if !result.requests.ok && !result.urllib.ok {
            throw XCTSkip("Brak połączenia z GitHubem: \(result.requests.error ?? "-"), \(result.urllib.error ?? "-")")
        }
        XCTAssertTrue(result.requests.ok, "requests: \(result.requests.error ?? "-")")
        XCTAssertTrue(result.urllib.ok, "urllib: \(result.urllib.error ?? "-")")
    }

    /// Sedno wariantu A: pobranie paczek dostawców do katalogu zapisywalnego i załadowanie
    /// pobranego kodu (z kroku 2, teraz przez typowane zaplecze).
    func test06_updateProvidersDownloadsAndLoadsPacks() async throws {
        let before = try await backend.listSources(kind: .radio, forceRefresh: false)
        TestLog.metric("stacje_radiowe_przed", Double(before.count))
        let update: UpdateProvidersResult
        do {
            update = try await TestLog.timed("update_providers_s") { try await backend.updateProviders(forceCheck: true) }
        } catch {
            if let problem = Live.serviceProblem(error, context: "update_providers") {
                throw XCTSkip(problem)
            }
            return
        }
        TestLog.note("UPDATE", update.message)
        XCTAssertEqual(update.loadErrors, [:], "błędy ładowania paczek")
        let status = try await backend.providersStatus()
        let radio = try XCTUnwrap(status.kinds.first { $0.kind == .radio })
        XCTAssertEqual(radio.source, .pack, "radio z pobranej paczki")
        XCTAssertNotNil(radio.activeVersion)
        XCTAssertTrue(status.providersDir.contains("/Library/Application Support/Programista/"), status.providersDir)
        XCTAssertFalse(status.providersDir.hasPrefix(Bundle.main.bundlePath), "paczki nie mogą być w paczce aplikacji")

        let after = try await backend.listSources(kind: .radio, forceRefresh: false)
        TestLog.metric("stacje_radiowe_po", Double(after.count))
        XCTAssertGreaterThan(after.count, 6, "więcej stacji niż 6 wbudowanych")
    }

    // MARK: - Listy, ramówki, szczegóły

    func test07_listsOfStationsAndDays() async throws {
        let radioDays = try await TestLog.timed("list_days_radio_s") { try await backend.listDays(kind: .radio, forceRefresh: false, pastDays: false) }
        XCTAssertEqual(radioDays.days.first, radioDays.today, "dni radia od dziś")
        let label = DayLabels.label(for: radioDays.today, today: radioDays.today)
        TestLog.note("ETYKIETA-DNIA", label)
        XCTAssertTrue(label.hasPrefix("Dziś, "), label)

        let radio = try await backend.listSources(kind: .radio, forceRefresh: false)
        XCTAssertGreaterThan(radio.count, 0)
        let station = try XCTUnwrap(radio.sources.first)
        let stationDays = try await TestLog.timed("days_for_source_s") {
            try await backend.daysForSource(kind: .radio, source: station, forceRefresh: false, pastDays: false)
        }
        XCTAssertEqual(stationDays.source.sourceId, station.sourceId)
        let dayStations = try await TestLog.timed("sources_for_day_s") {
            try await backend.sourcesForDay(kind: .radio, day: radioDays.today, forceRefresh: false, pastDays: false)
        }
        XCTAssertGreaterThan(dayStations.count, 0)

        do {
            let tvDays = try await TestLog.timed("list_days_tv_s") { try await backend.listDays(kind: .tv, forceRefresh: false, pastDays: false) }
            XCTAssertGreaterThan(tvDays.count, 0)
            let tv = try await TestLog.timed("list_sources_tv_s") { try await backend.listSources(kind: .tv, forceRefresh: false) }
            TestLog.metric("stacje_tv", Double(tv.count))
            XCTAssertGreaterThan(tv.count, 10)
        } catch {
            if let problem = Live.serviceProblem(error, context: "listy TV") {
                throw XCTSkip(problem)
            }
        }
    }

    func test08_scheduleAndDetailsForTvStation() async throws {
        var problems: [String] = []
        let item = try await Live.scheduleAndDetails(
            kind: .tv, preferred: ["TVP 1", "TVP 2", "Polsat", "TVN"], backend: backend, problems: &problems
        )
        if item == nil {
            throw XCTSkip("Żadna stacja TV nie dała ramówki: \(problems.joined(separator: " | "))")
        }
    }

    func test09_scheduleAndDetailsForRadioStation() async throws {
        var problems: [String] = []
        let item = try await Live.scheduleAndDetails(
            kind: .radio, preferred: ["Polskie Radio Jedynka", "Jedynka", "Trójka", "RMF FM", "Radio ZET"],
            backend: backend, problems: &problems
        )
        if item == nil {
            throw XCTSkip("Żadna stacja radiowa nie dała ramówki: \(problems.joined(separator: " | "))")
        }
    }

    // MARK: - Ulubione, ustawienia, wyszukiwanie lokalne

    func test10_favoritesAddListRemove() async throws {
        let radio = try await backend.listSources(kind: .radio, forceRefresh: false)
        let station = try XCTUnwrap(radio.sources.first { $0.isFavorite != true })
        let added = try await backend.favoriteAdd(kind: .radio, source: station)
        XCTAssertTrue(added.changed && added.isFavorite, added.message ?? "-")
        let list = try await backend.favoritesList()
        XCTAssertTrue(list.favorites.contains { $0.sourceId == station.sourceId && $0.kind == .radio }, "na liście ulubionych")
        let tab = try await backend.listSources(kind: .favorites, forceRefresh: false)
        XCTAssertTrue(tab.sources.contains { $0.name == "Radio: \(station.name)" }, "zakładka Ulubione z prefiksem")
        let marked = try await backend.listSources(kind: .radio, forceRefresh: false)
        XCTAssertEqual(marked.sources.first { $0.id == station.id }?.isFavorite, true, "is_favorite w liście radia")

        let removed = try await backend.favoriteRemove(kind: .radio, source: station)
        XCTAssertTrue(removed.changed && !removed.isFavorite, removed.message ?? "-")
        let after = try await backend.favoritesList()
        XCTAssertFalse(after.favorites.contains { $0.sourceId == station.sourceId }, "usunięta z ulubionych")
    }

    func test11_settingsRoundtrip() async throws {
        let original = try await backend.settings()
        let flipped = !original.searchKindFilters.archive
        let changed = try await backend.updateSettings(SettingsUpdate(searchKindFilters: .init(archive: flipped)))
        XCTAssertEqual(changed.searchKindFilters.archive, flipped)
        XCTAssertEqual(changed.tvAccessibilityFilters, original.tvAccessibilityFilters, "inne pola bez zmian")
        let reread = try await backend.settings()
        XCTAssertEqual(reread, changed, "zapisane w settings.json")
        let restored = try await backend.updateSettings(SettingsUpdate(searchKindFilters: .init(archive: original.searchKindFilters.archive)))
        XCTAssertEqual(restored, original)
    }

    func test12_localSearchAfterViewingSchedule() async throws {
        var problems: [String] = []
        let viewed = try await Live.scheduleAndDetails(kind: .radio, preferred: ["Polskie Radio Jedynka", "Jedynka"], backend: backend, problems: &problems)
        guard let item = viewed else {
            throw XCTSkip("Brak obejrzanej ramówki do wyszukania: \(problems.joined(separator: " | "))")
        }
        let word = String(item.title.split(separator: " ").max { $0.count < $1.count } ?? Substring(item.title))
        let results = try await TestLog.timed("search_lokalne_s") { try await backend.search(query: word, kinds: [.radio]) }
        TestLog.note("WYSZUKIWANIE", "„\(word)”: \(results.statusText); \(results.warning ?? "-")")
        XCTAssertEqual(results.mode, .local, "serwer autora zablokowany — wyniki z lokalnego indeksu")
        XCTAssertNotNil(results.warning, "ostrzeżenie o braku połączenia z serwerem wyszukiwania")
        XCTAssertGreaterThan(results.count, 0, "obejrzana ramówka jest w lokalnym indeksie")
        let searchId = try XCTUnwrap(results.searchId)
        let source = try XCTUnwrap(results.sources.first)
        let day = try XCTUnwrap(results.days.first?.day)
        let schedule = try await backend.searchSchedule(searchId: searchId, source: source, day: day)
        XCTAssertEqual(schedule.searchId, searchId)
    }

    // MARK: - Analiza udogodnień

    func test13_accessibilityAnalysisStartAndCancel() async throws {
        let started: A11yJobStatus
        do {
            started = try await TestLog.timed("a11y_index_start_s") { try await backend.a11yIndexStart(forceRefresh: false, rebuild: true) }
        } catch {
            if let problem = Live.serviceProblem(error, context: "a11y_index_start") {
                throw XCTSkip(problem)
            }
            return
        }
        let jobId = try XCTUnwrap(started.jobId, "zadanie ma identyfikator")
        TestLog.note("A11Y-START", "\(jobId): \(started.state.rawValue), \(started.message)")
        let progress = try await backend.a11yIndexStatus(jobId: jobId, waitMilliseconds: 800)
        TestLog.note("A11Y-POSTEP", "\(progress.state.rawValue) \(progress.percent ?? -1)% \(progress.done ?? -1)/\(progress.total ?? -1)")

        let cancelRequested = TestLog.now()
        let cancel = try await backend.a11yIndexCancel(jobId: jobId)
        XCTAssertTrue(cancel.cancelRequested == true || cancel.state.isFinished, "anulowanie przyjęte: \(cancel.state.rawValue)")
        var status = cancel
        while !status.state.isFinished, TestLog.now() - cancelRequested < 90 {
            status = try await backend.a11yIndexStatus(jobId: jobId, waitMilliseconds: 1_000)
        }
        TestLog.metric("a11y_anulowanie_do_konca_s", TestLog.now() - cancelRequested)
        TestLog.note("A11Y-KONIEC", "\(status.state.rawValue): \(status.message)")
        XCTAssertTrue(status.state.isFinished, "zadanie zakończone po anulowaniu")
        if status.state == .failed, let error = status.error?.bridgeError, !Live.isServiceSide(error) {
            XCTFail("analiza: błąd aplikacji \(error.code): \(error.message)")
        }
        XCTAssertTrue([A11yJobState.cancelled, .done, .failed].contains(status.state), status.state.rawValue)
    }

    // MARK: - Współbieżność, wątek główny, anulowanie

    func test14_parallelCallsDoNotBlockEachOther() async throws {
        let backend = self.backend
        // Długie wywołanie: dni radia z pominięciem cache (kilka stron stacji przez sieć).
        let longStarted = TestLog.now()
        let long = Task { try await backend.listDays(kind: .radio, forceRefresh: true, pastDays: false) }
        try await Task.sleep(nanoseconds: 50_000_000)

        let shortStarted = TestLog.now()
        let durations = try await withThrowingTaskGroup(of: Double.self) { group -> [Double] in
            let operations: [@Sendable () async throws -> Void] = [
                { _ = try await backend.ping() },
                { _ = try await backend.favoritesList() },
                { _ = try await backend.settings() },
                { _ = try await backend.providersStatus() },
                { _ = try await backend.logPath() },
                { _ = try await backend.listSources(kind: .radio, forceRefresh: false) },
                { _ = try await backend.listSources(kind: .favorites, forceRefresh: false) },
                { _ = try await backend.diagnostics() },
            ]
            for operation in operations {
                group.addTask {
                    let started = TestLog.now()
                    try await operation()
                    return TestLog.now() - started
                }
            }
            var collected: [Double] = []
            for try await duration in group {
                collected.append(duration)
            }
            return collected
        }
        let shortTotal = TestLog.now() - shortStarted
        var longError: Error?
        do {
            _ = try await long.value
        } catch {
            longError = error
        }
        let longTotal = TestLog.now() - longStarted
        TestLog.metric("rownolegle_8_krotkich_s", shortTotal)
        TestLog.metric("rownolegle_najdluzsze_krotkie_s", durations.max() ?? -1)
        TestLog.metric("rownolegle_dlugie_s", longTotal)
        TestLog.metric("rownolegle_max_naraz", Double(TestBackend.interpreter.metrics.maxConcurrentCalls))
        XCTAssertEqual(durations.count, 8)
        XCTAssertLessThan(durations.max() ?? 99, 2.0, "krótkie wywołania nie czekają na długie")
        XCTAssertGreaterThan(TestBackend.interpreter.metrics.maxConcurrentCalls, 1, "kilka wywołań naraz w Pythonie")
        if let longError {
            // Błąd serwisu tylko do logu; błąd aplikacji wywraca test.
            _ = Live.serviceProblem(longError, context: "list_days radio (wymuszone)")
        }
    }

    @MainActor
    func test15_mainThreadIsNotBlockedDuringCalls() async throws {
        let backend = self.backend
        let long = Task.detached { try await backend.listDays(kind: .radio, forceRefresh: true, pastDays: false) }
        let started = TestLog.now()
        var last = started
        var maxGap = 0.0
        var ticks = 0
        // Główny aktor tyka co 20 ms, gdy Python pracuje w tle.
        while TestLog.now() - started < 1.5 {
            try await Task.sleep(nanoseconds: 20_000_000)
            let current = TestLog.now()
            maxGap = max(maxGap, current - last)
            last = current
            ticks += 1
        }
        _ = try? await long.value
        TestLog.metric("watek_glowny_najdluzsza_przerwa_s", maxGap)
        TestLog.metric("watek_glowny_tykniecia", Double(ticks))
        XCTAssertLessThan(maxGap, 0.25, "wątek główny nie był blokowany")
        XCTAssertGreaterThan(ticks, 30)
        let metrics = TestBackend.interpreter.metrics
        XCTAssertEqual(metrics.callsOnMainThread, 0, "żadne wywołanie mostu na wątku głównym")
        XCTAssertFalse(metrics.startedOnMainThread)
        TestLog.note("POMIARY", "\(metrics)")
    }

    func test16_cancellationReleasesWaitingCaller() async throws {
        let backend = self.backend
        let discardedBefore = TestBackend.interpreter.metrics.discardedResults
        let task = Task { try await backend.listDays(kind: .radio, forceRefresh: true, pastDays: false) }
        try await Task.sleep(nanoseconds: 100_000_000)
        let cancelled = TestLog.now()
        task.cancel()
        do {
            _ = try await task.value
            TestLog.note("ANULOWANIE", "wywołanie skończyło się przed anulowaniem — pomiar niemiarodajny")
        } catch is CancellationError {
            let released = TestLog.now() - cancelled
            TestLog.metric("anulowanie_zwolnienie_s", released)
            XCTAssertLessThan(released, 0.3, "czekający zwolniony od razu")
            // Python kończy wywołanie w tle; jego wynik jest odrzucany.
            let waitStarted = TestLog.now()
            while TestBackend.interpreter.metrics.discardedResults == discardedBefore, TestLog.now() - waitStarted < 60 {
                try await Task.sleep(nanoseconds: 200_000_000)
            }
            TestLog.metric("anulowanie_python_konczy_w_tle_s", TestLog.now() - cancelled)
            XCTAssertGreaterThan(TestBackend.interpreter.metrics.discardedResults, discardedBefore, "wynik anulowanego wywołania odrzucony")
        }
        let ping = try await backend.ping()
        XCTAssertTrue(ping.initialized, "most działa po anulowaniu")
    }

    // MARK: - Błędy i paczka aplikacji

    func test17_errorsBecomeBridgeErrorsWithPolishMessages() async throws {
        do {
            _ = try await backend.listSources(kind: ScheduleKind(rawValue: "telegazeta"), forceRefresh: false)
            XCTFail("oczekiwano błędu")
        } catch let error as BridgeError {
            XCTAssertEqual(error.code, .badArgs)
            XCTAssertFalse(error.message.isEmpty)
        }
        do {
            let data = try await backend.transport.call(method: "nie_ma_takiej_metody", arguments: Data())
            _ = try BridgeCoding.decodeResult(JSONValue.self, from: data, method: "nie_ma_takiej_metody")
            XCTFail("oczekiwano błędu")
        } catch let error as BridgeError {
            XCTAssertEqual(error.code, .unknownMethod)
            XCTAssertTrue(error.message.hasPrefix("Nieznana metoda"), error.message)
        }
        do {
            let data = try await backend.transport.call(method: "list_sources", arguments: Data(#"{"kind": "radio"}"#.utf8))
            _ = try BridgeCoding.decodeResult(PingInfo.self, from: data, method: "list_sources")
            XCTFail("oczekiwano błędu dekodowania")
        } catch let error as BridgeError {
            XCTAssertEqual(error.code, .badResponse)
            XCTAssertTrue(error.message.hasPrefix("Nie udało się odczytać odpowiedzi metody „list_sources”"), error.message)
        }
        // Wyjątek Pythona z warstwy C (python_exception) i błąd startu: komunikaty bez śladu stosu.
        let mapped = PythonFailure.layerError(in: #"{"ok": false, "error": {"code": "python_exception", "message": "Traceback (most recent call last): …"}}"#)
        XCTAssertEqual(mapped?.code, .internalError)
        XCTAssertEqual(mapped?.message, PythonFailure.pythonExceptionMessage)
        XCTAssertFalse(PythonFailure.startFailed(details: "x").message.contains("x"))
    }

    func test18_nothingWrittenIntoAppBundle() throws {
        let bundle = Bundle.main.bundleURL
        var written: [String] = []
        if let files = FileManager.default.enumerator(at: bundle, includingPropertiesForKeys: nil) {
            for case let url as URL in files where url.lastPathComponent == "__pycache__" || url.pathExtension == "pyc" {
                written.append(url.path.replacingOccurrences(of: bundle.path, with: ""))
            }
        }
        XCTAssertEqual(written, [], "kod bajtowy lub pliki w paczce aplikacji")
        let pycache = environment.pycacheDirectory
        let compiled = (FileManager.default.enumerator(atPath: pycache.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".pyc") }
        TestLog.metric("pliki_pyc_w_caches", Double(compiled.count))
        XCTAssertGreaterThan(compiled.count, 0, "kod bajtowy w Library/Caches/Programista/pycache")
        XCTAssertNil(try? FileManager.default.contentsOfDirectory(atPath: bundle.appendingPathComponent("provider_packs").path), "wariant live: bez paczek w aplikacji")
        TestLog.note("POMIARY-KONIEC", "\(TestBackend.interpreter.metrics)")
    }
}
