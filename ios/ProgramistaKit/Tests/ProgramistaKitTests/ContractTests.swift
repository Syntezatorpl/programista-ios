import Foundation
import Testing

@testable import ProgramistaKit

/// Każda przykładowa odpowiedź dekoduje się do typów pakietu, a typy nie gubią pól.
@Suite("Kontrakt mostu: dekodowanie przykładów")
struct FixtureDecodingTests {
    static let successFiles = fixtureCatalog.entries.filter(\.ok).map(\.file)
    static let errorFiles = fixtureCatalog.entries.filter { !$0.ok }.map(\.file)

    @Test func catalogMatchesContractVersion() {
        #expect(fixtureCatalog.contractVersion == BridgeMethod.contractVersion)
        #expect(fixtureCatalog.today == fixtureToday)
        #expect(fixtureCatalog.entries.count == 87)
        #expect(Self.errorFiles.count == 15)
        #expect(Self.successFiles.count == 72)
    }

    @Test func everyMethodHasSuccessFixture() {
        let methods = Set(fixtureCatalog.entries.filter(\.ok).map(\.method))
        #expect(methods == Set(BridgeMethod.allCases.map(\.rawValue)))
        #expect(BridgeMethod.allCases.count == 38)
    }

    @Test func pingListsExactlyTheseMethods() throws {
        let ping: PingInfo = try fixtureResult("ping.json")
        #expect(ping.methods.sorted() == BridgeMethod.allCases.map(\.rawValue).sorted())
        #expect(ping.bridgeApiVersion == 5, "krok 20: wersja 5")
    }

    @Test(arguments: FixtureDecodingTests.successFiles)
    func successFixtureDecodesWithoutLosingFields(file: String) throws {
        let entry = try #require(fixtureCatalog.entry(named: file))
        let original = try #require(try JSONValue(data: entry.response)["result"])
        let reencoded = try Self.decodeAndReencode(entry)
        let missing = Self.uncovered(original, by: reencoded, path: "result")
        #expect(missing.isEmpty, "\(file): pola nieobecne w typach Swift albo zmienione: \(missing)")
    }

    @Test(arguments: FixtureDecodingTests.errorFiles)
    func errorFixtureBecomesBridgeError(file: String) throws {
        let entry = try #require(fixtureCatalog.entry(named: file))
        let response = try JSONValue(data: entry.response)
        let payload = try #require(response["error"])
        let expectedCode = try #require(payload["code"]?.stringValue)
        let expectedMessage = try #require(payload["message"]?.stringValue)
        do {
            _ = try BridgeCoding.decodeResult(JSONValue.self, from: entry.response, method: entry.method)
            Issue.record("\(file): oczekiwano błędu")
        } catch let error as BridgeError {
            #expect(error.code.rawValue == expectedCode)
            #expect(error.code.isKnown, "\(file): kod \(expectedCode) nieznany w BridgeErrorCode")
            #expect(file == "error--\(expectedCode).json")
            #expect(error.message == expectedMessage)
            #expect(error.errorDescription == expectedMessage)
            #expect(error.type == payload["type"]?.stringValue)
            #expect(error.details == payload["details"]?.stringValue)
        }
    }

    @Test func everyBridgeErrorCodeHasFixture() {
        let codes = Set(Self.errorFiles.map { $0.replacingOccurrences(of: "error--", with: "").replacingOccurrences(of: ".json", with: "") })
        #expect(codes == Set(BridgeErrorCode.bridgeCodes.map(\.rawValue)))
        #expect(BridgeErrorCode.bridgeCodes.count == 15)
    }

