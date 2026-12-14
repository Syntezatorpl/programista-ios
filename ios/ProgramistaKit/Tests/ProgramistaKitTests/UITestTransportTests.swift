import Foundation
import Testing

@testable import ProgramistaKit

/// Atrapa testów interfejsu (`UITestTransport`, `UITestScenario`): ulubione w pamięci
/// i warianty przykładowych odpowiedzi, z których korzystają testy interfejsu aplikacji.
@MainActor
@Suite("Atrapa testów interfejsu")
struct UITestTransportTests {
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

    @Test func accessibilityTabScenarios() async throws {
        // Każdy wariant: gotowy indeks, a nowa analiza kończy się przy pierwszym odpytaniu.
        let standard = UITestBackend(catalog: fixtureCatalog)
        let announcer = RecordingAnnouncer()
        let context = ModelContext(backend: standard, dayClock: FixedDayClock(fixtureToday), announcer: announcer, sleep: neverEndingSleep)
        let model = AccessibilityTabModel(context: context)
        await model.loadIfNeeded()
        #expect(model.browser.stationRows.count == 3)
        #expect(announcer.texts == ["Wczytano 3 stacje."])
        await model.refresh(force: true)
        #expect(model.analysis.analysis == .finished)
        #expect(announcer.texts.last == "Analiza udogodnień zakończona: 3 stacje, 4 dni.")

        // „analiza-udogodnien”: postęp 22 procent i przerwanie przyjęte przez most.
        let slow = UITestBackend(catalog: fixtureCatalog, scenario: .accessibilityAnalysis)
        let slowMock = await slow.uiTransport.mock
        let slowContext = ModelContext(backend: slow, dayClock: FixedDayClock(fixtureToday), announcer: RecordingAnnouncer(), sleep: neverEndingSleep)
        let running = AccessibilityTabModel(context: slowContext)
        let task = Task { await running.loadIfNeeded() }
        // Stan bez indeksu, start i postęp; trzecie odpytanie czeka (analiza w toku).
        #expect(await waitForCalls(slowMock, .a11yIndexStatus, atLeast: 3))
        #expect(running.analysisSection?.progressValue == "22 procent, krok 4 z 18")
        #expect(running.analysisSection?.text == "Analizowanie udogodnień…")
        // Sprawdzenie dostawców przy starcie skończone po starcie analizy → analiza od nowa.
        // Po ponownym starcie i pierwszym jego odpytaniu (które w atrapie czeka) analiza nadal
        // trwa z postępem 22 procent: nie wraca do 0 procent i nie kończy się odpowiedzią „gotowe”.
        slowContext.dataDidChange(cacheCleared: false)
        let restart = Task { await running.loadIfNeeded() }
        #expect(await waitForCalls(slowMock, .a11yIndexStart, atLeast: 2))
        #expect(await waitForCalls(slowMock, .a11yIndexStatus, atLeast: 4))
        #expect(running.analysis.analysis == .running)
        #expect(running.analysisSection?.progressValue == "22 procent, krok 4 z 18")
        await running.perform(.cancel)
        #expect(running.analysisSection?.text == "Przerywanie analizy…")
        #expect(running.analysisSection?.progressValue == "22 procent, krok 4 z 18")
        restart.cancel()
        task.cancel()
        await restart.value
        await task.value
    }

    @Test func sportCategoryScenarioAddsPolsat() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .sportCategory)
        let result = try await backend.tvCategories(forceRefresh: false)
        let stations = try #require(SportCategoryStations(categories: result))
        #expect(stations.contains(id: StationID(providerId: "teleman", sourceId: "Polsat"), name: "Polsat"))
        #expect(stations.ids.count == 3)
        #expect(result.categories.first(where: \.liveFilter)?.count == 3)
        #expect(!stations.contains(id: Stations.tvp1.id, name: Stations.tvp1.name))
        #expect(UITestLaunchOptions(environment: ["PROGRAMISTA_UI_SCENARIUSZ": "kategoria-sport"]).scenario == .sportCategory)
        // Standardowa atrapa: kategoria Sport z przykładu (TVP Sport, Polsat Sport).
        let standard = try await UITestBackend(catalog: fixtureCatalog).tvCategories(forceRefresh: false)
        #expect(SportCategoryStations(categories: standard)?.ids.count == 2)
    }

    /// Czeka, aż atrapa dostanie co najmniej `count` wywołań metody — na stan zamiast
    /// stałej liczby `Task.yield()`, której wynik zależał od szeregowania zadań.
    private func waitForCalls(_ mock: MockTransport, _ method: BridgeMethod, atLeast count: Int) async -> Bool {
        for _ in 0..<2000 {
            if await mock.callCount(of: method) >= count { return true }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return await mock.callCount(of: method) >= count
    }

    @Test func newScenariosParseFromLaunchEnvironment() {
        #expect(UITestScenario.allCases.map(\.rawValue) == [
            "standardowy", "blad-listy", "wolny", "analiza-udogodnien", "szukaj-bez-sieci", "szukaj-bledy",
            "kategoria-sport", "wczesniejsze-programy", "szukaj-nowe-stacje", "wczesniejsze-dni",
        ])
        let options = UITestLaunchOptions(environment: ["PROGRAMISTA_UI_SCENARIUSZ": "szukaj-bez-sieci"])
        #expect(options.scenario == .searchOffline)
    }
}

