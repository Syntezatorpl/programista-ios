import Foundation

/// Dzień kalendarzowy bez strefy czasowej, w JSON jako tekst `RRRR-MM-DD`
/// (kontrakt mostu, „Zasady ogólne”). Dzień tygodnia i odstępy między dniami liczone
/// arytmetyką kalendarza gregoriańskiego, bez `Calendar` i `DateFormatter`, więc wynik
/// jest identyczny na Linuksie i na iOS niezależnie od ustawień systemu.
public struct CalendarDay: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init?(year: Int, month: Int, day: Int) {
        guard (1...12).contains(month), day >= 1, day <= Self.numberOfDays(year: year, month: month) else {
            return nil
        }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Odczyt tekstu `RRRR-MM-DD` (dokładnie taki format zwraca most).
    public init?(iso text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else {
            return nil
        }
        self.init(year: year, month: month, day: day)
    }

    /// Dzień o podanym numerze, licząc od 1970-01-01 (dzień 0).
    public init(daysSinceEpoch: Int) {
        // Howard Hinnant, „chrono-Compatible Low-Level Date Algorithms”: civil_from_days.
        let z = daysSinceEpoch + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let day = doy - (153 * mp + 2) / 5 + 1
        let month = mp < 10 ? mp + 3 : mp - 9
        self.year = yoe + era * 400 + (month <= 2 ? 1 : 0)
        self.month = month
        self.day = day
    }

    /// Numer dnia licząc od 1970-01-01.
    public var daysSinceEpoch: Int {
        // Howard Hinnant: days_from_civil.
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    public var iso: String {
        Self.pad(year, 4) + "-" + Self.pad(month, 2) + "-" + Self.pad(day, 2)
    }

    public var description: String { iso }

    public var weekday: Weekday {
        // 1970-01-01 to czwartek (4 w numeracji ISO, od poniedziałku = 1).
        let index = ((daysSinceEpoch % 7) + 7 + 3) % 7
        return Weekday(rawValue: index + 1)!
    }

    public func adding(days: Int) -> CalendarDay {
        CalendarDay(daysSinceEpoch: daysSinceEpoch + days)
    }

    /// Liczba dni od tego dnia do innego (dodatnia, gdy `other` jest później).
    public func days(until other: CalendarDay) -> Int {
        other.daysSinceEpoch - daysSinceEpoch
    }

    public static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    static func numberOfDays(year: Int, month: Int) -> Int {
        switch month {
        case 2: return isLeapYear(year) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let value = CalendarDay(iso: text) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Data „\(text)” nie ma formatu RRRR-MM-DD."
            )
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(iso)
    }

    fileprivate static func pad(_ value: Int, _ width: Int) -> String {
        let text = String(abs(value))
        let padded = String(repeating: "0", count: max(0, width - text.count)) + text
        return value < 0 ? "-" + padded : padded
    }
}

/// Dzień tygodnia w numeracji ISO 8601 (poniedziałek = 1).
public enum Weekday: Int, Sendable, CaseIterable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday
}

/// Godzina w JSON jako tekst `GG:MM` (zegar 24-godzinny, bez sekund).
public struct ClockTime: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int

    public init?(hour: Int, minute: Int) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// Odczyt `GG:MM` (dopuszcza też jednocyfrową godzinę, np. `9:05`).
    public init?(text: String) {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...2).contains(parts[0].count), parts[1].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }),
              let hour = Int(parts[0]), let minute = Int(parts[1])
        else {
            return nil
        }
        self.init(hour: hour, minute: minute)
    }

    /// `GG:MM`, np. `09:05`.
    public var text: String {
        CalendarDay.pad(hour, 2) + ":" + CalendarDay.pad(minute, 2)
    }

    public var description: String { text }

    public var minutesSinceMidnight: Int { hour * 60 + minute }

    public static func < (lhs: ClockTime, rhs: ClockTime) -> Bool {
        lhs.minutesSinceMidnight < rhs.minutesSinceMidnight
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let value = ClockTime(text: text) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Godzina „\(text)” nie ma formatu GG:MM."
            )
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}

/// Źródło daty „dziś” dla etykiet dni. Most zwraca własne `today` w odpowiedziach,
/// które od niego zależą — wtedy modele widoków używają tej daty, a zegar służy
/// tylko tam, gdzie odpowiedź jej nie ma.
public protocol DayClock: Sendable {
    func today() -> CalendarDay
}

/// Stały dzień: testy i atrapa testów interfejsu.
public struct FixedDayClock: DayClock {
    public var day: CalendarDay

    public init(_ day: CalendarDay) {
        self.day = day
    }

    public func today() -> CalendarDay { day }
}

/// Dzień z zegara systemowego w podanym kalendarzu (strefa czasowa kalendarza).
public struct SystemDayClock: DayClock {
    public var calendar: Calendar
    public var now: @Sendable () -> Date

    public init(calendar: Calendar = SystemDayClock.defaultCalendar, now: @escaping @Sendable () -> Date = { Date() }) {
        self.calendar = calendar
        self.now = now
    }

    public static var defaultCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar
    }

    public func today() -> CalendarDay {
        let components = calendar.dateComponents([.year, .month, .day], from: now())
        if let year = components.year, let month = components.month, let day = components.day,
           let value = CalendarDay(year: year, month: month, day: day) {
            return value
        }
        return CalendarDay(daysSinceEpoch: Int((now().timeIntervalSince1970 / 86_400).rounded(.down)))
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool {
        guard let ascii = asciiValue else { return false }
        return ascii >= 48 && ascii <= 57
    }
}
