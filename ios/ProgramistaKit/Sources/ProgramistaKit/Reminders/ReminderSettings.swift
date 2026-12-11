import Foundation

/// Krok 16a: czas przypomnienia jednego programu — wyprzedzenie i odstęp
/// (`docs/ios/powiadomienia.md`, sekcja 5.3). `intervalMinutes == nil` — bez odstępów.
public struct ReminderTiming: Hashable, Sendable {
    /// Minuty przed rozpoczęciem programu (0 — w chwili rozpoczęcia).
    public var leadMinutes: Int
    /// Odstęp kolejnych powiadomień; `nil` — jedno powiadomienie.
    public var intervalMinutes: Int?

    public init(leadMinutes: Int, intervalMinutes: Int? = nil) {
        self.leadMinutes = max(0, leadMinutes)
        // Odstępy działają tylko przed emisją (sekcja 5.3: przełącznik wyłączony przy zerze).
        if let intervalMinutes, intervalMinutes > 0, self.leadMinutes > 0 {
            self.intervalMinutes = intervalMinutes
        } else {
            self.intervalMinutes = nil
        }
    }
}

/// Skala suwaka „Przypomnij przed emisją” i lista odstępów (sekcje 5.2 i 5.3).
public enum ReminderScale {
    /// 13 pozycji (decyzja właściciela 3, 2026-12-10): w chwili rozpoczęcia, 5, 10, 15, 30, 45 minut,
    /// godzinę, półtorej godziny, 2, 3, 6, 12 godzin, dzień. Jeden ruch palcem — jedna pozycja.
    public static let leadMinutes: [Int] = [0, 5, 10, 15, 30, 45, 60, 90, 120, 180, 360, 720, 1440]
    /// Domyślnie 15 minut (pozycja 3).
    public static let defaultLeadMinutes = 15
    /// Wartości wyboru „Odstęp” (decyzja właściciela 4, 2026-12-10): 2, 5, 10, 15, 30 minut, godzinę.
    public static let intervalMinutes: [Int] = [2, 5, 10, 15, 30, 60]
    /// Domyślnie 5 minut.
    public static let defaultIntervalMinutes = 5

    /// Najwyższy indeks suwaka (`Slider(value:in: 0...12, step: 1)`).
    public static var maximumLeadIndex: Int { leadMinutes.count - 1 }

    /// Indeks pozycji suwaka dla wyprzedzenia — najbliższa pozycja skali (przy remisie niższa).
    public static func leadIndex(for minutes: Int) -> Int {
        nearestIndex(in: leadMinutes, to: minutes)
    }

    /// Wyprzedzenie dla indeksu suwaka (indeks spoza skali jest przycinany).
    public static func leadMinutes(atIndex index: Int) -> Int {
        leadMinutes[min(max(0, index), maximumLeadIndex)]
    }

    /// Najbliższa wartość z listy odstępów.
    public static func normalizedInterval(_ minutes: Int) -> Int {
        intervalMinutes[nearestIndex(in: intervalMinutes, to: minutes)]
    }

    /// Najbliższa wartość skali suwaka.
    public static func normalizedLead(_ minutes: Int) -> Int {
        leadMinutes[leadIndex(for: minutes)]
    }

    static func nearestIndex(in values: [Int], to target: Int) -> Int {
        var best = 0
        for (index, value) in values.enumerated() where abs(value - target) < abs(values[best] - target) {
            best = index
        }
        return best
    }
}

/// Ustawienia domyślne przypomnień — ekran „Ustawienia powiadomień” (sekcje 5 i 7).
/// W pliku `przypomnienia.json` pod kluczem `ustawienia`.
public struct ReminderSettings: Hashable, Sendable, Codable {
    /// Wyprzedzenie z suwaka (wartość ze skali).
    public var leadMinutes: Int
    /// Przełącznik „Przypominaj w odstępach co”.
    public var repeats: Bool
    /// Wybrany odstęp (pamiętany także przy wyłączonym przełączniku).
    public var intervalMinutes: Int
    /// Czy pokazano już okno „Powiadomienia są wyłączone” (sekcja 6.1 — tylko za pierwszym razem).
    public var deniedAlertShown: Bool

    public init(
        leadMinutes: Int = ReminderScale.defaultLeadMinutes,
        repeats: Bool = false,
        intervalMinutes: Int = ReminderScale.defaultIntervalMinutes,
        deniedAlertShown: Bool = false
    ) {
        self.leadMinutes = ReminderScale.normalizedLead(leadMinutes)
        self.repeats = repeats
        self.intervalMinutes = ReminderScale.normalizedInterval(intervalMinutes)
        self.deniedAlertShown = deniedAlertShown
    }

