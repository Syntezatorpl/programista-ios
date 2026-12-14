#if DEBUG
import Foundation

/// Centrum powiadomień w testach interfejsu (zmienna `PROGRAMISTA_UI_POWIADOMIENIA`, tylko
/// konfiguracja Debug): atrapa w pamięci (`InMemoryNotificationScheduler`) z danym stanem zgody
/// i odpowiedzią na prośbę o nią albo prawdziwe centrum systemu (jeden test z oknem zgody).
public enum UITestNotificationsMode: String, Hashable, Sendable, CaseIterable {
    /// Zgoda już udzielona.
    case authorized = "zgoda"
    /// Powiadomienia wyłączone w Ustawieniach.
    case denied = "odmowa"
    /// Nie zapytano; prośba daje zgodę (domyślnie w atrapie).
    case notDetermined = "brak-decyzji"
    /// Nie zapytano; prośba daje odmowę (okno „Powiadomienia są wyłączone”).
    case notDeterminedThenDenied = "brak-decyzji-odmowa"
    /// Prawdziwe centrum powiadomień systemu (okno zgody SpringBoard).
    case system = "system"

    /// Stan zgody na starcie atrapy; `nil` — centrum systemu.
    public var authorization: NotificationAuthorization? {
        switch self {
        case .authorized: return .authorized
        case .denied: return .denied
        case .notDetermined, .notDeterminedThenDenied: return .notDetermined
        case .system: return nil
        }
    }

    /// Odpowiedź „użytkownika” atrapy na prośbę o zgodę.
    public var answer: NotificationAuthorization {
        self == .notDeterminedThenDenied ? .denied : .authorized
    }
}

/// Ustawienia przypomnień aplikacji uruchomionej przez test interfejsu.
///
/// - `PROGRAMISTA_UI_POWIADOMIENIA` — centrum powiadomień (`UITestNotificationsMode`);
///   domyślnie `brak-decyzji`.
/// - `PROGRAMISTA_UI_TERAZ` — chwila „teraz” usługi przypomnień (ISO 8601 z przesunięciem,
///   np. `2026-12-08T19:00:00+01:00`); domyślnie `defaultNow(today:)`.
public struct UITestReminderOptions: Hashable, Sendable {
    public static let notificationsKey = "PROGRAMISTA_UI_POWIADOMIENIA"
    public static let nowKey = "PROGRAMISTA_UI_TERAZ"

    public var notifications: UITestNotificationsMode
    /// Chwila z zmiennej; `nil` — domyślna dla dnia „dziś” przykładów.
    public var now: Date?

    public init(environment: [String: String]) {
        notifications = environment[Self.notificationsKey].flatMap(UITestNotificationsMode.init(rawValue:)) ?? .notDetermined
        now = environment[Self.nowKey].flatMap(ReminderDateFormat.date(from:))
    }

    /// Domyślna chwila „teraz” atrapy: 19:00 czasu polskiego dnia „dziś” przykładów
    /// (2026-12-08). W przykładach mostu „Kawa czy herbata?” (06:00–19:30) jest wtedy
    /// emitowana, „Wiadomości” (19:30) i „Pogoda” (20:05) są przed emisją, a ramówka radia
    /// (06:00, 09:00) i sekcja „Teraz” w „Teraz w TV” — bez opcji przypomnienia.
    public static func defaultNow(today: CalendarDay, zone: PolishTimeZone = .standard) -> Date {
        zone.date(day: today, time: ClockTime(hour: 19, minute: 0)!)
    }

    /// Chwila „teraz” usługi w atrapie.
    public func resolvedNow(today: CalendarDay, zone: PolishTimeZone = .standard) -> Date {
        now ?? Self.defaultNow(today: today, zone: zone)
    }
}

