import Foundation
import Testing

@testable import ProgramistaKit

/// Katalog repozytorium: …/ios/ProgramistaKit/Tests/ProgramistaKitTests/<plik> → pięć poziomów wyżej.
private let repositoryRoot: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()

private func repositoryText(_ relativePath: String) throws -> String {
    let data = try Data(contentsOf: repositoryRoot.appendingPathComponent(relativePath))
    return String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
}

/// Krok 10: menu Dane, formularz zgłoszenia, ekran „O programie”, licencje, polityka
/// prywatności — teksty i logika bez interfejsu (skróty klawiatury usunięte w kroku 19).
@MainActor
@Suite("Interfejs: menu Dane i Pomoc")
struct DataHelpInterfaceTests {
    // MARK: - Aktualizuj dostawców

    @Test func updateScreenShowsWhatChanged() async {
        let env = TestEnvironment()
        let model = MaintenanceModel(context: env.context)
        #expect(model.updateRows.isEmpty)
        await model.updateProviders()
        #expect(model.updateRows.map(\.accessibilityLabel) == [
            "Telewizja: wersja 0.1.46",
            "Radio: wersja 0.1.46",
            "Programy archiwalne: wersja 0.1.46",
            "Programy TV z udogodnieniami: wersja 0.1.46",
        ])
        #expect(model.loadErrorRows.isEmpty)
        #expect(model.lastUpdate?.changed == true)
        #expect(model.updateError == nil)
        #expect(model.providerRows.count == 4)
    }

    @Test func updateErrorIsKeptForScreenAndClearedOnNextUpdate() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.updateProviders, .fixture("error--network.json"))
        let model = MaintenanceModel(context: env.context)
        await model.updateProviders()
        #expect(model.updateError?.code == .network)
        #expect(model.lastUpdate == nil)
        #expect(model.providersMessage?.hasPrefix("Błąd aktualizacji dostawców: ") == true)
        #expect(env.texts.count == 1)
        await env.mock.enqueue(.updateProviders, .fixture("update_providers--current.json"))
        await model.updateProviders()
        #expect(model.updateError == nil)
        #expect(model.providersMessage == "Dostawcy są aktualni.")
        #expect(model.updateRows.isEmpty)
        #expect(env.texts.last == "Dostawcy są aktualni.")
    }

    @Test func manualCommandDuringStartupCheckAnnouncesItsResult() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.updateProviders, .fixture("update_providers--current.json"))
        let model = MaintenanceModel(context: env.context)
        let gate = await env.mock.holdNext(.updateProviders)
        let automatic = Task { await model.updateProviders(automatic: true) }
        await gate.waitForArrival()
        #expect(model.providersMessage == "Sprawdzanie aktualizacji dostawców…")
        // „Aktualizuj dostawców” w czasie sprawdzania przy starcie: bez drugiej
        // aktualizacji, ale z ogłoszonym wynikiem (sprawdzenie samo by milczało).
        await model.updateProviders()
        await gate.open()
        await automatic.value
        #expect(await env.mock.callCount(of: .updateProviders) == 1)
        #expect(env.texts == ["Dostawcy są aktualni."])

        // Następne sprawdzenie przy starcie znów jest ciche.
        await env.mock.enqueue(.updateProviders, .fixture("update_providers--current.json"))
        await model.updateProviders(automatic: true)
        #expect(env.texts == ["Dostawcy są aktualni."])
    }

    @Test func loadErrorRowsInPackOrder() {
        let rows = ProviderLoadErrorRow.makeRows([
            "radio": "Brak modułu.",
            "nowy": "Inny błąd.",
            "tv": "  ",
        ])
        #expect(rows.map(\.accessibilityLabel) == [
            "Telewizja: Nieznany błąd.",
            "Radio: Brak modułu.",
            "nowy: Inny błąd.",
        ])
        #expect(DataMenuText.updatedRow(ProviderUpdate(kind: .radio, version: "0.1.47")) == "Radio: wersja 0.1.47")
    }

    @Test func providersStatusLoadsOnceForScreens() async {
        let env = TestEnvironment()
        let model = MaintenanceModel(context: env.context)
        await model.loadProvidersStatusIfNeeded()
        await model.loadProvidersStatusIfNeeded()
        #expect(await env.mock.callCount(of: .providersStatus) == 1)
        #expect(model.providerRows.first?.accessibilityLabel == "Telewizja: paczka 0.1.46, 1 dostawca")
    }

    @Test func clearCacheTexts() {
        #expect(DataMenuText.clearCacheDescription
            == "Usuwa pobrane ramówki i lokalny indeks wyszukiwania. Ulubione, ustawienia i paczki dostawców zostają.")
        #expect(DataMenuText.packsHeader == "Paczki dostawców")
    }

    // MARK: - Zgłoś błąd lub sugestię

    @Test func logFileLabels() {
        #expect(FeedbackText.logFileLabel(name: "programista-20261208-120000.log", today: fixtureToday)
            == "Dziś, wtorek, 8 grudnia, 12:00")
        #expect(FeedbackText.logFileLabel(name: "programista-20261207-093015-2.log", today: fixtureToday)
            == "Wczoraj, poniedziałek, 7 grudnia, 09:30")
        #expect(FeedbackText.logFileLabel(name: "programista-20251231-235959.log", today: fixtureToday)
            == "środa, 31 grudnia 2025, 23:59")
        #expect(FeedbackText.logFileLabel(name: "inny.log", today: fixtureToday) == "inny.log")
        #expect(FeedbackText.logFileLabel(name: "programista-2026120x-120000.log", today: fixtureToday)
            == "programista-2026120x-120000.log")
        #expect(FeedbackText.logFileLabel(name: "programista-20261340-120000.log", today: fixtureToday)
            == "programista-20261340-120000.log")
    }

    @Test func feedbackLogFileChoice() async throws {
        let env = TestEnvironment()
        let model = FeedbackFormModel(context: env.context)
        #expect(model.selectedLogPath == nil)
        await model.loadLogFilesIfNeeded()
        await model.loadLogFilesIfNeeded()
        #expect(await env.mock.callCount(of: .logPath) == 1)
        #expect(model.logFileRows.map(\.label) == ["Dziś, wtorek, 8 grudnia, 12:00"])
        let path = try #require(model.logFileRows.first?.id)
        #expect(path.hasSuffix("/logs/programista-20261208-120000.log"))
        #expect(model.selectedLogPath == path)
        model.logFile = "/nieznany/plik.log"
        #expect(model.selectedLogPath == path)
        model.logFile = path
        model.title = "Tytuł"
        model.descriptionText = "Opis"
        #expect(model.request.logFile == path)
        #expect(env.texts.isEmpty)
    }

    @Test func shareSheetResultIsAnnounced() {
        let env = TestEnvironment()
        let model = FeedbackFormModel(context: env.context)
        model.shareFinished(completed: false)
        #expect(env.texts.isEmpty)
        model.shareFinished(completed: true)
        #expect(env.texts == ["Zgłoszenie przekazano do wybranej aplikacji."])
        model.shareUnavailable()
        #expect(env.announcer.announcements.last == Announcement.failed("Nie udało się otworzyć arkusza udostępniania. Spróbuj ponownie."))
    }

    @Test func feedbackTexts() {
        #expect(UIText.feedbackTitle == "Zgłoś błąd lub sugestię")
        #expect(UIText.feedbackKindLabel == "Kategoria")
        #expect(FeedbackFormModel.kinds.map(UIText.feedbackKindName) == ["Błąd", "Sugestia"])
        #expect(FeedbackText.emailNote == "Uwaga: e-mail trafi do treści zgłoszenia, więc zobaczy go każdy, komu je wyślesz.")
        #expect(FeedbackText.logFilePicker == "Plik logu")
    }

    // MARK: - O programie

    @Test func aboutVersionsAndLog() async {
        let env = TestEnvironment()
        let model = AboutModel(context: env.context, appVersion: "0.0.4", appBuild: "7")
        #expect(model.versionRows.map(\.text) == ["Aplikacja: wersja 0.0.4, kompilacja 7"])
        #expect(model.currentLogLabel == nil)
        await model.loadIfNeeded()
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .diagnostics) == 1)
        #expect(model.versionRows.map(\.text) == [
            "Aplikacja: wersja 0.0.4, kompilacja 7",
            "Rdzeń z wersji na komputery: 0.2.0",
            "Python 3.13.18",
        ])
        #expect(model.currentLog?.name == "programista-20261208-120000.log")
        #expect(model.currentLogLabel == "Bieżący log: Dziś, wtorek, 8 grudnia, 12:00")
        #expect(env.texts.isEmpty)
    }

    @Test func aboutDiagnosticsError() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.diagnostics, .fixture("error--internal.json"))
        let model = AboutModel(context: env.context, appVersion: "0.0.4")
        await model.loadIfNeeded()
        #expect(model.diagnostics.phase == .failed)
        #expect(model.versionRows.map(\.text) == ["Aplikacja: wersja 0.0.4"])
        #expect(env.texts.count == 1)
        #expect(env.texts.first?.hasPrefix("Błąd: ") == true)
    }

    @Test func appVersionRowWithoutRepeatedBuild() {
        #expect(AboutText.appVersionRow(version: "0.0.4", build: nil) == "Aplikacja: wersja 0.0.4")
        #expect(AboutText.appVersionRow(version: "0.0.4", build: "0.0.4") == "Aplikacja: wersja 0.0.4")
        #expect(AboutText.appVersionRow(version: "0.0.4", build: " ") == "Aplikacja: wersja 0.0.4")
    }

    @Test func logPreviewShowsEndOfFile() {
        let text = "a\r\n\r\nb\nc  \n\n d\ne\n\n"
        let preview = LogPreview.make(text: text, maxLines: 3)
        #expect(preview.totalLines == 5)
        #expect(preview.lines.map(\.text) == ["c", "d", "e"])
        #expect(preview.lines.map(\.id) == [3, 4, 5])
        #expect(preview.isTruncated)
        #expect(preview.summary == "Końcówka pliku: 3 z 5 wierszy.")
        let whole = LogPreview.make(text: "jeden\ndwa\n")
        #expect(!whole.isTruncated)
        #expect(whole.summary == "Liczba wierszy: 2.")
        #expect(LogPreview.make(text: " \n\n").lines.isEmpty)
    }

    @Test func logViewerStates() async {
        let env = TestEnvironment()
        let viewer = LogViewerModel(path: "/log", context: env.context, read: { _ in "pierwszy\ndrugi\n" })
        await viewer.loadIfNeeded()
        #expect(viewer.state.value?.lines.map(\.text) == ["pierwszy", "drugi"])
        #expect(env.texts == ["Wczytano 2 wiersze."])

        let empty = LogViewerModel(path: "/log", context: env.context, read: { _ in "\n" })
        await empty.load()
        #expect(empty.state == .empty(message: "Plik logu jest pusty."))

        struct ReadFailure: Error {}
        let failing = LogViewerModel(path: "/brak", context: env.context, read: { _ in throw ReadFailure() })
        await failing.load()
        #expect(failing.state.error?.message == "Nie udało się odczytać pliku logu.")
        #expect(failing.state.error?.code == .io)
        #expect(env.texts.last == "Błąd: Nie udało się odczytać pliku logu.")
    }

    @Test func logViewerReadsRealFile() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("programista-log-\(UUID().uuidString).log")
        try "2026-12-08 12:00:00 INFO start\n2026-12-08 12:00:01 INFO init\n".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let env = TestEnvironment()
        let viewer = LogViewerModel(path: url.path, context: env.context)
        await viewer.load()
        #expect(viewer.state.value?.totalLines == 2)
    }

    // MARK: - Licencje i polityka prywatności

    @Test func programistaLicenseIsVerbatimCopyOfLicenseFile() throws {
        // Krok 23: plik LICENSE ma pod linią autora linię praw autorskich portu na iOS
        // (strażnik plików autora pozwala w nim tylko dopisywać linie). Od wersji 0.1.1
        // aplikacja pokazuje cały plik, z obiema liniami (krok 27).
        let portLine = "Copyright (c) 2026 Adrian Potrzebowski (iOS port)"
        let file = try repositoryText("LICENSE").trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = file.components(separatedBy: "\n")
        #expect(lines.count > 3 && lines[2] == "Copyright (c) 2026 Michał Dziwisz" && lines[3] == portLine)
        #expect(LicenseCatalog.programistaMIT == file)
        // Każda linia praw autorskich osobnym akapitem (osobny element VoiceOver).
        let paragraphs = LicenseCatalog.programistaParagraphs
        #expect(paragraphs.count == 6)
        #expect(paragraphs.first == "MIT License")
        #expect(paragraphs.count > 3 && paragraphs[1] == "Copyright (c) 2026 Michał Dziwisz" && paragraphs[2] == portLine)
        #expect(paragraphs.count > 3 && paragraphs[3].hasPrefix("Permission is hereby granted"))
    }

    @Test func componentVersionsMatchBundledPython() throws {
        let lock = try repositoryText("ios/python/requirements-runtime.lock.txt")
        var locked: [String: String] = [:]
        for line in lock.split(separator: "\n") {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard !text.hasPrefix("#"), !text.hasPrefix("--"), let range = text.range(of: "==") else { continue }
            let name = String(text[..<range.lowerBound]).lowercased().replacingOccurrences(of: "_", with: "-")
            let version = text[range.upperBound...].split(separator: " ").first.map(String.init) ?? ""
            locked[name] = version
        }
        let libraries = LicenseCatalog.components.dropFirst(2)
        #expect(Set(libraries.map(\.name)) == Set(locked.keys))
        for component in libraries {
            #expect(locked[component.name] == component.version, "wersja \(component.name)")
        }
        let bundle = try repositoryText("ios/python/build_python_bundle.py")
        #expect(bundle.contains("SUPPORT_RELEASE = \"\(LicenseCatalog.components[1].version)\""))
        #expect(LicenseCatalog.components[0].accessibilityLabel == "Python 3.13, licencja PSF, Python Software Foundation")
        #expect(LicenseCatalog.components[2].accessibilityLabel == "beautifulsoup4 4.15.0, licencja MIT, Leonard Richardson")
    }

    @Test func privacyPolicyIsInDocumentAndReadable() throws {
        let document = try repositoryText("docs/ios/polityka-prywatnosci.md")
        let normalizedDocument = document.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        // Data w aplikacji to data z początku dokumentu (krok 27: tekst aplikacji = dokument).
        let documentDate = document.split(separator: "\n").first { $0.hasPrefix("Ostatnia aktualizacja:") }
        #expect(documentDate.map(String.init) == PrivacyPolicy.updated)
        #expect(Set(PrivacyPolicy.sections.map(\.id)).count == PrivacyPolicy.sections.count)
        for section in PrivacyPolicy.sections {
            #expect(document.contains("## \(section.title)"), "nagłówek \(section.title)")
            #expect(!section.sentences.isEmpty)
            for sentence in section.sentences {
                let normalized = sentence.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                #expect(normalizedDocument.contains(normalized), "zdanie w dokumencie: \(sentence)")
                #expect(sentence.count <= TranscriptText.longLabelThreshold, "długość: \(sentence)")
                #expect(!TranscriptText.containsEmoji(sentence))
            }
        }
        // Dane kontaktowe tylko w jednym miejscu: adres administratora w części „Kontakt”
        // (decyzje właściciela z 2026-12-11, kroki 23 i 27) — w dokumencie i, od wersji 0.1.1,
        // w aplikacji to samo zdanie.
        #expect(document.components(separatedBy: "@").count == 2)
        let contactLines = document.split(separator: "\n").filter { $0.contains("@") }
        #expect(contactLines.count == 1)
        #expect(contactLines.first?.hasPrefix("Pytania o prywatność kieruj do autora aplikacji na iOS") == true)
        let appContact = PrivacyPolicy.sections.flatMap { section in
            section.sentences.filter { $0.contains("@") }.map { (section.id, $0) }
        }
        #expect(appContact.count == 1)
        #expect(appContact.first?.0 == "kontakt")
        #expect(appContact.first.map { contactLines.first == Substring($0.1) } == true)
        // Część „Tekst w aplikacji w wersji 0.1.0” usunięta w kroku 27 — aplikacja pokazuje dokument.
        #expect(!document.contains("## Tekst w aplikacji"))
        // Liczba zdań: każda linia treści części dokumentu (poza ostatnią częścią o różnicach
        // wobec PRIVACY.md) jest w aplikacji; nic nie zostało tylko w dokumencie.
        let appSentences = PrivacyPolicy.sections.flatMap(\.sentences).joined(separator: " ")
        for section in PrivacyPolicy.sections {
            guard let start = document.range(of: "## \(section.title)\n") else { continue }
            let rest = document[start.upperBound...]
            let body = rest.range(of: "\n## ").map { rest[..<$0.lowerBound] } ?? rest
            for line in body.split(separator: "\n") where !line.trimmingCharacters(in: .whitespaces).isEmpty {
                #expect(appSentences.contains(line.trimmingCharacters(in: .whitespaces)), "linia dokumentu w aplikacji: \(line)")
            }
        }
    }

    @Test func newTextsAreShortAndWithoutEmoji() {
        let texts = [
            FeedbackText.intro, FeedbackText.emailNote, FeedbackText.shared, FeedbackText.shareUnavailable,
            FeedbackText.titleField, FeedbackText.descriptionField,
            AboutText.portNote, AboutText.updatesNote, AboutText.packsNote, AboutText.author, AboutText.iosAuthor,
            AboutText.thanksAuthor, AboutText.thanksBeeWare, AboutText.licensesNote, AboutText.providersLicenseNote,
            AboutText.programistaLicenseRow, DataMenuText.clearCacheDescription,
        ] + LicenseCatalog.components.map(\.accessibilityLabel)
        for text in texts {
            #expect(text.count <= TranscriptText.longLabelThreshold, "długość: \(text)")
            #expect(!TranscriptText.containsEmoji(text), "emoji: \(text)")
            // Bez danych kontaktowych poza polityką prywatności (CLAUDE.md).
            #expect(!text.contains("@"), "adres: \(text)")
        }
    }
}
