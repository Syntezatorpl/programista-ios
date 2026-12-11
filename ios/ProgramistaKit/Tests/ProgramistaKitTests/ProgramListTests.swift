import Foundation
import Testing

@testable import ProgramistaKit

@MainActor
@Suite("Lista programów")
struct ProgramListTests {
    func tvList(_ env: TestEnvironment, station: Station = Stations.tvp1) -> ProgramListModel {
        ProgramListModel(source: .schedule(kind: .tv, station: station, day: fixtureToday), context: env.context)
    }

    @Test func loadsRowsWithLabelsTitleAndFocus() async {
        let env = TestEnvironment()
        let model = tvList(env)
        #expect(model.title == "TVP 1, Dziś, wtorek, 8 grudnia")
        await model.load()
        #expect(model.rows.map(\.accessibilityLabel) == [
            "06:00, Kawa czy herbata?, magazyn informacyjny",
            "19:30, Wiadomości, magazyn informacyjny",
            "20:05, Pogoda, magazyn informacyjny",
        ])
        #expect(model.rows.map(\.timeText) == ["06:00", "19:30", "20:05"])
        #expect(model.rows[1].subtitleText == "magazyn informacyjny")
        #expect(model.rows[1].featuresText == nil)
        #expect(env.texts == ["Wczytano 3 programy."])
        #expect(model.preferredFocusRowID == model.rows.first?.id)
    }

    @Test func selectionAndIdsSurviveReload() async throws {
        let env = TestEnvironment()
        let model = tvList(env)
        await model.load()
        let ids = model.rows.map(\.id)
        model.selectedRowID = ids[1]
        await model.load()
        #expect(model.rows.map(\.id) == ids)
        #expect(model.selectedRowID == ids[1])
        #expect(model.preferredFocusRowID == ids[1])

        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        let shorter = ScheduleResult(kind: .tv, source: tv.source, day: tv.day, items: [tv.items[0]])
        await env.mock.enqueue(.getSchedule, try .result(shorter))
        await model.load()
        #expect(model.selectedRowID == nil)
        #expect(model.preferredFocusRowID == ids[0])
    }

    @Test func duplicateRowsGetDistinctIds() {
        let item = scheduleItem()
        let rows = ProgramRow.makeRows([item, item, scheduleItem(start: nil)], style: .schedule)
        #expect(Set(rows.map(\.id)).count == 3)
        #expect(rows[0].id == "19:30|Wiadomości|0")
        #expect(rows[1].id == "19:30|Wiadomości|1")
    }

    @Test func accessibilityScheduleShowsFeaturesAndFilterMessage() async {
        let env = TestEnvironment()
        let model = ProgramListModel(
            source: .schedule(kind: .tvAccessibility, station: Stations.tvp1Accessibility, day: fixtureToday),
            context: env.context
        )
        await model.load()
        #expect(model.rows.map(\.accessibilityLabel) == ["19:30, Wiadomości, program, napisy, język migowy"])
        #expect(model.rows[0].featuresText == "napisy, język migowy")
        #expect(model.allCount == 2)

        await env.mock.enqueue(.getSchedule, .fixture("get_schedule--tv_accessibility-filtered.json"))
        await model.load()
        #expect(model.state == .empty(message: "Brak programów spełniających wybrane udogodnienia."))
        #expect(env.texts.last == "Brak programów spełniających wybrane udogodnienia.")
    }

    @Test func reloadsAfterAccessibilityFilterChangeOnly() async {
        let env = TestEnvironment()
        let a11y = ProgramListModel(
            source: .schedule(kind: .tvAccessibility, station: Stations.tvp1Accessibility, day: fixtureToday),
            context: env.context
        )
        let tv = tvList(env)
        await a11y.load()
        await tv.load()
        await a11y.reloadIfFiltersChanged()
        #expect(await env.mock.callCount(of: .getSchedule) == 2)
        env.context.accessibilityFiltersDidChange()
        await a11y.reloadIfFiltersChanged()
        await tv.reloadIfFiltersChanged()
        #expect(await env.mock.callCount(of: .getSchedule) == 3)
    }

    @Test func categoryLiveSliceCanBeEmpty() async throws {
        let env = TestEnvironment()
        let live: LiveSport = try fixtureResult("live_sport.json")
        let polsatSport = try #require(live.sources.first { $0.sourceId == "Polsat-Sport" })
        let model = ProgramListModel(
            source: .category(categoryId: "sport", station: polsatSport, day: day("2026-12-09"), liveOnly: true),
            context: env.context
        )
        await model.load()
        #expect(model.state == .empty(message: "Brak transmisji na żywo dla wybranego kanału i dnia."))
        #expect(model.title == "Polsat Sport, Jutro, środa, 9 grudnia")
        let call = try #require(await env.mock.calls.first)
        #expect(call.method == "category_schedule")
        #expect(call.arguments["live_only"] == .bool(true))
    }

    @Test func archiveRowsAndEmptyArchive() async throws {
        let env = TestEnvironment()
        let model = ProgramListModel(source: .archive(station: Stations.archiveTvp1, day: day("1995-03-01")), context: env.context)
        await model.load()
        #expect(model.title == "TVP 1, środa, 1 marca 1995")
        #expect(model.rows.map(\.titleText) == [
            "Teleranek — program dla dzieci", "Dziennik Telewizyjny", "Teatr Telewizji — spektakl",
            "Zakończenie programu", "bez tytułu",
        ])
        #expect(model.rows[0].subtitleText == nil)
        #expect(env.texts == ["Wczytano 5 programów."])

        await env.mock.enqueue(.archiveSchedule, try .result(ArchiveSchedule(source: Stations.archiveTvp1, day: day("1995-03-01"), items: [])))
        await model.load()
        #expect(model.state == .empty(message: "Brak danych."))
    }

    @Test func searchResultsHaveKindColumn() async throws {
        let env = TestEnvironment()
        let search: SearchResults = try fixtureResult("search.json")
        let model = ProgramListModel(source: .search(searchId: "search-1", source: search.sources[2], day: fixtureToday), context: env.context)
        await model.load()
        #expect(model.rows.map(\.accessibilityLabel) == ["19:30, Wiadomości, magazyn informacyjny, Telewizja"])
        #expect(model.rows[0].kindText == "Telewizja")
        #expect(model.rowStyle == .search)
        #expect(model.title == "TVP 1 (Telewizja), Dziś, wtorek, 8 grudnia")
    }

    @Test func errorThenRetry() async {
        let env = TestEnvironment()
        let model = tvList(env, station: Stations.tvp2)
        await model.load()
        #expect(model.state.phase == .failed)
        #expect(model.state.error?.code == .network)
        #expect(model.state.error?.recovery == .retry)
        #expect(env.texts == ["Błąd: Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem."])
        await env.mock.enqueue(.getSchedule, .fixture("get_schedule--tv.json"))
        await model.load()
        #expect(model.state.phase == .loaded)
    }

    @Test func lateResponseForOlderRequestIsIgnored() async {
        let env = TestEnvironment()
        let model = tvList(env)
        await env.mock.enqueue(.getSchedule, .fixture("get_schedule--radio.json"))
        let gate = await env.mock.holdNext(.getSchedule)
        let older = Task { await model.load() }
        await gate.waitForArrival()
        await model.load()
        #expect(model.rows.first?.item.title == "Kawa czy herbata?")
        await gate.open()
        await older.value
        #expect(model.rows.first?.item.title == "Kawa czy herbata?")
        #expect(env.texts == ["Wczytano 3 programy."])
    }

    @Test func cancelledReloadKeepsPreviousRows() async {
        let env = TestEnvironment()
        let model = tvList(env)
        await model.load()
        let gate = await env.mock.holdNext(.getSchedule)
        let task = Task { await model.load() }
        await gate.waitForArrival()
        #expect(model.state.isLoading)
        #expect(model.rows.count == 3)
        task.cancel()
        await gate.open()
        await task.value
        #expect(model.state.phase == .loaded)
        #expect(model.rows.count == 3)
        #expect(env.texts == ["Wczytano 3 programy."])
    }

    @Test func forceRefreshAfterClearingCacheOnce() async {
        let env = TestEnvironment()
        let model = tvList(env)
        env.context.dataDidChange(cacheCleared: true)
        await model.load()
        await model.load()
        let flags = await env.mock.calls(of: .getSchedule).map { $0.arguments["force_refresh"] }
        #expect(flags == [.bool(true), .bool(false)])
    }
}

