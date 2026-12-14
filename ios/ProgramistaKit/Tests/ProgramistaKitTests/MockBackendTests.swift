import Foundation
import Testing

@testable import ProgramistaKit

/// Zapisuje długości uśpień zamiast czekać.
actor SleepRecorder {
    private(set) var durations: [Duration] = []

    func record(_ duration: Duration) {
        durations.append(duration)
    }
}

@Suite("MockBackend i MockTransport")
struct MockBackendTests {
    @Test func routesCallsToMatchingFixtures() async throws {
        let backend = MockBackend(catalog: fixtureCatalog)
        let radio = try await backend.listSources(kind: .radio, forceRefresh: false)
        #expect(radio.sources.map(\.name) == ["Polskie Radio Dwójka", "Polskie Radio Jedynka", "Radio 357"])
        let tv = try await backend.listSources(kind: .tv, forceRefresh: true)
        #expect(tv.count == 5)
        let favorites = try await backend.listDays(kind: .favorites, forceRefresh: false, pastDays: false)
        #expect(favorites.count == 14)
        let schedule = try await backend.schedule(kind: .tv, source: Stations.tvp1, day: fixtureToday, forceRefresh: false)
        #expect(schedule.items.map(\.title) == ["Kawa czy herbata?", "Wiadomości", "Pogoda"])
    }

    @Test func recordedErrorFixtureIsReturnedForItsArguments() async {
        let backend = MockBackend(catalog: fixtureCatalog)
        do {
            _ = try await backend.schedule(kind: .tv, source: Stations.tvp2, day: fixtureToday, forceRefresh: false)
            Issue.record("oczekiwano błędu sieci")
        } catch let error as BridgeError {
            #expect(error.code == .network)
            #expect(error.message == "Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.")
            #expect(error.type == "RuntimeError")
            #expect(error.details?.hasPrefix("Traceback") == true)
        } catch {
            Issue.record("zły typ błędu: \(error)")
        }
    }

    @Test func queueTakesPrecedenceThenDefaultThenFixtures() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        await mock.enqueue(.clearCache, try .result(MessageResult(message: "pierwsza")))
        await mock.enqueue(.clearCache, try .result(MessageResult(message: "druga")))
        await mock.setDefault(.clearCache, try .result(MessageResult(message: "domyślna")))
        #expect(try await backend.clearCache().message == "pierwsza")
        #expect(try await backend.clearCache().message == "druga")
        #expect(try await backend.clearCache().message == "domyślna")
        await mock.setDefault(.clearCache, nil)
        #expect(try await backend.clearCache().message == "Wyczyszczono cache.")
        #expect(await mock.callCount(of: .clearCache) == 4)
    }

    @Test func injectedBridgeErrorAndTransportFailure() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        let error = BridgeError(code: .storage, message: "Błąd bazy danych: zablokowana")
        await mock.enqueue(.providersStatus, .error(error))
        await #expect(throws: error) { _ = try await backend.providersStatus() }

        let failure = BridgeError(code: .transport, message: "Nie udało się uruchomić Pythona.")
        await mock.enqueue(.ping, .transportFailure(failure))
        await #expect(throws: failure) { _ = try await backend.ping() }

        await mock.enqueue(.logPath, .raw(Data("{to nie jest JSON".utf8)))
        do {
            _ = try await backend.logPath()
            Issue.record("oczekiwano błędu")
        } catch let error as BridgeError {
            #expect(error.code == .badResponse)
            #expect(error.message.contains("„log_path”"))
        }
    }

    @Test func fixtureByNameAndUnknownFixture() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        await mock.enqueue(.listSources, .fixture("list_sources--radio.json"))
        #expect(try await backend.listSources(kind: .tv, forceRefresh: false).kind == .radio)
        await mock.enqueue(.listDays, .fixture("nie-ma.json"))
        await #expect(throws: BridgeError.self) { _ = try await backend.listDays(kind: .tv, forceRefresh: false, pastDays: false) }
    }

    @Test func delaysUseInjectedSleep() async throws {
        let recorder = SleepRecorder()
        let mock = MockTransport(catalog: fixtureCatalog, sleep: { await recorder.record($0) })
        let backend = MockBackend(mock)
        await mock.setDefaultDelay(.milliseconds(20))
        await mock.setDelay(.seconds(2), for: .nowTv)
        await mock.enqueue(.ping, .fixture("ping.json"), delay: .milliseconds(500))
        _ = try await backend.clearCache()
        _ = try await backend.nowTv(forceRefresh: false)
        _ = try await backend.ping()
        #expect(await recorder.durations == [.milliseconds(20), .seconds(2), .milliseconds(500)])
    }

    @Test func gateHoldsOnlyTheNextCall() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        let gate = await mock.holdNext(.archiveYears)
        let held = Task { try await backend.archiveYears() }
        await gate.waitForArrival()
        // Kolejne wywołanie tej samej metody nie czeka na bramkę.
        let second = try await backend.archiveYears()
        #expect(second.years == [1996, 1995])
        await gate.open()
        #expect(try await held.value.years == [1996, 1995])
    }

    @Test func callLogKeepsArguments() async throws {
        let mock = MockTransport(catalog: fixtureCatalog)
        let backend = MockBackend(mock)
        _ = try await backend.archiveDaysInMonth(year: 1995, month: 3, forceRefresh: true)
        let call = try #require(await mock.calls.first)
        #expect(call.method == "archive_days_in_month")
        #expect(call.arguments == .object([
            "year": .number(1995), "month": .number(3), "force_refresh": .bool(true),
        ]))
    }

    @Test func fixtureMatchingPrefersSameKindAndSuccess() {
        let tvCall = JSONValue.object(["kind": .string("tv")])
        #expect(fixtureCatalog.bestMatch(method: "list_sources", arguments: tvCall)?.file == "list_sources--tv.json")
        let radioCall = JSONValue.object(["kind": .string("radio")])
        #expect(fixtureCatalog.bestMatch(method: "list_sources", arguments: radioCall)?.file == "list_sources--radio.json")
        // Rodzaj bez przykładu: dowolny przykład metody zamiast błędu.
        let other = JSONValue.object(["kind": .string("tv"), "source": .object([:])])
        #expect(fixtureCatalog.bestMatch(method: "favorite_remove", arguments: other)?.file == "favorite_remove.json")
        #expect(fixtureCatalog.bestMatch(method: "nie_ma", arguments: .object([:])) == nil)
    }

    @Test func jsonValueContainment() throws {
        let fixture = try JSONValue(data: Data(#"{"kind": "tv", "source": {"id": "TVP-1"}}"#.utf8))
        let call = try JSONValue(data: Data(#"{"kind": "tv", "force_refresh": false, "source": {"id": "TVP-1", "name": "TVP 1"}}"#.utf8))
        #expect(fixture.isContained(in: call))
        #expect(!call.isContained(in: fixture))
        #expect(JSONValue.number(3).isContained(in: .number(3)))
        #expect(!JSONValue.array([.number(1)]).isContained(in: .array([.number(1), .number(2)])))
        #expect(try JSONValue.number(1995).data() == Data("1995".utf8))
        #expect(try JSONValue.number(123.4).data() == Data("123.4".utf8))
    }
}
