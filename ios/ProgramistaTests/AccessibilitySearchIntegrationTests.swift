import Foundation
import ProgramistaKit
import XCTest
@testable import Programista

/// Krok 9: zakładki udogodnień i Szukaj na prawdziwym moście — te same modele, które
/// rysuje interfejs (`AccessibilityTabModel`, `SearchModel`, `ProgramListModel`,
/// `ProgramDetailsModel`). Błędy serwisów nie wywracają testu (`Live`), błędy aplikacji — tak.
///
/// Serwer wyszukiwania autora jest zablokowany (`TestBackend.blockedHubURL`), więc
/// wyszukiwanie sprawdza ścieżkę bez sieci: lokalny indeks obejrzanych ramówek, ostrzeżenie
/// i tekst „w pobranych danych”. Do serwera wyszukiwania nie idzie żadne zapytanie.
///
/// Klasa biegnie przed `PythonBackendIntegrationTests` (kolejność nazw), więc sama dba
/// o paczki dostawców (`update_providers` bez wymuszenia, jak aplikacja przy starcie).
/// Analiza udogodnień sięga do stron nadawców i plików EPG TV Puls (jak desktop przy
/// starcie); po `analysisLimit` sekundach jest przerywana, a test pomijany z opisem.
final class AccessibilitySearchIntegrationTests: XCTestCase {
    /// Najdłuższy czas analizy w teście (na komputerze na zimno około 35 s).
    /// Krok 11: było 90 s — w przebiegach Codemagic analiza trwała 47 s, 66 s i raz ponad 90 s
    /// (test pominięty). 180 s z zapasem na wolniejszą sieć; dłużej tylko wtedy, gdy sieć zawodzi.
    private let analysisLimit: Double = 180

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test40_accessibilityTabAnalysisListsAndLabels() async throws {
        let backend = TestBackend.shared
        do {
            let update = try await TestLog.timed("update_providers_krok9_s") { try await backend.updateProviders(forceCheck: false) }
            TestLog.note("UPDATE", update.message)
        } catch {
            if let problem = Live.serviceProblem(error, context: "update_providers") {
                throw XCTSkip(problem)
            }
            return
        }
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: backend, announcer: announcer)
        let model = AccessibilityTabModel(context: context)
        let original = try await backend.settings().tvAccessibilityFilters

        let started = TestLog.now()
        let load = Task { @MainActor in await model.loadIfNeeded() }
        let finished = await waitUntil(seconds: analysisLimit) {
            model.hasLoaded && !model.analysis.isAnalyzing && model.isSettled
        }
        if !finished {
            await model.perform(.cancel)
            let stopped = await waitUntil(seconds: 60) { !model.analysis.isAnalyzing }
            load.cancel()
            TestLog.note("A11Y-LIMIT", "analiza dłuższa niż \(Int(analysisLimit)) s; przerwana: \(stopped); \(model.analysisSection?.text ?? "-")")
            XCTAssertTrue(stopped, "przerwanie analizy kończy zadanie")
            if stopped {
                XCTAssertEqual(model.analysisSection?.action, .start, "po przerwaniu: „Analizuj udogodnienia”")
            }
            throw XCTSkip("Analiza udogodnień trwała dłużej niż \(Int(analysisLimit)) s (sieć w CI).")
        }
        await load.value
        TestLog.metric("udogodnienia_analiza_s", TestLog.now() - started)
        TestLog.note("A11Y-OGLOSZENIA", announcer.texts.joined(separator: " | "))

        if model.analysis.analysis == .failed {
            let error = try XCTUnwrap(model.analysis.analysisError)
            if Live.isServiceSide(error) {
                throw XCTSkip("Analiza: serwis niedostępny: \(error.message)")
            }
            XCTFail("analiza: błąd aplikacji \(error.code): \(error.message)")
            return
        }
        XCTAssertEqual(model.analysis.analysis, .finished)
        XCTAssertNil(model.analysisSection, "po analizie bez sekcji postępu")
        if let error = model.browser.stations.error {
            XCTFail("lista stacji po analizie: \(error.code) \(error.message)")
            return
        }
        let stations = model.browser.stationRows
        let days = model.browser.dayRows
        TestLog.note("A11Y-LISTY", "\(stations.count) stacji, \(days.count) dni; indeks: \(String(describing: model.browser.accessibilityIndex))")
        guard let station = stations.first(where: { !Live.isKnownBroken($0.station) }) else {
            throw XCTSkip("Żadna stacja nie ma dziś programów z udogodnieniami.")
        }
        XCTAssertTrue(stations.allSatisfy { $0.favoriteActionName == nil }, "bez ulubionych w tej zakładce")
        XCTAssertTrue(announcer.texts.contains { $0.hasPrefix("Analiza udogodnień zakończona: ") || $0.hasPrefix("Wczytano ") },
                      "ogłoszenie końca z liczbą: \(announcer.texts)")

