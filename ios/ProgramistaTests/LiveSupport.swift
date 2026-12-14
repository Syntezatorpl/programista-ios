import Foundation
import ProgramistaKit
import XCTest
@testable import Programista

/// Wspólne zaplecze testów integracyjnych: jedno na proces, jak w aplikacji.
///
/// Serwer wyszukiwania autora jest w testach zablokowany: rdzeń czyta adres z
/// `PROGRAMISTA_HUB_BASE_URL` przy imporcie, czyli przy starcie interpretera, więc
/// zmienna jest ustawiana, zanim cokolwiek uruchomi Pythona (aplikacja jako host
/// testów jednostkowych sama Pythona nie uruchamia — `AppServices.isHostingUnitTests`).
enum TestBackend {
    static let blockedHubURL = "http://127.0.0.1:9/programista-zablokowany-w-testach"

    static let shared: PythonBackend = {
        setenv("PROGRAMISTA_HUB_BASE_URL", blockedHubURL, 1)
        return PythonBackend(environment: .standard())
    }()

    static var interpreter: PythonInterpreter { shared.interpreter }

    /// Wspólne przygotowanie dla wszystkich klas (`setUp`): start środowiska i aktualizacja
    /// paczek dostawców bez wymuszenia, jak aplikacja przy starcie — raz na proces, bez względu
    /// na to, która klasa biegnie pierwsza. Błąd serwisu przy aktualizacji trafia tylko do logu:
    /// klasy działają wtedy na paczkach wbudowanych i same pomijają testy na żywych serwisach.
    static func prepare() async throws {
        try await preparation.value
    }

    private static let preparation = Task {
        _ = try await shared.startup.run()
        do {
            let update = try await TestLog.timed("przygotowanie_update_providers_s") {
                try await shared.updateProviders(forceCheck: false)
            }
            TestLog.note("PRZYGOTOWANIE", update.message)
        } catch let error as BridgeError where Live.isServiceSide(error) {
            TestLog.note("PRZYGOTOWANIE", "aktualizacja dostawców: serwis niedostępny (\(error.code)): \(error.message)")
        }
    }
}

/// Pomiary i odpowiedzi do logu przebiegu (wiersze `PROGRAMISTA-…`).
enum TestLog {
    static func metric(_ name: String, _ value: Double) {
        print(String(format: "PROGRAMISTA-METRYKA %@=%.3f", name, value))
    }

    static func note(_ label: String, _ text: String) {
        print("PROGRAMISTA-\(label) \(text.prefix(4_000))")
    }

    static func now() -> Double {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
    }

    /// Mierzy czas operacji i zapisuje go jako metrykę.
    static func timed<Value>(_ name: String, _ operation: () async throws -> Value) async rethrows -> Value {
        let started = now()
        let value = try await operation()
        metric(name, now() - started)
        return value
    }
}

/// Rozróżnienie „serwis niedostępny” od błędu aplikacji w testach na żywych serwisach.
///
/// - Po stronie serwisu: `network` (brak połączenia, czas, błąd HTTP), `provider`
///   (dostawca nie rozpoznał strony — zwykle zmiana serwisu), `provider_pack`.
///   Taki wynik nie wywraca testu: kandydat jest pomijany, a gdy żaden nie zadziała,
///   test jest pomijany z opisem.
/// - Błąd aplikacji: każdy inny kod (`bad_args`, `bad_response`, `transport`, `internal`,
///   `storage`, `io` i pozostałe) — test kończy się niepowodzeniem.
/// - Znane usterki dostawców po stronie autora: Radio Gdańsk, Radio Poznań, TOK FM,
///   wPolsce24, TV Puls — pomijane z góry.
enum Live {
    static let knownBroken = ["gdańsk", "poznań", "tok fm", "wpolsce", "puls"]

    static func isKnownBroken(_ station: Station) -> Bool {
        let name = station.name.lowercased()
        let provider = station.providerId.lowercased()
        return knownBroken.contains { name.contains($0) || provider.contains($0.replacingOccurrences(of: " ", with: "")) }
    }

    static func isServiceSide(_ error: BridgeError) -> Bool {
        [BridgeErrorCode.network, .provider, .providerPack].contains(error.code)
    }

    /// Błąd aplikacji przerywa test; błąd serwisu wraca jako opis do pominięcia.
    static func serviceProblem(_ error: Error, context: String, file: StaticString = #filePath, line: UInt = #line) -> String? {
        guard let bridgeError = error as? BridgeError else {
            XCTFail("\(context): nieoczekiwany błąd \(error)", file: file, line: line)
            return nil
        }
        if isServiceSide(bridgeError) {
            let text = "\(context): serwis niedostępny (\(bridgeError.code)): \(bridgeError.message)"
            TestLog.note("SERWIS", text)
            return text
        }
        XCTFail("\(context): błąd aplikacji \(bridgeError.code): \(bridgeError.message) \(bridgeError.details ?? "")", file: file, line: line)
        return nil
    }

    /// Ramówka i szczegóły dla pierwszej działającej stacji rodzaju (najpierw `preferred`).
    /// Zwraca pozycję z ramówki albo `nil` (wtedy w `problems` są powody — tylko serwisowe).
    static func scheduleAndDetails(
        kind: ScheduleKind,
        preferred: [String],
        backend: PythonBackend,
        problems: inout [String]
    ) async throws -> ScheduleItem? {
        let sources: SourceList
        do {
            sources = try await TestLog.timed("list_sources_\(kind.rawValue)_s") {
                try await backend.listSources(kind: kind, forceRefresh: false)
            }
        } catch {
            if let problem = serviceProblem(error, context: "list_sources \(kind.rawValue)") {
                problems.append(problem)
            }
            return nil
        }
        let lowered = preferred.map { $0.lowercased() }
        let ordered = sources.sources
            .filter { !isKnownBroken($0) }
            .sorted { first, second in
                let a = lowered.firstIndex(of: first.name.lowercased()) ?? Int.max
                let b = lowered.firstIndex(of: second.name.lowercased()) ?? Int.max
                return a < b
            }
        for station in ordered.prefix(6) {
            let context = "\(kind.rawValue) „\(station.name)” (\(station.providerId))"
            do {
                let days = try await backend.daysForSource(kind: kind, source: station, forceRefresh: false, pastDays: false)
                guard let day = days.days.contains(days.today) ? days.today : days.days.first else {
                    problems.append("\(context): brak dni")
                    continue
                }
                let schedule = try await TestLog.timed("get_schedule_\(kind.rawValue)_s") {
                    try await backend.schedule(kind: kind, source: station, day: day, forceRefresh: false)
                }
                guard let item = schedule.items.first(where: { $0.title.count >= 3 }) else {
                    problems.append("\(context): pusta ramówka \(day)")
                    continue
                }
                let details = try await TestLog.timed("get_details_\(kind.rawValue)_s") {
                    try await backend.details(kind: kind, item: item, forceRefresh: false)
                }
                TestLog.note("RAMOWKA", "\(context) \(day): \(schedule.count) pozycji, pierwsza „\(item.title)”, opis \(details.text.count) znaków")
                XCTAssertEqual(details.kind, kind)
                XCTAssertEqual(schedule.source.sourceId, station.sourceId)
                return item
            } catch {
                if let problem = serviceProblem(error, context: context) {
                    problems.append(problem)
                } else {
                    return nil
                }
            }
        }
        return nil
    }
}