@MainActor
@Suite("Szczegóły programu")
struct ProgramDetailsTests {
    @Test func scheduleDetailsShowSummaryThenFullText() async throws {
        let env = TestEnvironment()
        let list = ProgramListModel(source: .schedule(kind: .tv, station: Stations.tvp1, day: fixtureToday), context: env.context)
        await list.load()
        let details = list.makeDetails(for: list.rows[0])
        #expect(details.text == "Program poranny.")
        #expect(details.headerAccessibilityLabel == "Kawa czy herbata?, TVP 1, Dziś, wtorek, 8 grudnia, od 06:00 do 19:30, magazyn informacyjny")
        await details.load()
        #expect(details.text == "Opis:\nMagazyn poranny.\n\nW tym odcinku:\nGoście w studiu.")
        #expect(details.state.phase == .loaded)
        // Szybka odpowiedź: bez ogłoszeń (start nie był ogłoszony).
        #expect(env.texts == ["Wczytano 3 programy."])
        let call = try #require(await env.mock.calls(of: .getDetails).first)
        #expect(call.arguments["kind"] == .string("tv"))
    }

    @Test func withoutSummaryShowsLoadingTextAndEmptyTextFallsBackToTitle() async throws {
        let env = TestEnvironment()
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        let details = ProgramDetailsModel(source: .schedule(kind: .tv, item: tv.items[1]), context: env.context)
        #expect(details.text == "Ładowanie szczegółów…")
        await env.mock.enqueue(.getDetails, try .result(ScheduleDetails(kind: .tv, text: "  ")))
        await details.load()
        #expect(details.text == "Wiadomości")
    }

