import Foundation
import ProgramistaFixtures
import Testing

@testable import ProgramistaKit

/// Komplet przykładowych odpowiedzi (wczytany raz).
let fixtureCatalog: FixtureCatalog = {
    do {
        return try FixtureCatalog(directory: ProgramistaFixtures.directoryURL)
    } catch {
        fatalError("Nie udało się wczytać przykładowych odpowiedzi: \(error)")
    }
}()

/// Data „dziś” generatora przykładów: wtorek 2026-12-08.
let fixtureToday = CalendarDay(year: 2026, month: 12, day: 8)!

func day(_ iso: String) -> CalendarDay {
    guard let value = CalendarDay(iso: iso) else {
        fatalError("Zła data w teście: \(iso)")
    }
    return value
}

func time(_ text: String) -> ClockTime {
    guard let value = ClockTime(text: text) else {
        fatalError("Zła godzina w teście: \(text)")
    }
    return value
}

/// Odpowiedź z pliku przykładu jako JSON.
func fixtureResponse(_ file: String) throws -> JSONValue {
    let entry = try #require(fixtureCatalog.entry(named: file), "brak przykładu \(file)")
    return try JSONValue(data: entry.response)
}

/// Pole `result` przykładu zdekodowane do typu.
func fixtureResult<Value: Decodable>(_ file: String, as type: Value.Type = Value.self) throws -> Value {
    let entry = try #require(fixtureCatalog.entry(named: file), "brak przykładu \(file)")
    return try BridgeCoding.decodeResult(type, from: entry.response, method: entry.method)
}

/// Argumenty, z którymi nagrano przykład.
func fixtureArguments(_ file: String) throws -> JSONValue {
    try #require(fixtureCatalog.entry(named: file), "brak przykładu \(file)").arguments
}

/// Wartość typu jako JSON (do porównań z argumentami przykładów).
func jsonValue<Value: Encodable>(_ value: Value) throws -> JSONValue {
    try JSONValue(data: BridgeCoding.makeEncoder().encode(value))
}

/// Uśpienie, które nigdy samo się nie kończy (kończy je tylko anulowanie):
/// start operacji nie zostanie ogłoszony.
let neverEndingSleep: @Sendable (Duration) async throws -> Void = { _ in
    try await Task.sleep(for: .seconds(3600))
}

/// Uśpienie natychmiastowe: start zostanie ogłoszony, gdy tylko operacja ustąpi wątku.
let immediateSleep: @Sendable (Duration) async throws -> Void = { _ in }

/// Środowisko testu modelu widoku: atrapa zaplecza z przykładami, zapis ogłoszeń.
@MainActor
struct TestEnvironment {
    let mock: MockTransport
    let backend: MockBackend
    let announcer: RecordingAnnouncer
    let context: ModelContext

    init(
        sleep: @escaping @Sendable (Duration) async throws -> Void = neverEndingSleep,
        today: CalendarDay = fixtureToday
    ) {
        mock = MockTransport(catalog: fixtureCatalog)
        backend = MockBackend(mock)
        announcer = RecordingAnnouncer()
        context = ModelContext(
            backend: backend,
            dayClock: FixedDayClock(today),
            announcer: announcer,
            sleep: sleep
        )
    }

    var texts: [String] { announcer.texts }
}

/// Czeka (oddając wątek), aż warunek będzie spełniony.
@MainActor
func waitUntil(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<1000 {
        if condition() { return true }
        await Task.yield()
    }
    for _ in 0..<400 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}

/// Stacje z przykładów.
enum Stations {
    static let tvp1 = Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1", isFavorite: false)
    static let tvp2 = Station(providerId: "teleman", sourceId: "TVP-2", name: "TVP 2", isFavorite: false)
    static let jedynka = Station(providerId: "polskieradio", sourceId: "jedynka", name: "Polskie Radio Jedynka", isFavorite: false)
    static let radio357 = Station(providerId: "radio357", sourceId: "357", name: "Radio 357", isFavorite: false)
    static let tvp1Accessibility = Station(providerId: "tvp", sourceId: "tvp1", name: "TVP 1", isFavorite: false)
    static let archiveTvp1 = Station(providerId: "fandom-archive", sourceId: "TVP 1", name: "TVP 1")
}

/// Pozycja ramówki do testów etykiet.
func scheduleItem(
    start: String? = "19:30", end: String? = nil, title: String = "Wiadomości",
    subtitle: String? = "magazyn informacyjny", features: [AccessibilityFeature] = [],
    kind: ContentKind? = nil, kindLabel: String? = nil, displayTitle: String? = nil
) -> ScheduleItem {
    ScheduleItem(
        providerId: "teleman", source: Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"),
        day: fixtureToday, start: start.map(time), end: end.map(time), title: title, subtitle: subtitle,
        accessibility: features, kind: kind, kindLabel: kindLabel, displayTitle: displayTitle
    )
}

/// Tekst interfejsu zwięzły dla monitora brajlowskiego (najwyżej
/// `TranscriptText.longLabelThreshold` znaków) i bez emoji (reguły dostępności 2 i 9).
func expectBrailleFriendly(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(!TranscriptText.containsEmoji(text), "emoji: \(text)", sourceLocation: sourceLocation)
    #expect(text.count <= TranscriptText.longLabelThreshold, "za długi tekst: \(text)", sourceLocation: sourceLocation)
}