extension UITestReminderOptions {
    /// `PROGRAMISTA_UI_PRZYPOMNIENIA=przyklad` — plik przypomnień atrapy z trzema przykładami
    /// (ekran „Przypomnienia”, trasa z powiadomienia, zrzuty przy AX5) zapisany przed startem
    /// usługi, czyli bez ogłoszeń: wzorce transkryptów nie zależą od kolejności ogłoszeń.
    public static let sampleKey = "PROGRAMISTA_UI_PRZYPOMNIENIA"
    public static let sampleValue = "przyklad"

    public static func seedsSample(_ environment: [String: String]) -> Bool {
        environment[sampleKey] == sampleValue
    }

    /// Przykłady z ramówki TVP 1 atrapy (`get_schedule--tv.json`) przy chwili „teraz” 19:00:
    /// - dziś 19:30 „Wiadomości” — czas domyślny, zgodne z ramówką;
    /// - dziś 20:05 „Pogoda” — 30 minut przed, co 10 minut, godzina zmieniona z 20:00;
    /// - jutro 06:00 „Kawa czy herbata?” — czas domyślny, nie ma w aktualnej ramówce.
    /// Wszystkie sprawdzone „teraz”, więc automatyczne sprawdzenie przy starcie ich nie dotyka
    /// (wzorce transkryptów nie zależą od tego, czy zdążyło się skończyć).
    public static func sampleFile(today: CalendarDay, now: Date, zone: PolishTimeZone = .standard) -> ReminderFile {
        let station = Station(providerId: "teleman", sourceId: "TVP-1", name: "TVP 1")
        func item(_ day: CalendarDay, _ start: String, _ end: String?, _ title: String, _ ref: String, _ summary: String?) -> ScheduleItem {
            ScheduleItem(
                providerId: "teleman", source: station, day: day,
                start: ClockTime(text: start), end: end.flatMap(ClockTime.init(text:)), title: title,
                subtitle: "magazyn informacyjny", detailsRef: ref, detailsSummary: summary
            )
        }
        let tomorrow = today.adding(days: 1)
        let todayItems = [
            item(today, "06:00", "19:30", "Kawa czy herbata?", "/tv/Kawa-Czy-Herbata-3001", "Program poranny."),
            item(today, "19:30", "20:05", "Wiadomości", "/tv/Wiadomosci-1001", nil),
            item(today, "20:05", nil, "Pogoda", "/tv/Pogoda-3002", "Prognoza pogody."),
        ]
        let tomorrowItems = [item(tomorrow, "06:00", "19:30", "Kawa czy herbata?", "/tv/Kawa-Czy-Herbata-3001", "Program poranny.")]
        let todayCandidates = ReminderCandidates.forList(todayItems, source: .schedule(kind: .tv, station: station, day: today), zone: zone)
        let tomorrowCandidates = ReminderCandidates.forList(tomorrowItems, source: .schedule(kind: .tv, station: station, day: tomorrow), zone: zone)

        func reminder(_ candidate: ReminderCandidate, number: Int, timing: ReminderTiming?, check: ReminderCheck?) -> Reminder {
            Reminder(
                id: UUID(uuidString: "00000000-0000-4000-8000-00000000000\(number)")!,
                created: now.addingTimeInterval(-3600), stationKey: candidate.stationKey!, stationName: candidate.stationName,
                title: candidate.title, day: candidate.day, start: candidate.start!, startDate: candidate.startDate!,
                source: candidate.source, program: candidate.program, customTiming: timing, check: check
            )
        }
        let reminders = [
            reminder(todayCandidates[1], number: 1, timing: nil, check: ReminderCheck(date: now, result: .matches)),
            reminder(
                todayCandidates[2], number: 2, timing: ReminderTiming(leadMinutes: 30, intervalMinutes: 10),
                check: ReminderCheck(date: now, result: .timeChanged(from: ClockTime(hour: 20, minute: 0)!))
            ),
            reminder(tomorrowCandidates[0], number: 3, timing: nil, check: ReminderCheck(date: now, result: .missing)),
        ]
        return ReminderFile(settings: ReminderSettings(), reminders: reminders)
    }
}
#endif