        // Stacja → dni → programy → szczegóły; udogodnienia pełnymi słowami w etykiecie.
        let stationDays = model.browser.makeStationDays(for: station.station)
        await stationDays.loadIfNeeded()
        if let error = stationDays.days.error {
            XCTFail("dni \(station.station.name): \(error.code) \(error.message)")
            return
        }
        let day = try XCTUnwrap(stationDays.preferredFocusDay, "dni stacji z udogodnieniami")
        let list = stationDays.makeProgramList(day: day)
        await list.loadIfNeeded()
        if let error = list.state.error {
            if Live.isServiceSide(error) {
                throw XCTSkip("Ramówka \(station.station.name): serwis niedostępny: \(error.message)")
            }
            XCTFail("ramówka \(station.station.name): \(error.code) \(error.message)")
            return
        }
        TestLog.note("A11Y-RAMOWKA", "\(list.title): \(list.rows.count) z \(list.allCount ?? -1); pierwszy „\(list.rows.first?.accessibilityLabel ?? list.state.emptyMessage ?? "-")”")
        for row in list.rows {
            let features = try XCTUnwrap(row.featuresText, "program bez udogodnień po filtrach: \(row.accessibilityLabel)")
            XCTAssertTrue(row.accessibilityLabel.hasSuffix(features), "udogodnienia na końcu etykiety: \(row.accessibilityLabel)")
            for code in [", AD", ", JM", ", N,"] {
                XCTAssertFalse(row.accessibilityLabel.contains(code), "skrót \(code) w etykiecie: \(row.accessibilityLabel)")
            }
        }
        if let row = list.rows.first {
            let details = list.makeDetails(for: row)
            await details.loadIfNeeded()
            if let error = details.state.error, !Live.isServiceSide(error) {
                XCTFail("szczegóły: \(error.code) \(error.message)")
            }
            XCTAssertTrue(details.headerAccessibilityLabel.contains(row.featuresText ?? "-"), details.headerAccessibilityLabel)
        }

