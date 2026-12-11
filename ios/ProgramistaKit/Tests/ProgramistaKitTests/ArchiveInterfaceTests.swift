import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 10: dodatki pakietu dla ekranów Programów archiwalnych (nawigacja w głąb
/// rok → miesiąc → dzień → stacja → programy → szczegóły).
@MainActor
@Suite("Interfejs: Programy archiwalne")
struct ArchiveInterfaceTests {
    @Test func textsOfArchiveScreens() {
        #expect(ArchiveText.hint == "Wybierz rok, potem miesiąc, dzień i stację.")
        #expect(ArchiveText.yearTitle(1995) == "Rok 1995")
        #expect(ArchiveText.yearsHeader == "Lata")
        #expect(ArchiveText.monthsHeader == "Miesiące")
        #expect(ArchiveText.daysHeader == "Dni")
        #expect(ArchiveText.stationsHeader == "Stacje")
        #expect(ArchiveText.programsHeader == "Programy")
        #expect(ArchiveText.loadingYears == "Ładowanie…")
        for text in [ArchiveText.hint, ArchiveText.yearsHeader, ArchiveText.monthsHeader] {
            #expect(text.count <= TranscriptText.longLabelThreshold)
            #expect(!TranscriptText.containsEmoji(text))
            #expect(!text.contains("→"))
        }
    }

    @Test func rowIdentifiers() {
        let march = ArchiveModel.MonthKey(year: 1995, month: 3)
        #expect(ArchiveModel.focusID(year: 1996) == "rok:1996")
        #expect(ArchiveModel.focusID(month: march) == "miesiac:1995-03")
        #expect(ArchiveModel.focusID(month: ArchiveModel.MonthKey(year: 1995, month: 12)) == "miesiac:1995-12")
        #expect(ArchiveModel.focusID(day: day("1995-03-01")) == "dzien:1995-03-01")
        #expect(ArchiveModel.focusID(station: Stations.archiveTvp1.id) == "stacja:fandom-archive/TVP 1")
    }

    @Test func yearsLoadOnceAndRowsHaveIdentifiers() async {
        let env = TestEnvironment()
        let model = ArchiveModel(context: env.context)
        await model.loadYearsIfNeeded()
        await model.loadYearsIfNeeded()
        #expect(await env.mock.callCount(of: .archiveYears) == 1)
        #expect(env.texts == ["Wczytano 2 lata."])
        #expect(model.yearFocusIDs == ["rok:1996", "rok:1995"])
        #expect(model.monthFocusIDs(in: 1995).first == "miesiac:1995-01")
        #expect(model.monthFocusIDs(in: 1995).count == 12)
        #expect(ArchiveText.yearTitle(1995) == "Rok 1995")
        #expect(model.monthRows(in: 1995)[2].title == "Marzec 1995")
    }

    @Test func yearsFailureIsRetriedOnlyByButton() async {
        let env = TestEnvironment()
        await env.mock.enqueue(.archiveYears, .error(BridgeError(code: .network, message: "Brak połączenia.")))
        let model = ArchiveModel(context: env.context)
        await model.loadYearsIfNeeded()
        #expect(model.years.phase == .failed)
        #expect(env.texts == ["Błąd: Brak połączenia."])
        // Powrót na ekran nie ponawia; „Spróbuj ponownie” woła loadYears().
        await model.loadYearsIfNeeded()
        #expect(await env.mock.callCount(of: .archiveYears) == 1)
        await model.loadYears()
        #expect(model.years.phase == .loaded)
    }

    @Test func daysAndStationsLoadWhenScreenAppears() async {
        let env = TestEnvironment()
        let model = ArchiveModel(context: env.context)
        let march = ArchiveModel.MonthKey(year: 1995, month: 3)
        await model.loadDaysIfNeeded(in: march)
        await model.loadDaysIfNeeded(in: march)
        #expect(await env.mock.callCount(of: .archiveDaysInMonth) == 1)
        #expect(model.dayFocusIDs(in: march) == ["dzien:1995-03-01", "dzien:1995-03-02"])
        #expect(model.dayRows(in: march).map(\.accessibilityLabel) == ["środa, 1 marca 1995", "czwartek, 2 marca 1995"])

        let first = day("1995-03-01")
        await env.mock.enqueue(.archiveSourcesForDay, .error(BridgeError(code: .network, message: "Brak połączenia.")))
        await model.loadStationsIfNeeded(on: first)
        #expect(model.stations(on: first).phase == .failed)
        // Po błędzie ekran dnia przy ponownym pojawieniu się próbuje jeszcze raz
        // (jak ponowne rozwinięcie dnia na desktopie).
        await model.loadStationsIfNeeded(on: first)
        #expect(model.stations(on: first).phase == .loaded)
        await model.loadStationsIfNeeded(on: first)
        #expect(await env.mock.callCount(of: .archiveSourcesForDay) == 2)
        #expect(model.stationFocusIDs(on: first) == ["stacja:fandom-archive/TVP 1", "stacja:fandom-archive/TVP 2"])
        #expect(model.stationRows(on: first).allSatisfy { $0.favoriteActionName == nil })
    }

    @Test func programListOfArchiveDay() async {
        let env = TestEnvironment()
        let model = ArchiveModel(context: env.context)
        let list = model.makeProgramList(station: Stations.archiveTvp1, day: day("1995-03-01"))
        #expect(list.title == "TVP 1, środa, 1 marca 1995")
        await list.loadIfNeeded()
        #expect(list.rows.map(\.accessibilityLabel) == [
            "16:00, Teleranek — program dla dzieci",
            "19:30, Dziennik Telewizyjny",
            "20:00, Teatr Telewizji — spektakl",
            "Zakończenie programu",
            "bez tytułu",
        ])
        #expect(list.rows.first?.id == "16:00|Teleranek|0")
        let details = list.makeDetails(for: list.rows[0])
        #expect(details.headerAccessibilityLabel == "Teleranek — program dla dzieci, TVP 1, środa, 1 marca 1995, od 16:00")
        #expect(details.text == "16:00\nTeleranek — program dla dzieci")
        #expect(!details.needsLoading)
    }

    @Test func focusChoiceAfterReturn() {
        #expect(ListFocusChoice.preferred(selected: nil, rows: ["rok:1996", "rok:1995"]) == "rok:1996")
        #expect(ListFocusChoice.preferred(selected: "rok:1995", rows: ["rok:1996", "rok:1995"]) == "rok:1995")
        #expect(ListFocusChoice.preferred(selected: "rok:1990", rows: ["rok:1996"]) == "rok:1996")
        #expect(ListFocusChoice.preferred(selected: "rok:1995", rows: []) == nil)
    }
}
