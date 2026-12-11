import Foundation
import ProgramistaKit
import XCTest
@testable import Programista

/// Krok 10: ekrany Programów archiwalnych, menu Dane i Pomoc na prawdziwym moście —
/// te same modele, które rysuje interfejs (`ArchiveModel` → `ProgramListModel` →
/// `ProgramDetailsModel`, `MaintenanceModel`, `AboutModel`, `LogViewerModel`,
/// `FeedbackFormModel`). Błędy serwisów nie wywracają testu (`Live`), błędy aplikacji — tak.
///
/// Kolejność klas: według nazw, więc ta klasa może biec przed
/// `PythonBackendIntegrationTests`. Nie zakłada więc pobranych paczek (archiwum ma
/// dostawcę wbudowanego w rdzeń) i nie czyści cache: `clear_cache` na prawdziwym moście
/// zmusiłby kolejne klasy do ponownego pobierania z sieci. Czyszczenie sprawdzają testy
/// mostu w Pythonie (krok 3) i testy modelu w pakiecie. Aktualizacja dostawców tutaj nie
/// psuje kolejnych klas (`test06` kroku 6 nie zakłada pierwszego pobrania).
final class ArchiveMaintenanceIntegrationTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test40_archiveYearsMonthDaysStationsProgramsDetails() async throws {
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: TestBackend.shared, announcer: announcer)
        let archive = ArchiveModel(context: context)
        await archive.loadYearsIfNeeded()
        if let error = archive.years.error {
            XCTFail("lata archiwum (bez sieci): \(error.code): \(error.message)")
            return
        }
        XCTAssertFalse(archive.yearRows.isEmpty, "lata archiwum")
        let years = archive.yearRows.map(\.year)
        XCTAssertEqual(years, years.sorted(by: >), "lata od najnowszego, jak na desktopie")
        XCTAssertEqual(archive.monthRows(in: 1995).count, 12)

        // Ten sam dzień co w pomiarach kroku 4.
        let march = ArchiveModel.MonthKey(year: 1995, month: 3)
        let started = TestLog.now()
        await archive.loadDaysIfNeeded(in: march)
        TestLog.metric("archiwum_dni_s", TestLog.now() - started)
        if let error = archive.days(in: march).error {
            if Live.isServiceSide(error) {
                throw XCTSkip("archiwum: serwis niedostępny: \(error.message)")
            }
            XCTFail("dni archiwum: błąd aplikacji \(error.code): \(error.message)")
            return
        }
        let days = archive.dayRows(in: march)
        guard let day = days.first(where: { $0.day.iso == "1995-03-01" })?.day ?? days.first?.day else {
            throw XCTSkip("archiwum: brak dni w marcu 1995 (zmiana serwisu)")
        }
        TestLog.note("ARCHIWUM", "marzec 1995: \(days.count) dni; ogłoszenia: \(announcer.texts)")

        await archive.loadStationsIfNeeded(on: day)
        if let error = archive.stations(on: day).error {
            if Live.isServiceSide(error) {
                throw XCTSkip("archiwum \(day): serwis niedostępny: \(error.message)")
            }
            XCTFail("stacje archiwum: błąd aplikacji \(error.code): \(error.message)")
            return
        }
        let stations = archive.stationRows(on: day)
        guard let station = stations.first(where: { $0.station.name == "TVP 1" })?.station ?? stations.first?.station else {
            throw XCTSkip("archiwum \(day): brak stacji")
        }
        XCTAssertTrue(stations.allSatisfy { $0.favoriteActionName == nil }, "archiwum bez ulubionych")

        let list = archive.makeProgramList(station: station, day: day)
        XCTAssertEqual(list.title, "\(station.name), \(archive.dayTitle(day))")
        await list.loadIfNeeded()
        if let error = list.state.error {
            if Live.isServiceSide(error) {
                throw XCTSkip("archiwum \(station.name) \(day): serwis niedostępny: \(error.message)")
            }
            XCTFail("programy archiwalne: błąd aplikacji \(error.code): \(error.message)")
            return
        }
        XCTAssertFalse(list.rows.isEmpty, "programy \(station.name) \(day)")
        for row in list.rows {
            XCTAssertFalse(row.accessibilityLabel.isEmpty)
            XCTAssertFalse(TranscriptText.containsEmoji(row.accessibilityLabel), row.accessibilityLabel)
        }
        let first = try XCTUnwrap(list.rows.first)
        let details = list.makeDetails(for: first)
        XCTAssertFalse(details.needsLoading, "archiwum ma opis w pozycji")
        XCTAssertFalse(details.text.isEmpty)
        TestLog.note("ARCHIWUM", "\(list.title): \(list.rows.count) programów, pierwszy „\(first.accessibilityLabel)”")
    }

    @MainActor
    func test41_updateProvidersShowsVersionsAndChanges() async throws {
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: TestBackend.shared, announcer: announcer)
        let maintenance = MaintenanceModel(context: context)
        await maintenance.loadProvidersStatusIfNeeded()
        XCTAssertEqual(maintenance.providerRows.count, 4, "cztery rodzaje paczek")
        let started = TestLog.now()
        await maintenance.updateProviders()
        TestLog.metric("aktualizuj_dostawcow_s", TestLog.now() - started)
        if let error = maintenance.updateError {
            if Live.isServiceSide(error) {
                throw XCTSkip("update_providers: serwis niedostępny: \(error.message)")
            }
            XCTFail("update_providers: błąd aplikacji \(error.code): \(error.message)")
            return
        }
        let update = try XCTUnwrap(maintenance.lastUpdate)
        XCTAssertEqual(maintenance.providersMessage, update.message)
        XCTAssertEqual(announcer.texts.last, update.message, "wynik ręcznej aktualizacji ogłoszony")
        XCTAssertEqual(maintenance.updateRows.count, update.updated.count)
        XCTAssertTrue(maintenance.loadErrorRows.isEmpty, "błędy ładowania: \(maintenance.loadErrorRows.map(\.accessibilityLabel))")
        // Krok 11 (kontrakt 4): listy wczytują się ponownie tylko po nowych paczkach; przy
        // „Dostawcy są aktualni.” most niczego nie unieważnia, a aplikacja niczego nie przeładowuje
        // (pełny przebieg 12 na Codemagic: paczki były już aktualne, `changed: false`).
        XCTAssertEqual(context.dataRevision, update.changed ? 1 : 0, "listy zakładek wczytają się ponownie tylko po zmianie paczek")
        for row in maintenance.providerRows {
            XCTAssertFalse(row.accessibilityLabel.isEmpty)
        }
        TestLog.note("DOSTAWCY", "\(update.message) | \(maintenance.providerRows.map(\.accessibilityLabel))")
    }

    @MainActor
    func test42_aboutVersionsAndLogPreview() async throws {
        let context = ModelContext(backend: TestBackend.shared, announcer: RecordingAnnouncer())
        let environment = TestBackend.shared.environment
        let about = AboutModel(context: context, appVersion: environment.appVersion)
        await about.loadIfNeeded()
        XCTAssertNil(about.diagnostics.error?.message)
        let versions = about.versionRows.map(\.text)
        XCTAssertEqual(versions.count, 3, "\(versions)")
        XCTAssertEqual(versions.first, "Aplikacja: wersja \(environment.appVersion)")
        XCTAssertTrue(versions.contains("Rdzeń z wersji na komputery: 0.2.0"), "\(versions)")
        XCTAssertTrue(versions.last?.hasPrefix("Python 3.13.") == true, "\(versions)")

        let log = try XCTUnwrap(about.currentLog, "plik logu bieżącego uruchomienia")
        XCTAssertTrue(log.path.contains("/Library/Caches/Programista/logs/"), log.path)
        XCTAssertTrue(about.currentLogLabel?.hasPrefix("Bieżący log: Dziś, ") == true, about.currentLogLabel ?? "-")

        let viewer = LogViewerModel(path: log.path, context: context)
        await viewer.load()
        let preview = try XCTUnwrap(viewer.state.value, "podgląd logu: \(viewer.state.error?.message ?? "-")")
        XCTAssertGreaterThan(preview.totalLines, 0)
        XCTAssertLessThanOrEqual(preview.lines.count, LogPreview.defaultMaxLines)
        TestLog.note("LOG", "\(preview.summary) ostatni wiersz: \(preview.lines.last?.text ?? "-")")
    }

    @MainActor
    func test43_feedbackPreparesFilesForShareSheet() async throws {
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: TestBackend.shared, announcer: announcer)
        let form = FeedbackFormModel(context: context)
        await form.loadLogFilesIfNeeded()
        XCTAssertFalse(form.logFileRows.isEmpty, "pliki logów do wyboru")
        form.title = "Test integracyjny kroku 10"
        form.descriptionText = "Zgłoszenie przygotowane w teście; nie jest nigdzie wysyłane."
        let result = await form.prepare()
        let problem = form.state.error?.message ?? form.validationMessage ?? "-"
        let prepared = try XCTUnwrap(result, problem)
        XCTAssertTrue(prepared.subject.hasPrefix("Programista iOS: "), prepared.subject)
        XCTAssertTrue(prepared.text.contains("Test integracyjny kroku 10"))
        XCTAssertNotNil(prepared.log, "dołączony log")
        for path in prepared.attachments {
            XCTAssertTrue(FileManager.default.fileExists(atPath: path), "plik do arkusza udostępniania: \(path)")
        }
        XCTAssertEqual(prepared.shareItems.count, 1 + prepared.attachments.count)
        XCTAssertEqual(announcer.texts.last, "Zgłoszenie gotowe do wysłania.")
    }
}