    @Test func slowDetailsAnnounceStartAndEnd() async throws {
        let env = TestEnvironment(sleep: immediateSleep)
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        let details = ProgramDetailsModel(source: .schedule(kind: .tv, item: tv.items[0]), context: env.context)
        let gate = await env.mock.holdNext(.getDetails)
        let task = Task { await details.load() }
        await gate.waitForArrival()
        #expect(await waitUntil { !env.texts.isEmpty })
        await gate.open()
        await task.value
        #expect(env.texts == ["Ładowanie szczegółów…", "Wczytano szczegóły."])
    }

    @Test func errorKeepsSummaryAndShowsError() async throws {
        let env = TestEnvironment()
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        let details = ProgramDetailsModel(source: .schedule(kind: .tv, item: tv.items[0]), context: env.context)
        await env.mock.enqueue(.getDetails, .error(BridgeError(code: .provider, message: "Nieznany błąd.")))
        await details.load()
        #expect(details.text == "Program poranny.\n\nBłąd:\nNieznany błąd.")
        #expect(details.state.error?.code == .provider)
        #expect(env.texts == ["Błąd: Nieznany błąd."])
    }

    @Test func nowTvDetailsWithAndWithoutLink() async throws {
        let env = TestEnvironment()
        let now: NowTvResult = try fixtureResult("now_tv.json")
        let withLink = ProgramDetailsModel(source: .nowTv(item: now.items[0]), context: env.context)
        #expect(withLink.text == now.items[0].summary + "\n\nŁadowanie dodatkowego opisu…")
        #expect(withLink.headerAccessibilityLabel == "Wiadomości, TVP 1, od 19:30 do 20:05, magazyn informacyjny")
        await withLink.load()
        #expect(withLink.text.hasSuffix("\n\nOpis:\nNajważniejsze wydarzenia dnia."))

        var item = now.items[2]
        item.detailsRef = nil
        let withoutLink = ProgramDetailsModel(source: .nowTv(item: item), context: env.context)
        #expect(!withoutLink.needsLoading)
        await withoutLink.load()
        #expect(withoutLink.text == "Status: Rozpocznie się za chwilę\nStacja: TVP 2\nCzas: 20:05–21:40\nTytuł: Film na dobranoc")
        #expect(await env.mock.callCount(of: .nowTvDetails) == 1)

        let failing = ProgramDetailsModel(source: .nowTv(item: now.items[1]), context: env.context)
        await env.mock.enqueue(.nowTvDetails, .error(BridgeError(code: .network, message: "Brak sieci.")))
        await failing.load()
        #expect(failing.text == now.items[1].summary + "\n\nNie udało się pobrać dodatkowego opisu: Brak sieci.")
    }

    @Test func archiveDetailsNeedNoCall() async throws {
        let env = TestEnvironment()
        let archive: ArchiveSchedule = try fixtureResult("archive_schedule.json")
        let details = ProgramDetailsModel(source: .archive(item: archive.items[0]), context: env.context)
        #expect(details.text == "16:00\nTeleranek — program dla dzieci")
        #expect(details.headerAccessibilityLabel == "Teleranek — program dla dzieci, TVP 1, środa, 1 marca 1995, od 16:00")
        await details.load()
        #expect(await env.mock.calls.isEmpty)
        let empty = ProgramDetailsModel(source: .archive(item: archive.items[4]), context: env.context)
        #expect(empty.text == "Brak szczegółów.")
    }

    @Test func searchAndCategoryDetails() async throws {
        let env = TestEnvironment()
        let search: SearchSchedule = try fixtureResult("search_schedule.json")
        let searchDetails = ProgramDetailsModel(source: .search(item: search.items[0]), context: env.context)
        await searchDetails.load()
        #expect(searchDetails.text == "Najważniejsze wydarzenia dnia w kraju i na świecie.")

        let live: LiveSport = try fixtureResult("live_sport.json")
        let category = ProgramDetailsModel(source: .category(item: live.items[0]), context: env.context)
        #expect(category.text == "piłka nożna")
        await category.load()
        #expect(category.text == "Opis:\nTransmisja meczu.")
    }
}