    @Test func unknownErrorCodeKeepsPolishMessage() throws {
        let data = Data(#"{"ok": false, "error": {"code": "nowy_kod", "message": "Coś nowego się nie udało."}}"#.utf8)
        do {
            _ = try BridgeCoding.decodeResult(JSONValue.self, from: data, method: "ping")
            Issue.record("oczekiwano błędu")
        } catch let error as BridgeError {
            #expect(error.code == .unknown("nowy_kod"))
            #expect(!error.code.isKnown)
            #expect(error.message == "Coś nowego się nie udało.")
            #expect(error.recovery == .retry)
        }
    }

    @Test func errorCodesRoundTripAndSuggestRecovery() {
        for code in BridgeErrorCode.bridgeCodes {
            #expect(BridgeErrorCode(rawValue: code.rawValue) == code)
        }
        #expect(BridgeError(code: .a11yIndexNotReady, message: "x").recovery == .startAccessibilityAnalysis)
        #expect(BridgeError(code: .jobNotFound, message: "x").recovery == .startAccessibilityAnalysis)
        #expect(BridgeError(code: .searchNotFound, message: "x").recovery == .searchAgain)
        #expect(BridgeError(code: .invalidInput, message: "x").recovery == .correctInput)
        #expect(BridgeError(code: .network, message: "x").recovery == .retry)
    }

    @Test func malformedResponseIsBadResponseWithMethodName() {
        let broken = Data(#"{"ok": true, "result": {"kind": "tv"}}"#.utf8)
        do {
            _ = try BridgeCoding.decodeResult(SourceList.self, from: broken, method: "list_sources")
            Issue.record("oczekiwano błędu")
        } catch let error as BridgeError {
            #expect(error.code == .badResponse)
            #expect(error.message.hasPrefix("Nie udało się odczytać odpowiedzi metody „list_sources”: brak pola „count”"))
        } catch {
            Issue.record("zły typ błędu: \(error)")
        }
        do {
            _ = try BridgeCoding.decodeResult(SourceList.self, from: Data("nie JSON".utf8), method: "list_sources")
            Issue.record("oczekiwano błędu")
        } catch let error as BridgeError {
            #expect(error.code == .badResponse)
        } catch {
            Issue.record("zły typ błędu: \(error)")
        }
    }

    @Test func selectedFixturesHaveExpectedValues() throws {
        let schedule: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        #expect(schedule.items.count == 3)
        #expect(schedule.items[1].start == time("19:30"))
        #expect(schedule.items[1].end == time("20:05"))
        #expect(schedule.items[2].end == nil)
        #expect(schedule.source.isFavorite == false)

        let a11y: ScheduleResult = try fixtureResult("get_schedule--tv_accessibility.json")
        #expect(a11y.items[0].accessibility == [.subtitles, .signLanguage])
        #expect(a11y.filters?.features == AccessibilityFeature.all)
        #expect(a11y.allCount == 2)

        let favorites: SourceList = try fixtureResult("list_sources--favorites.json")
        #expect(favorites.sources[0].favorite?.kind == .radio)
        #expect(favorites.sources[1].sourceId == #"{"k":"tv","p":"teleman","s":"TVP-1"}"#)

        let job: A11yJobStatus = try fixtureResult("a11y_index_status--none.json")
        #expect(job.state == .notStarted)
        #expect(job.jobId == nil)
        #expect(job.message == "Udogodnienia nie zostały jeszcze przeanalizowane.")

        let search: SearchResults = try fixtureResult("search.json")
        #expect(search.mode == .online)
        #expect(search.cursor == 3905)
        #expect(search.sources.map(\.kind) == [.radio, .archive, .tv, .tvAccessibility, .tv])

        let details: SearchDetails = try fixtureResult("search_details--local.json")
        #expect(details.source == .local)

        let https: HttpsSelftest = try fixtureResult("selftest_https.json")
        #expect(https.requests.elapsedMs == 123.4)
        #expect(https.urllib.status == 200)

        let initResult: InitResult = try fixtureResult("init.json")
        #expect(initResult.kinds.map(\.kind) == ScheduleKind.all)
        #expect(initResult.kinds.first(where: { $0.kind == .radio })?.daysFromToday == true)
    }

    /// Dekoduje wynik do typu metody i koduje go z powrotem do JSON.
    static func decodeAndReencode(_ entry: FixtureCatalog.Entry) throws -> JSONValue {
        func roundTrip<Value: Codable>(_ type: Value.Type) throws -> JSONValue {
            try jsonValue(BridgeCoding.decodeResult(type, from: entry.response, method: entry.method))
        }
        guard let method = BridgeMethod(rawValue: entry.method) else {
            throw BridgeError(code: .unknownMethod, message: entry.method)
        }
        switch method {
        case .ping: return try roundTrip(PingInfo.self)
        case .initialize: return try roundTrip(InitResult.self)
        case .listSources: return try roundTrip(SourceList.self)
        case .listDays: return try roundTrip(DayList.self)
        case .daysForSource: return try roundTrip(StationDays.self)
        case .sourcesForDay: return try roundTrip(DayStations.self)
        case .getSchedule: return try roundTrip(ScheduleResult.self)
        case .getDetails: return try roundTrip(ScheduleDetails.self)
        case .nowTv: return try roundTrip(NowTvResult.self)
        case .nowTvDetails: return try roundTrip(NowTvDetails.self)
        case .tvCategories: return try roundTrip(TvCategories.self)
        case .liveSport: return try roundTrip(LiveSport.self)
        case .categorySchedule: return try roundTrip(CategorySchedule.self)
        case .categoryDetails: return try roundTrip(DetailsText.self)
        case .a11yIndexStart, .a11yIndexStatus, .a11yIndexCancel: return try roundTrip(A11yJobStatus.self)
        case .search, .searchMore: return try roundTrip(SearchResults.self)
        case .searchSchedule: return try roundTrip(SearchSchedule.self)
        case .searchDetails: return try roundTrip(SearchDetails.self)
        case .archiveYears: return try roundTrip(ArchiveYears.self)
        case .archiveDaysInMonth: return try roundTrip(ArchiveMonthDays.self)
        case .archiveSourcesForDay: return try roundTrip(ArchiveDayStations.self)
        case .archiveSchedule: return try roundTrip(ArchiveSchedule.self)
        case .favoritesList: return try roundTrip(FavoritesList.self)
        case .favoriteAdd, .favoriteRemove: return try roundTrip(FavoriteChange.self)
        case .getSettings, .setSettings: return try roundTrip(Settings.self)
        case .updateProviders: return try roundTrip(UpdateProvidersResult.self)
        case .providersStatus: return try roundTrip(ProvidersStatus.self)
        case .clearCache: return try roundTrip(MessageResult.self)
        case .logPath: return try roundTrip(LogFiles.self)
        case .diagnostics: return try roundTrip(Diagnostics.self)
        case .feedbackPrepare: return try roundTrip(PreparedFeedback.self)
        case .selftestCache: return try roundTrip(CacheSelftest.self)
        case .selftestHttps: return try roundTrip(HttpsSelftest.self)
        }
    }

    /// Ścieżki pól oryginału (poza `null`), których nie ma w wartości po podróży
    /// przez typy Swift albo które mają inną wartość.
    static func uncovered(_ original: JSONValue, by copy: JSONValue?, path: String) -> [String] {
        switch original {
        case .null:
            return []
        case .object(let fields):
            guard case .object(let other)? = copy else { return [path] }
            return fields.keys.sorted().flatMap { key in
                uncovered(fields[key]!, by: other[key], path: "\(path).\(key)")
            }
        case .array(let items):
            guard case .array(let other)? = copy, other.count == items.count else { return [path] }
            return items.indices.flatMap { index in
                uncovered(items[index], by: other[index], path: "\(path)[\(index)]")
            }
        default:
            return original == copy ? [] : [path]
        }
    }
}

/// Pozycje i stacje wracają do mostu dokładnie w postaci z kontraktu.
@Suite("Kontrakt mostu: kodowanie argumentów")
struct EncodingTests {
    @Test func scheduleItemsReturnToDetailsUnchanged() throws {
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        #expect(try jsonValue(tv.items[0]) == fixtureArguments("get_details--tv.json")["item"])

        let radio: ScheduleResult = try fixtureResult("get_schedule--radio.json")
        #expect(try jsonValue(radio.items[0]) == fixtureArguments("get_details--radio.json")["item"])

        let live: LiveSport = try fixtureResult("live_sport.json")
        #expect(try jsonValue(live.items[0]) == fixtureArguments("category_details.json")["item"])
    }

    @Test func emptyFieldsAreSentAsNull() throws {
        let tv: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        let withoutEnd = try jsonValue(tv.items[2])
        #expect(withoutEnd["end"] == .null)
        #expect(withoutEnd["accessibility"] == .array([]))
        #expect(withoutEnd["kind"] == nil)
        #expect(withoutEnd["display_title"] == nil)
        let withoutSummary = try jsonValue(tv.items[1])
        #expect(withoutSummary["details_summary"] == .null)
        #expect(withoutSummary["end"] == .string("20:05"))
    }

    @Test func searchItemsKeepKindFields() throws {
        let schedule: SearchSchedule = try fixtureResult("search_schedule.json")
        #expect(try jsonValue(schedule.items[0]) == fixtureArguments("search_details.json")["item"])

        let a11y: SearchSchedule = try fixtureResult("search_schedule--a11y.json")
        #expect(try jsonValue(a11y.items[0]) == fixtureArguments("search_details--local.json")["item"])
    }

    @Test func nowTvItemsReturnToDetailsUnchanged() throws {
        let now: NowTvResult = try fixtureResult("now_tv.json")
        #expect(try jsonValue(now.items[0]) == fixtureArguments("now_tv_details.json")["item"])

        var withoutLink = now.items[2]
        withoutLink.detailsRef = nil
        #expect(try jsonValue(withoutLink) == fixtureArguments("now_tv_details--no-link.json")["item"])
    }

    @Test func stationsReturnExactlyAsReceived() throws {
        let tv: SourceList = try fixtureResult("list_sources--tv.json")
        #expect(try jsonValue(tv.sources[2]) == fixtureArguments("get_schedule--tv.json")["source"])

        let radio: SourceList = try fixtureResult("list_sources--radio.json")
        #expect(try jsonValue(radio.sources[2]) == fixtureArguments("days_for_source--radio.json")["source"])

        let favorites: SourceList = try fixtureResult("list_sources--favorites.json")
        #expect(try jsonValue(favorites.sources[0]) == fixtureArguments("favorite_remove.json")["source"])

        let live: LiveSport = try fixtureResult("live_sport.json")
        #expect(try jsonValue(live.sources[0]) == fixtureArguments("category_schedule--live.json")["source"])

        let search: SearchResults = try fixtureResult("search.json")
        #expect(try jsonValue(search.sources[2]) == fixtureArguments("search_schedule.json")["source"])

        let archive: ArchiveDayStations = try fixtureResult("archive_sources_for_day.json")
        #expect(try jsonValue(archive.sources[0]) == fixtureArguments("archive_schedule.json")["source"])
    }

    @Test func settingsAndFeedbackArgumentsMatchContract() throws {
        let update = SettingsUpdate.accessibilityFilters(AccessibilityFilters(ad: true, jm: false, n: false))
        #expect(try jsonValue(update) == fixtureArguments("set_settings.json"))

        let partial = SettingsUpdate(searchKindFilters: .init(archive: false))
        #expect(try jsonValue(partial) == .object(["search_kind_filters": .object(["archive": .bool(false)])]))

        let feedback = FeedbackRequest(
            kind: .bug, title: "Brak ramówki Radia 357",
            description: "Po wybraniu stacji lista programów jest pusta.",
            email: "uzytkownik@example.com", includeLog: true
        )
        #expect(try jsonValue(feedback) == fixtureArguments("feedback_prepare.json"))
    }

    /// Każda metoda `Backend` wysyła argumenty zgodne z nagranym przykładem.
    @Test func backendMethodsSendContractArguments() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        let tv: SourceList = try fixtureResult("list_sources--tv.json")
        let tvp1 = tv.sources[2]
        let tvSchedule: ScheduleResult = try fixtureResult("get_schedule--tv.json")
        let now: NowTvResult = try fixtureResult("now_tv.json")
        let live: LiveSport = try fixtureResult("live_sport.json")
        let search: SearchResults = try fixtureResult("search.json")
        let searchSchedule: SearchSchedule = try fixtureResult("search_schedule.json")
        let archiveStations: ArchiveDayStations = try fixtureResult("archive_sources_for_day.json")
        let favorites: SourceList = try fixtureResult("list_sources--favorites.json")

        typealias Call = (file: String, run: () async throws -> Void)
        let calls: [Call] = [
            ("list_sources--tv.json", { _ = try await backend.listSources(kind: .tv, forceRefresh: false) }),
            ("list_days--radio.json", { _ = try await backend.listDays(kind: .radio, forceRefresh: false) }),
            ("days_for_source--tv.json", { _ = try await backend.daysForSource(kind: .tv, source: tvp1, forceRefresh: false) }),
            ("sources_for_day--tv.json", { _ = try await backend.sourcesForDay(kind: .tv, day: fixtureToday, forceRefresh: false) }),
            ("get_schedule--tv.json", { _ = try await backend.schedule(kind: .tv, source: tvp1, day: fixtureToday, forceRefresh: false) }),
            ("get_details--tv.json", { _ = try await backend.details(kind: .tv, item: tvSchedule.items[0], forceRefresh: false) }),
            ("now_tv_details.json", { _ = try await backend.nowTvDetails(item: now.items[0], forceRefresh: false) }),
            ("category_schedule--live.json", {
                _ = try await backend.categorySchedule(categoryId: "sport", source: live.sources[0], day: day("2026-12-09"), liveOnly: true, forceRefresh: false)
            }),
            ("category_details.json", { _ = try await backend.categoryDetails(item: live.items[0], forceRefresh: false) }),
            ("a11y_index_status.json", { _ = try await backend.a11yIndexStatus(jobId: "a11y_index-2", waitMilliseconds: 5000) }),
            ("a11y_index_cancel.json", { _ = try await backend.a11yIndexCancel(jobId: "a11y_index-1") }),
            ("search.json", { _ = try await backend.search(query: "wiadomości", kinds: nil) }),
            ("search_more.json", { _ = try await backend.searchMore(searchId: "search-1") }),
            ("search_schedule.json", { _ = try await backend.searchSchedule(searchId: "search-1", source: search.sources[2], day: fixtureToday) }),
            ("search_details.json", { _ = try await backend.searchDetails(item: searchSchedule.items[0]) }),
            ("archive_days_in_month.json", { _ = try await backend.archiveDaysInMonth(year: 1995, month: 3, forceRefresh: false) }),
            ("archive_sources_for_day.json", { _ = try await backend.archiveSourcesForDay(day: day("1995-03-01"), forceRefresh: false) }),
            ("archive_schedule.json", { _ = try await backend.archiveSchedule(source: archiveStations.sources[0], day: day("1995-03-01"), forceRefresh: false) }),
            ("favorite_add--tv.json", { _ = try await backend.favoriteAdd(kind: .tv, source: tvp1) }),
            ("favorite_remove.json", { _ = try await backend.favoriteRemove(kind: .favorites, source: favorites.sources[0]) }),
            ("set_settings.json", { _ = try await backend.updateSettings(.accessibilityFilters(AccessibilityFilters(ad: true, jm: false, n: false))) }),
            ("init.json", {
                _ = try await backend.initialize(InitArguments(
                    dataDir: "/var/mobile/Containers/Data/Application/00000000-0000-4000-8000-000000000000/Library/Application Support/Programista",
                    cacheDir: "/var/mobile/Containers/Data/Application/00000000-0000-4000-8000-000000000000/Library/Caches/Programista",
                    appVersion: "0.1.0"
                ))
            }),
        ]
        for call in calls {
            await mock.clearCalls()
            try await call.run()
            let recorded = await mock.calls
            let entry = try #require(fixtureCatalog.entry(named: call.file))
            #expect(recorded.count == 1)
            #expect(recorded.first?.method == entry.method, "\(call.file)")
            let arguments = recorded.first?.arguments ?? .null
            #expect(entry.arguments.isContained(in: arguments), "\(call.file): \(arguments) nie zawiera \(entry.arguments)")
        }
    }

    @Test func optionalArgumentsAreOmittedAndFlagsAreExplicit() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        _ = try await backend.a11yIndexStatus(jobId: nil, waitMilliseconds: 0)
        _ = try await backend.listSources(kind: .radio, forceRefresh: true)
        _ = try await backend.selftestHTTPS(url: nil)
        let calls = await mock.calls
        #expect(calls[0].arguments == .object(["wait_ms": .number(0)]))
        #expect(calls[1].arguments == .object(["kind": .string("radio"), "force_refresh": .bool(true)]))
        #expect(calls[2].arguments == .object([:]))
    }
}