    /// Czas domyślny dla przypomnień bez własnego czasu.
    public var defaultTiming: ReminderTiming {
        ReminderTiming(leadMinutes: leadMinutes, intervalMinutes: repeats ? intervalMinutes : nil)
    }

    /// Indeks suwaka.
    public var leadIndex: Int { ReminderScale.leadIndex(for: leadMinutes) }

    enum CodingKeys: String, CodingKey {
        case leadMinutes = "wyprzedzenie_min"
        case repeats = "odstepy"
        case intervalMinutes = "odstep_min"
        case deniedAlertShown = "zapytano_o_zgode"
    }

    /// Brakujące pola przyjmują wartości domyślne, wartości spoza skali — najbliższą pozycję.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            leadMinutes: try container.decodeIfPresent(Int.self, forKey: .leadMinutes) ?? ReminderScale.defaultLeadMinutes,
            repeats: try container.decodeIfPresent(Bool.self, forKey: .repeats) ?? false,
            intervalMinutes: try container.decodeIfPresent(Int.self, forKey: .intervalMinutes) ?? ReminderScale.defaultIntervalMinutes,
            deniedAlertShown: try container.decodeIfPresent(Bool.self, forKey: .deniedAlertShown) ?? false
        )
    }
}

/// Seria powiadomień jednego przypomnienia (sekcja 5.3). S — początek programu,
/// L — wyprzedzenie, I — odstęp:
/// 1. bez odstępów: jedno w chwili S − L;
/// 2. z odstępami: S − L, S − L + I, S − L + 2·I… dopóki chwila nie jest późniejsza niż S;
/// 3. najwyżej 10 na program — przy dłuższej siatce zostaje pierwsze i 9 ostatnich;
/// 4. chwile w przeszłości są pomijane; gdy nie zostaje żadna — jedno w chwili S.
public enum ReminderSeries {
    public static let maximumCount = 10
    /// Zapas przy pomijaniu przeszłości (sekcja 6.2, punkt 1: „teraz + 30 s”).
    public static let pastMargin: TimeInterval = 30

    /// Minuty przed rozpoczęciem, od pierwszego powiadomienia do ostatniego (po limicie 10).
    public static func offsets(_ timing: ReminderTiming) -> [Int] {
        let lead = max(0, timing.leadMinutes)
        guard let interval = timing.intervalMinutes, interval > 0, lead > 0 else {
            return [lead]
        }
        var grid: [Int] = []
        var offset = lead
        while offset >= 0 {
            grid.append(offset)
            offset -= interval
        }
        guard grid.count > maximumCount else { return grid }
        return [grid[0]] + grid.suffix(maximumCount - 1)
    }

    /// Jedno powiadomienie serii.
    public struct Entry: Hashable, Sendable {
        /// Numer w serii od 1 (część identyfikatora `przyp.<uuid>.<numer>`). Stały w czasie:
        /// pomijanie przeszłości nie przenumerowuje pozostałych.
        public let number: Int
        public let fireDate: Date
        /// Minuty od powiadomienia do rozpoczęcia (do treści „rozpocznie się za…”).
        public let minutesBefore: Int
    }

    /// Seria od „teraz”: chwile wcześniejsze niż `now + margin` odpadają; gdy nie zostaje nic,
    /// a program jeszcze się nie zaczął, zostaje jedno powiadomienie w chwili rozpoczęcia.
    public static func entries(start: Date, timing: ReminderTiming, now: Date, margin: TimeInterval = pastMargin) -> [Entry] {
        let threshold = now.addingTimeInterval(margin)
        let offsets = offsets(timing)
        var result: [Entry] = []
        for (index, offset) in offsets.enumerated() {
            let date = start.addingTimeInterval(TimeInterval(-offset * 60))
            if date >= threshold {
                result.append(Entry(number: index + 1, fireDate: date, minutesBefore: offset))
            }
        }
        if result.isEmpty, start >= threshold {
            result.append(Entry(number: offsets.count + 1, fireDate: start, minutesBefore: 0))
        }
        return result
    }

    /// Czy czas z suwaka już minął (pierwsze powiadomienie serii wypadłoby w przeszłości).
    public static func leadHasPassed(start: Date, timing: ReminderTiming, now: Date, margin: TimeInterval = pastMargin) -> Bool {
        let first = start.addingTimeInterval(TimeInterval(-max(0, timing.leadMinutes) * 60))
        return first < now.addingTimeInterval(margin)
    }
}