        // Filtr: zapis, listy od nowa bez nowej analizy, ogłoszenie wyniku; potem przywrócenie.
        let analysesBefore = announcer.texts.filter { $0.hasPrefix("Analiza udogodnień zakończona") }.count
        let before = announcer.texts.count
        await model.setFilter(.subtitles, enabled: !original.n)
        let saved = try await backend.settings().tvAccessibilityFilters
        XCTAssertEqual(saved.n, !original.n, "filtr zapisany w ustawieniach")
        let afterFilter = Array(announcer.texts.dropFirst(before))
        TestLog.note("A11Y-FILTR", afterFilter.joined(separator: " | "))
        XCTAssertEqual(afterFilter.count, 1, "jedno ogłoszenie wyniku po zmianie filtra: \(afterFilter)")
        await model.setFilter(.subtitles, enabled: original.n)
        let restored = try await backend.settings().tvAccessibilityFilters
        XCTAssertEqual(AccessibilityFeature.all.map(restored.isEnabled), AccessibilityFeature.all.map(original.isEnabled), "filtry przywrócone")
        XCTAssertEqual(announcer.texts.filter { $0.hasPrefix("Analiza udogodnień zakończona") }.count, analysesBefore, "zmiana filtra bez nowej analizy")
    }

    @MainActor
    func test41_searchWithoutServerUsesDownloadedData() async throws {
        let backend = TestBackend.shared
        var problems: [String] = []
        let viewed = try await Live.scheduleAndDetails(
            kind: .radio, preferred: ["Polskie Radio Jedynka", "Jedynka", "Trójka", "RMF FM"],
            backend: backend, problems: &problems
        )
        guard let item = viewed else {
            throw XCTSkip("Brak obejrzanej ramówki do wyszukania: \(problems.joined(separator: " | "))")
        }
        let word = String(item.title.split(separator: " ").max { $0.count < $1.count } ?? Substring(item.title))
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: backend, announcer: announcer)
        let model = SearchModel(context: context)
        await model.loadSettings()
        let kinds = ContentKind.all.filter { model.isKindEnabled($0) }
        TestLog.note("SZUKAJ-TYPY", kinds.map(\.rawValue).joined(separator: ", "))

        model.query = word
        await TestLog.timed("szukaj_bez_serwera_s") { await model.search() }
        TestLog.note("SZUKAJ", "„\(word)”: \(model.statusRow.text) | \(model.statusRow.accessibilityLabel) | \(announcer.texts)")
        if let error = model.state.error {
            XCTFail("wyszukiwanie: \(error.code) \(error.message)")
            return
        }
        guard model.showsResults else {
            // Filtry typów mogą wyłączać radio — wtedy brak wyników jest poprawny.
            XCTAssertTrue(model.statusRow.text.hasPrefix("Brak wyników (w pobranych danych)."), model.statusRow.text)
            throw XCTSkip("Brak wyników „\(word)” przy typach \(kinds.map(\.rawValue)).")
        }
        let results = try XCTUnwrap(model.results)
        XCTAssertEqual(results.mode, .local, "serwer autora zablokowany — wyniki z lokalnego indeksu")
        XCTAssertNotNil(results.warning, "ostrzeżenie o braku połączenia z serwerem wyszukiwania")
        XCTAssertTrue(model.statusRow.accessibilityLabel.contains(" w pobranych danych."), model.statusRow.accessibilityLabel)
        XCTAssertFalse(model.statusRow.accessibilityLabel.contains("•"), "bez symbolu czytanego na głos")
        XCTAssertFalse(model.showsMoreButton, "bez sieci nie ma następnej strony")
        XCTAssertEqual(announcer.texts.last, model.statusRow.accessibilityLabel)

        // Stacja → dzień → wyniki → szczegóły (bez serwera: skrót albo dane lokalne).
        let source = try XCTUnwrap(results.sources.first)
        let day = try XCTUnwrap(model.dayRows(for: source).first?.day)
        let list = try XCTUnwrap(model.makeProgramList(source: source, day: day))
        await list.load()
        XCTAssertNil(list.state.error, list.state.error?.message ?? "-")
        let row = try XCTUnwrap(list.rows.first, "wyniki w stacji i dniu")
        XCTAssertNotNil(row.kindText, "typ w wierszu wyniku")
        XCTAssertTrue(row.accessibilityLabel.contains(row.kindText ?? "-"), row.accessibilityLabel)
        let details = list.makeDetails(for: row)
        await TestLog.timed("szukaj_szczegoly_bez_serwera_s") { await details.load() }
        XCTAssertNil(details.state.error, details.state.error?.message ?? "-")
        XCTAssertFalse(details.text.isEmpty)
        TestLog.note("SZUKAJ-SZCZEGOLY", "\(row.accessibilityLabel): \(details.text.prefix(200))")

        // Fraza, której nie ma w pobranych danych: stan „brak wyników” mówi, dlaczego lokalnie.
        model.query = "zzqx brak takiego programu"
        await model.search()
        let nothing = try XCTUnwrap(model.state.emptyMessage, "pusty wynik")
        XCTAssertTrue(nothing.hasPrefix("Brak wyników (w pobranych danych)."), nothing)
        XCTAssertGreaterThan(nothing.count, "Brak wyników (w pobranych danych).".count, "z powodem: \(nothing)")
        XCTAssertFalse(model.showsResults)
    }

    /// Czeka (oddając wątek główny), aż warunek będzie spełniony, najwyżej `seconds`.
    @MainActor
    private func waitUntil(seconds: Double, _ condition: @MainActor () -> Bool) async -> Bool {
        let deadline = TestLog.now() + seconds
        while TestLog.now() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return condition()
    }
}
