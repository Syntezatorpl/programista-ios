import Foundation
import Testing

@testable import ProgramistaKit

// Krok 16a: pomocniki testów przypomnień (wspólne dla plików `Reminder*Tests.swift`)
// i kilka testów samych pomocników.

/// Strefa testów: reguła wbudowana — wyniki nie zależą od bazy stref obrazu Linuksa.
let reminderZone = PolishTimeZone.builtIn

/// Chwila czasu polskiego.
func warsaw(_ iso: String, _ clock: String) -> Date {
    reminderZone.date(day: day(iso), time: time(clock))
}

/// Pozycja ramówki stacji (domyślnie TVP 1 z Telemana, dzień 2026-12-10).
func reminderItem(
    _ start: String?, _ title: String = "Wiadomości", day iso: String = "2026-12-10",
    station: Station = Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1"),
    end: String? = nil, subtitle: String? = nil, kind: ContentKind? = nil, kindLabel: String? = nil
) -> ScheduleItem {
    ScheduleItem(
        providerId: station.providerId, source: Station(providerId: station.providerId, sourceId: station.sourceId, name: station.name),
        day: day(iso), start: start.map(time), end: end.map(time), title: title, subtitle: subtitle,
        kind: kind, kindLabel: kindLabel
    )
}

/// Stacja TVP 1 z Telemana (jak w zakładce Telewizja).
let tvp1 = Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1", isFavorite: false)

/// Kandydat z listy Telewizji (jedna pozycja albo cała lista).
func tvCandidate(_ item: ScheduleItem, station: Station = tvp1) -> ReminderCandidate {
    ReminderCandidates.forList([item], source: .schedule(kind: .tv, station: station, day: item.day), zone: reminderZone)[0]
}

/// Przypomnienie z kandydata (bez usługi).
func makeReminder(
    _ candidate: ReminderCandidate, id: UUID = UUID(), created: Date = warsaw("2026-12-10", "08:00"),
    timing: ReminderTiming? = nil
) -> Reminder {
    Reminder(
        id: id, created: created, stationKey: candidate.stationKey!, stationName: candidate.stationName,
        title: candidate.title, day: candidate.day, start: candidate.start!, startDate: candidate.startDate!,
        source: candidate.source, program: candidate.program, customTiming: timing
    )
}

/// Zegar testu: chwila „teraz” zmieniana w trakcie testu.
final class ReminderTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ date: Date) {
        value = date
    }

    var now: Date {
        get {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
        set {
            lock.lock()
            value = newValue
            lock.unlock()
        }
    }

    var function: @Sendable () -> Date {
        { [self] in now }
    }
}

/// Pusty katalog tymczasowy na plik przypomnień.
func reminderTemporaryDirectory() -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("programista-przypomnienia-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

/// Środowisko testu usługi: atrapa mostu, zapis ogłoszeń, centrum powiadomień w pamięci,
/// plik w katalogu tymczasowym, stały zegar i strefa telefonu w Polsce.
@MainActor
struct ReminderEnvironment {
    let base: TestEnvironment
    let clock: ReminderTestClock
    let scheduler: InMemoryNotificationScheduler
    let background: InMemoryBackgroundRefreshScheduler
    let store: ReminderStore
    let service: RemindersService

    init(
        now: Date = warsaw("2026-12-10", "08:00"),
        authorization: NotificationAuthorization = .authorized,
        answer: NotificationAuthorization = .authorized,
        directory: URL = reminderTemporaryDirectory(),
        planOptions: NotificationPlanOptions = NotificationPlanOptions(),
        concurrentQueries: Int = 1,
        backgroundOptions: BackgroundRefreshOptions = BackgroundRefreshOptions(concurrentQueries: 1),
        deviceOffset: @escaping @Sendable (Date) -> Int = { PolishTimeZone.builtIn.secondsFromGMT(at: $0) }
    ) {
        base = TestEnvironment(today: day("2026-12-10"))
        clock = ReminderTestClock(now)
        scheduler = InMemoryNotificationScheduler(authorization: authorization, answer: answer)
        background = InMemoryBackgroundRefreshScheduler()
        store = ReminderStore(directory: directory)
        service = RemindersService(
            context: base.context, store: store, scheduler: scheduler, zone: reminderZone,
            now: clock.function, deviceOffset: deviceOffset, planOptions: planOptions,
            concurrentQueries: concurrentQueries, backgroundScheduler: background, backgroundOptions: backgroundOptions
        )
    }

    var texts: [String] { base.texts }
    var mock: MockTransport { base.mock }

    /// Ramówka do zwrócenia przez atrapę (`get_schedule`).
    func scheduleResponse(_ items: [ScheduleItem], kind: ScheduleKind = .tv, station: Station = tvp1, day iso: String = "2026-12-10") throws -> MockResponse {
        let result = ScheduleResult(kind: kind, source: station, day: day(iso), items: items)
        return .resultJSON(try BridgeCoding.makeEncoder().encode(result))
    }

    func pendingIDs() async -> [String] {
        await scheduler.pendingSorted.map(\.identifier)
    }
}

@Suite("Przypomnienia: pomocniki testów")
struct ReminderSupportTests {
    @Test func warsawHelperUsesPolishTime() {
        // 2026-12-10 19:30 czasu polskiego (zima, UTC+1) to 18:30 UTC.
        #expect(warsaw("2026-12-10", "19:30") == Date(timeIntervalSince1970: 1_796_927_400))
    }

    @Test func clockCanMove() {
        let clock = ReminderTestClock(warsaw("2026-12-10", "08:00"))
        clock.now = warsaw("2026-12-10", "09:00")
        #expect(clock.function() == warsaw("2026-12-10", "09:00"))
    }
}
