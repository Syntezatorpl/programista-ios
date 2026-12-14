import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 7: logika szkieletu interfejsu bez SwiftUI — zakładki, tryby widoku, wczytywanie
/// przy pojawieniu się ekranu, ogłoszenia przy odświeżeniu po sprawdzeniu dostawców,
/// fokus VoiceOver, transkrypty dostępności i atrapa testów interfejsu.
@MainActor
@Suite("Szkielet interfejsu")
struct InterfaceSupportTests {
    // MARK: zakładki i teksty

    @Test func tabsMatchPlanSectionFive() {
        #expect(AppTab.allCases.map(\.title) == ["Telewizja", "Udogodnienia", "Radio", "Ulubione", "Szukaj"])
        #expect(AppTab.accessibility.accessibilityLabel == "Programy TV z udogodnieniami")
        #expect(AppTab.accessibility.userInputLabels == ["Udogodnienia", "Programy TV z udogodnieniami"])
        #expect(AppTab.radio.userInputLabels == ["Radio"])
        #expect(AppTab.allCases.map(\.screenTitle) == [
            "Telewizja", "Programy TV z udogodnieniami", "Radio", "Ulubione", "Wyszukiwanie",
        ])
        #expect(AppTab(launchValue: "Radio") == .radio)
        #expect(AppTab(launchValue: "nie-ma") == nil)
    }

    @Test func shellTextsHaveNoEmojiOrSlashes() {
        let texts = [
            ShellText.moreMenu, ShellText.dataSection, ShellText.helpSection, ShellText.refresh,
            ShellText.forceRefresh, ShellText.updateProviders, ShellText.clearCache, ShellText.feedback,
            ShellText.about, ShellText.archive, ShellText.nowTv,
        ] + AppTab.allCases.flatMap { [$0.title, $0.accessibilityLabel] }
        for text in texts {
            #expect(!TranscriptText.containsEmoji(text), "\(text)")
            #expect(!text.contains("/"), "ukośnik byłby czytany na głos: \(text)")
            // Monitor brajlowski: komunikat w kilku linijkach (uwaga transkryptu z przebiegu 2).
            #expect(text.count <= TranscriptText.longLabelThreshold, "za długi tekst: \(text)")
        }
        #expect(ShellText.feedback == "Zgłoś błąd lub sugestię")
    }

    // MARK: przeglądarka

    @Test func loadIfNeededLoadsOnceThenOnlyRefreshesAfterChanges() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .radio, context: env.context)
        await model.loadIfNeeded()
        #expect(model.stations.phase == .loaded)
        #expect(await env.mock.callCount(of: .listSources) == 1)
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .listSources) == 1, "powrót na ekran nie wczytuje ponownie")
        env.context.dataDidChange(cacheCleared: false)
        await model.loadIfNeeded()
        #expect(await env.mock.callCount(of: .listSources) == 2, "po zmianie danych — ponowne wczytanie")
        #expect(env.texts == ["Wczytano 3 stacje."], "ponowne wczytanie po zmianie danych jest ciche")
    }

    @Test func refreshDuringAnnouncedLoadAnnouncesResultOnce() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        let gate = await env.mock.holdNext(.listSources)
        let first = Task { await model.load() }
        await gate.waitForArrival()
        #expect(await waitUntil { env.texts.contains(AnnouncementTexts.loadingStations) })
        // Sprawdzenie dostawców przy starcie skończyło się, zanim lista się wczytała.
        env.context.dataDidChange(cacheCleared: false)
        await model.refreshIfNeeded()
        await gate.open()
        await first.value
        #expect(env.texts == ["Ładowanie listy kanałów…", "Wczytano 5 stacji."])
        #expect(model.stationRows.count == 5)
    }

    @Test func refreshWithoutPendingLoadStaysSilent() async {
        let env = TestEnvironment(sleep: immediateSleep)
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load()
        env.announcer.removeAll()
        env.context.dataDidChange(cacheCleared: false)
        await model.refreshIfNeeded()
        #expect(env.texts.isEmpty)
    }

    @Test func byCategoryModeDoesNotAnnounceBrowserLists() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        model.viewMode = .byCategory
        await model.load()
        #expect(env.texts.isEmpty)
        #expect(model.preferredFocusRowID == nil)
        #expect(model.visibleRowFocusIDs.isEmpty)
    }

    @Test func focusIdentifiersFollowSelection() async {
        let env = TestEnvironment()
        let model = ScheduleBrowserModel(kind: .tv, context: env.context)
        await model.load()
        #expect(model.preferredFocusRowID == "stacja:teleman/Polsat")
        model.selectedStationID = Stations.tvp1.id
        #expect(model.preferredFocusRowID == "stacja:teleman/TVP-1")
        #expect(model.visibleRowFocusIDs.count == 5)
        model.viewMode = .byDay
        #expect(model.preferredFocusRowID == "dzien:2026-12-08")
        model.selectedDay = day("2026-12-10")
        #expect(model.preferredFocusRowID == "dzien:2026-12-10")
        model.viewMode = .byChannel
        model.stationFilter = "polsat"
        #expect(model.preferredFocusRowID == "stacja:teleman/Polsat", "wybrana stacja odfiltrowana — pierwszy wiersz")
    }

    @Test func deeperScreensLoadOnlyOnFirstAppearance() async {
        let env = TestEnvironment()
        let days = StationDaysModel(kind: .tv, station: Stations.tvp1, context: env.context)
        await days.loadIfNeeded()
        await days.loadIfNeeded()
        #expect(await env.mock.callCount(of: .daysForSource) == 1)
        #expect(days.preferredFocusRowID == "dzien:2026-12-08")
        days.selectedDay = day("2026-12-09")
        #expect(days.preferredFocusRowID == "dzien:2026-12-09")
        // Krok 28: przycisk „Pokaż wcześniejsze dni” przed 14 dniami (przykład: `can_load_earlier`).
        #expect(days.rowFocusIDs.count == 15)
        #expect(days.rowFocusIDs.first == EarlierDays.buttonFocusID)

        let stations = DayStationsModel(kind: .radio, day: day("2026-12-10"), context: env.context)
        await stations.loadIfNeeded()
        await stations.loadIfNeeded()
        #expect(await env.mock.callCount(of: .sourcesForDay) == 1)
        #expect(stations.preferredFocusRowID == "stacja:polskieradio/dwojka")
        #expect(stations.rowFocusIDs == ["stacja:polskieradio/dwojka", "stacja:polskieradio/jedynka"])

        let list = ProgramListModel(source: .schedule(kind: .tv, station: Stations.tvp1, day: fixtureToday), context: env.context)
        await list.loadIfNeeded()
        await list.loadIfNeeded()
        #expect(await env.mock.callCount(of: .getSchedule) == 1)
        #expect(list.rowFocusIDs.count == 4, "krok 20: przycisk „Pokaż wcześniejsze programy” i 3 programy")
        #expect(list.rowFocusIDs.first == ProgramListModel.earlierButtonFocusID)

        let details = list.makeDetails(for: list.rows[0])
        await details.loadIfNeeded()
        await details.loadIfNeeded()
        #expect(await env.mock.callCount(of: .getDetails) == 1)
    }

    // MARK: fokus

    @Test func focusPlannerOnAppearAndAfterLoad() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        #expect(planner.screenAppeared(preferredRow: "a") == "a", "gotowa lista — fokus na wierszu")

        let loading = FocusPlanner(now: clock.now)
        #expect(loading.screenAppeared(preferredRow: nil) == nil, "lista się wczytuje — fokus na tytule")
        clock.advance(.seconds(1))
        #expect(loading.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a", "b"]) == "a")
        #expect(loading.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a", "b"]) == nil, "tylko raz")

        let slow = FocusPlanner(now: clock.now)
        _ = slow.screenAppeared(preferredRow: nil)
        clock.advance(.seconds(5))
        #expect(slow.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == nil, "po długim czekaniu fokus zostaje")

        let tab = FocusPlanner(focusOnAppear: false, now: clock.now)
        #expect(tab.screenAppeared(preferredRow: "a") == nil, "zakładka nie zabiera fokusu z paska zakładek")
        #expect(tab.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == nil)
    }

    @Test func focusPlannerKeepsFocusOnReload() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        _ = planner.screenAppeared(preferredRow: "a")
        planner.focusChanged(to: "b")
        #expect(planner.listLoaded(preferredRow: "a", focusedRow: "b", rows: ["a", "b"]) == nil, "wiersz nadal jest")
        #expect(planner.listLoaded(preferredRow: "a", focusedRow: "b", rows: ["a"]) == "a", "wiersz zniknął")
        planner.focusChanged(to: "c")
        planner.focusChanged(to: nil)
        #expect(planner.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == "a", "fokus zginął razem z wierszem")
        planner.focusChanged(to: "a")
        planner.focusChanged(to: nil)
        #expect(planner.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == nil, "użytkownik przeszedł poza listę")
    }

    /// Krok 17: system po przejściu przenosi fokus VoiceOver sam (na „Wróć” albo górę
    /// ekranu) — kolejna próba przywraca wiersz, ale nie cofa wyboru użytkownika.
    @Test func focusAttemptsRestoreRowAfterSystemMovedFocus() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        #expect(planner.focusAttempts == [.milliseconds(450), .milliseconds(1100), .milliseconds(1800)])
        let target = planner.screenAppeared(preferredRow: "dzien:2026-12-09")
        #expect(target == "dzien:2026-12-09")
        let move = planner.beginMove(to: "dzien:2026-12-09")
        #expect(planner.attempt(move, currentFocus: nil) == .place, "pierwsza próba")
        planner.focusChanged(to: "dzien:2026-12-09")
        #expect(planner.attempt(move, currentFocus: "dzien:2026-12-09") == .keep, "fokus na miejscu")
        planner.focusChanged(to: nil)
        #expect(planner.attempt(move, currentFocus: nil) == .place, "system przeniósł fokus na „Wróć”")

        let userMove = planner.beginMove(to: "dzien:2026-12-09")
        planner.focusChanged(to: "dzien:2026-12-10")
        #expect(planner.attempt(userMove, currentFocus: "dzien:2026-12-10") == .stop, "użytkownik wybrał inny wiersz")
        #expect(planner.attempt(userMove, currentFocus: nil) == .stop)

        let stale = planner.beginMove(to: "a")
        let newer = planner.beginMove(to: "b")
        #expect(planner.attempt(stale, currentFocus: nil) == .stop, "nowsze przeniesienie")
        #expect(planner.attempt(newer, currentFocus: nil) == .place)
        planner.screenDisappeared(coveredByPush: true)
        #expect(planner.attempt(newer, currentFocus: nil) == .stop, "ekran zniknął")
    }

    /// Krok 17: ekran zakładki nie zabiera fokusu przy zmianie zakładki, ale po powrocie
    /// z otwartej stacji ustawia go na niej (punkt 22 testu na telefonie).
    @Test func tabScreenRestoresFocusOnlyAfterReturn() {
        let clock = TestClock()
        let tab = FocusPlanner(focusOnAppear: false, now: clock.now)
        #expect(tab.screenAppeared(preferredRow: "stacja:teleman/TVP-1") == nil, "pierwsze wejście do zakładki")
        tab.screenDisappeared(coveredByPush: false)
        #expect(tab.screenAppeared(preferredRow: "stacja:teleman/TVP-1") == nil, "powrót do zakładki z paska")
        tab.screenDisappeared(coveredByPush: true)
        #expect(tab.screenAppeared(preferredRow: "stacja:teleman/TVP-1") == "stacja:teleman/TVP-1", "powrót z dni stacji")
        tab.screenDisappeared(coveredByPush: false)
        #expect(tab.screenAppeared(preferredRow: "stacja:teleman/TVP-1") == nil, "znowu zmiana zakładki")

        // Powrót, gdy lista się jeszcze wczytuje: fokus po wczytaniu (w oknie startowym).
        tab.screenDisappeared(coveredByPush: true)
        #expect(tab.screenAppeared(preferredRow: nil) == nil)
        clock.advance(.seconds(1))
        #expect(tab.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == "a")
    }

    // MARK: transkrypty

    @Test func transcriptRendering() {
        let transcript = AccessibilityTranscript(
            screen: "tv-kanaly",
            settings: UITestLaunchOptions(environment: [:]).transcriptSettings,
            elements: [
                TranscriptElement(label: "Telewizja", traits: [.header], area: .navigationBar),
                TranscriptElement(label: "Widok", value: "wg kanałów", traits: [.button]),
                TranscriptElement(label: "TVP 1, ulubiona", traits: [.button], customActions: ["Usuń z ulubionych"]),
                TranscriptElement(label: "Radio", traits: [.selected, .button], area: .tabBar),
                TranscriptElement(label: "", traits: [.image], area: .tabBar),
            ],
            announcements: ["Wczytano 5 stacji."]
        )
        #expect(transcript.rendered == """
        Ekran: tv-kanaly
        Ustawienia: tekst: domyślny, wygląd: jasny
        Elementy w kolejności czytania: 5

        [pasek nawigacji]
        1. Telewizja — nagłówek

        [treść]
        2. Widok, wartość: wg kanałów — przycisk
        3. TVP 1, ulubiona — przycisk; akcje: Usuń z ulubionych

        [pasek zakładek]
        4. Radio — przycisk, wybrany
        5. (bez etykiety) — obrazek
           UWAGA: brak etykiety

        Ogłoszenia:
        - Wczytano 5 stacji.

        """)
    }

    @Test func transcriptWarningsAndDifference() {
        #expect(TranscriptText.containsEmoji("Ulubione ⭐"))
        #expect(!TranscriptText.containsEmoji("Dziś, wtorek, 8 grudnia — 19:30… 1/2 #3 ©"))
        let long = TranscriptElement(label: String(repeating: "a", count: 200))
        #expect(long.warnings == ["etykieta dłuższa niż 160 znaków"])
        #expect(TranscriptElement(label: "Pogoda\nwieczorem").line == "Pogoda / wieczorem")
        // Krok 11: przełącznik z wartością jak w VoiceOver, nie „1”/„0” z UIKit.
        #expect(TranscriptElement(label: "Napisy", value: "1", traits: [.button, .toggle]).line
            == "Napisy, wartość: włączony — przycisk, przełącznik")
        #expect(TranscriptElement(label: "Dołącz log", value: "0", traits: [.button, .toggle]).line
            == "Dołącz log, wartość: wyłączony — przycisk, przełącznik")
        #expect(TranscriptElement(label: "Licznik", value: "1").line == "Licznik, wartość: 1")

        #expect(TranscriptText.difference(expected: "a\nb\n", actual: "a\r\nb   \n\n").isEmpty)
        #expect(TranscriptText.difference(expected: "a\nb\nc", actual: "a\nx\nc") == ["- 2: b", "+ 2: x"])
        #expect(TranscriptText.difference(expected: "a", actual: "a\nb") == ["+ 2: b"])
        #expect(TranscriptText.difference(expected: "a\nb", actual: "b") == ["- 1: a"])
    }

    @Test func launchOptionsAndRequests() throws {
        let options = UITestLaunchOptions(environment: [
            "PROGRAMISTA_UI_ATRAPA": "1", "PROGRAMISTA_UI_SCENARIUSZ": "blad-listy",
            "PROGRAMISTA_UI_ZAKLADKA": "radio", "PROGRAMISTA_UI_WYGLAD": "ciemny",
            "PROGRAMISTA_UI_TEKST": "najwiekszy", "PROGRAMISTA_UI_KANAL": "/tmp/kanal",
        ])
        #expect(options.usesMock && options.isUITest)
        #expect(options.scenario == .stationsError)
        #expect(options.initialTab == .radio)
        #expect(options.appearance == .dark)
        #expect(options.textSize == .largest)
        #expect(options.channelDirectory == "/tmp/kanal")
        #expect(options.transcriptSettings == ["tekst: największy (AX5)", "wygląd: ciemny"])
        let none = UITestLaunchOptions(environment: [:])
        #expect(!none.isUITest && none.scenario == .standard && none.initialTab == nil)

        let request = UITestRequest(id: 3, kind: .customAction, element: "TVP 1", action: "Dodaj do ulubionych")
        let data = try JSONEncoder().encode(request)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"rodzaj\":\"akcja\""))
        #expect(try JSONDecoder().decode(UITestRequest.self, from: data) == request)
        #expect(UITestRequest.requestFileName(id: 3) == "zadanie-3.json")
        #expect(UITestRequest.resultFileName(id: 3) == "wynik-3.txt")
    }

    // MARK: atrapa testów interfejsu

    @Test func uiTestTransportKeepsFavoritesInMemory() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog)
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: backend, dayClock: FixedDayClock(fixtureToday), announcer: announcer, sleep: neverEndingSleep)
        let tv = ScheduleBrowserModel(kind: .tv, context: context)
        let radio = ScheduleBrowserModel(kind: .radio, context: context)
        await tv.load()
        await radio.load()
        announcer.removeAll()

        let polsat = try #require(tv.stations.value?.first { $0.name == "Polsat" })
        await tv.toggleFavorite(polsat)
        #expect(tv.stationRows.first?.accessibilityLabel == "Polsat, ulubiona")
        #expect(tv.stationRows.first?.favoriteActionName == "Usuń z ulubionych")
        let jedynka = try #require(radio.stations.value?.first { $0.sourceId == "jedynka" })
        await radio.toggleFavorite(jedynka)
        #expect(announcer.texts == ["Dodano do ulubionych: Polsat", "Dodano do ulubionych: Polskie Radio Jedynka"])

        // Lista z mostu ma już `is_favorite` i wpisy z prefiksami jak w zakładce Ulubione.
        let list = try await backend.listSources(kind: .tv, forceRefresh: false)
        #expect(list.sources.filter { $0.isFavorite == true }.map(\.name) == ["Polsat"])
        let favorites = try await backend.favoritesList()
        #expect(favorites.favorites.map(\.source.name) == ["TV: Polsat", "Radio: Polskie Radio Jedynka"])
        #expect(favorites.favorites.first?.source.sourceId == "{\"k\":\"tv\",\"p\":\"teleman\",\"s\":\"Polsat\"}")

        // Usunięcie w innej zakładce i synchronizacja przy powrocie.
        let again = try #require(tv.stations.value?.first { $0.name == "Polsat" })
        await tv.toggleFavorite(again)
        #expect(tv.stationRows.first?.accessibilityLabel == "Polsat")
        #expect(announcer.texts.last == "Usunięto z ulubionych: Polsat")
        let duplicate = try await backend.favoriteRemove(kind: .tv, source: again)
        #expect(!duplicate.changed && duplicate.message == nil)
    }

    @Test func uiTestScenarios() async throws {
        let failing = UITestBackend(catalog: fixtureCatalog, scenario: .stationsError)
        let context = ModelContext(backend: failing, dayClock: FixedDayClock(fixtureToday), announcer: RecordingAnnouncer(), sleep: neverEndingSleep)
        let model = ScheduleBrowserModel(kind: .tv, context: context)
        await model.load()
        #expect(model.stations.error?.code == .network)
        #expect(model.stations.error?.message == "Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.")
        #expect(model.days.phase == .loaded)
        await model.load()
        #expect(model.stations.phase == .loaded, "„Spróbuj ponownie” wczytuje listę")

        // Sprawdzenie dostawców w tym wariancie też się nie udaje (nie przeładowuje list).
        let maintenance = MaintenanceModel(context: context)
        await maintenance.updateProviders(automatic: true)
        #expect(maintenance.providersMessage?.hasPrefix("Błąd aktualizacji dostawców: ") == true)
        #expect(model.stations.phase == .loaded)

        let standard = UITestBackend(catalog: fixtureCatalog)
        let update = try await standard.updateProviders(forceCheck: true)
        #expect(update.message == "Dostawcy są aktualni.")
        #expect(!update.changed)

        // Odśwież w „Teraz w TV” (wymuszone) daje te same programy, nie przykład błędu dostawcy.
        let refreshed = try await standard.nowTv(forceRefresh: true)
        #expect(refreshed.statusText == "Załadowano programy: 3. Emitowane teraz: 2.")
        #expect(refreshed.items.count == 3)
    }
}

/// Zegar testowy dla `FocusPlanner`.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private let start = ContinuousClock.now
    private var offset: Duration = .zero

    var now: @Sendable () -> ContinuousClock.Instant {
        { [self] in
            lock.lock()
            defer { lock.unlock() }
            return start + offset
        }
    }

    func advance(_ duration: Duration) {
        lock.lock()
        offset += duration
        lock.unlock()
    }
}