/// Warianty atrapy dla wcześniejszych programów i „Pokaż więcej”.
@MainActor
@Suite("Atrapa testów interfejsu: wcześniejsze programy i „Pokaż więcej”")
struct EarlierProgramsScenarioTests {
    @Test func earlierProgramsScenarioCutsTodayAndGivesFullDay() async throws {
        let plain = UITestBackend(catalog: fixtureCatalog, scenario: .standard)
        let standard = try await plain.schedule(kind: .tv, source: Stations.tvp1, day: fixtureToday, forceRefresh: false)
        #expect(standard.canLoadEarlier == false, "w zwykłej atrapie bez przycisku")
        #expect(standard.items.count == 3)

        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .earlierPrograms)
        let cut = try await backend.schedule(kind: .tv, source: Stations.tvp1, day: fixtureToday, forceRefresh: false)
        #expect(cut.canLoadEarlier == true)
        #expect(cut.items.map(\.title) == ["Wiadomości", "Pogoda"])
        let full = try await backend.schedule(kind: .tv, source: Stations.tvp1, day: fixtureToday, forceRefresh: false, fullDay: true)
        #expect(full.items.count == 3)
        #expect(full.fullDay == true && full.earlierCount == 1 && full.canLoadEarlier == false)
    }

    @Test func showMoreScenarioAddsTwentyStations() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .searchMoreStations)
        let first = try await backend.search(query: "wiadomości", kinds: nil)
        let more = try await backend.searchMore(searchId: try #require(first.searchId))
        #expect(more.count == first.count + 24)
        #expect(more.sources.count == first.sources.count + 20)
        #expect(more.sources.contains { $0.name == "Kanał 20" && $0.count == 1 })
        #expect(more.days.first { $0.day == fixtureToday }?.count == 72)
    }
}

/// Wariant atrapy dla wcześniejszych dni.
@MainActor
@Suite("Atrapa testów interfejsu: wcześniejsze dni")
struct EarlierDaysScenarioTests {
    @Test func standardScenarioHasNoButton() async throws {
        let plain = UITestBackend(catalog: fixtureCatalog, scenario: .standard)
        let days = try await plain.listDays(kind: .tv, forceRefresh: false, pastDays: false)
        #expect(days.canLoadEarlier == false, "w zwykłej atrapie bez przycisku — transkrypty innych ekranów bez minionych dni")
        #expect(days.days.count == 14)
        let station = try await plain.daysForSource(kind: .tv, source: Stations.tvp1, forceRefresh: false, pastDays: false)
        #expect(station.canLoadEarlier == false)
        let categories = try await plain.tvCategories(forceRefresh: false)
        #expect(categories.earlierDays == [])
    }

    @Test func earlierDaysScenarioAddsTwoDays() async throws {
        let backend = UITestBackend(catalog: fixtureCatalog, scenario: .earlierDays)
        let days = try await backend.listDays(kind: .radio, forceRefresh: false, pastDays: false)
        #expect(days.canLoadEarlier == true)
        let past = try await backend.listDays(kind: .radio, forceRefresh: false, pastDays: true)
        #expect(past.days.prefix(2) == [day("2026-12-06"), day("2026-12-07")])
        #expect(past.days.count == days.days.count + 2)
        #expect(past.pastDays == true && past.earlierCount == 2 && past.canLoadEarlier == false)
        let station = try await backend.daysForSource(kind: .tv, source: Stations.tvp1, forceRefresh: false, pastDays: true)
        #expect(station.days.first == day("2026-12-06"))
        let categories = try await backend.tvCategories(forceRefresh: false)
        #expect(categories.earlierDays == [day("2026-12-06"), day("2026-12-07")])
    }

    @Test func pastFixturesOnlyForPastRequests() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        let jedynka = try await backend.daysForSource(kind: .radio, source: Stations.jedynka, forceRefresh: false, pastDays: false)
        #expect(jedynka.pastDays == false, "zwykłe wywołanie nie dostaje przykładu z minionymi dniami")
        let past = try await backend.daysForSource(kind: .radio, source: Stations.jedynka, forceRefresh: false, pastDays: true)
        #expect(past.pastDays == true)
    }
}
