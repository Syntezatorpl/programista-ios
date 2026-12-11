import Foundation

/// Krok 16a: czas polski (`docs/ios/powiadomienia.md`, sekcja 6.3). Most podaje dzień
/// `RRRR-MM-DD` i godzinę `GG:MM` bez strefy, a dostawcy czytają polskie strony — to czas
/// polski. Pakiet liczy z nich bezwzględną chwilę w strefie `Europe/Warsaw` (z czasem letnim),
/// żeby przypomnienie przyszło w prawdziwej chwili emisji także po zmianie strefy telefonu.
///
/// Dwa źródła reguł:
/// - `system` — baza stref systemu (`TimeZone(identifier: "Europe/Warsaw")`), zawsze na iOS;
/// - `builtIn` — reguła wbudowana: czas środkowoeuropejski (UTC+1), letni (UTC+2) od ostatniej
///   niedzieli marca do ostatniej niedzieli października, zmiana o 01:00 UTC (reguła Unii
///   Europejskiej, w Polsce od 1996). Zapas, gdy system nie ma bazy stref (obraz Linuksa
///   w CI), i punkt odniesienia w testach (zgodność z bazą systemu sprawdza test).
///
/// Godziny nieistniejące i powtórzone (zmiana czasu) rozstrzyga pakiet, nie kalendarz
/// systemu, więc wynik jest taki sam na Linuksie i na iOS:
/// - godzina nieistniejąca (np. 02:30 w ostatnią niedzielę marca) — najbliższa istniejąca,
///   czyli chwila zmiany (03:00 czasu letniego);
/// - godzina powtórzona (np. 02:30 w ostatnią niedzielę października) — pierwsze wystąpienie
///   (czas letni), bo wcześniejsze przypomnienie jest bezpieczniejsze niż spóźnione.
public struct PolishTimeZone: Hashable, Sendable {
    public static let identifier = "Europe/Warsaw"

    public enum Rules: Hashable, Sendable {
        case system(TimeZone)
        case builtIn
    }

    public let rules: Rules

    public init(rules: Rules) {
        self.rules = rules
    }

    /// Strefa z bazy systemu, a bez niej reguła wbudowana.
    public init(systemZone: TimeZone?) {
        self.rules = systemZone.map(Rules.system) ?? .builtIn
    }

    /// Domyślna: baza stref systemu, gdy ją ma (iOS zawsze), inaczej reguła wbudowana.
    public static let standard = PolishTimeZone(systemZone: TimeZone(identifier: identifier))
    public static let builtIn = PolishTimeZone(rules: .builtIn)

    public var usesSystemZone: Bool {
        if case .system = rules { return true }
        return false
    }

    /// Przesunięcie względem UTC w sekundach (3600 zimą, 7200 latem).
    public func secondsFromGMT(at date: Date) -> Int {
        switch rules {
        case .system(let zone):
            return zone.secondsFromGMT(for: date)
        case .builtIn:
            return Self.builtInOffset(atUnixSeconds: Self.unixSeconds(date))
        }
    }

    /// Bezwzględna chwila dla dnia i godziny czasu polskiego.
    public func date(day: CalendarDay, time: ClockTime) -> Date {
        let local = day.daysSinceEpoch * 86_400 + time.minutesSinceMidnight * 60
        let offsets = Set([offset(local - 86_400), offset(local + 86_400)])
        let valid = offsets.map { local - $0 }.filter { offset($0) == local - $0 }
        if let earliest = valid.min() {
            return Date(timeIntervalSince1970: TimeInterval(earliest))
        }
        // Godzina nieistniejąca: chwila zmiany czasu między dwiema kandydatkami.
        let candidates = offsets.map { local - $0 }.sorted()
        var low = candidates.first ?? local
        var high = candidates.last ?? local
        let before = offset(low)
        while high - low > 1 {
            let middle = low + (high - low) / 2
            if offset(middle) == before {
                low = middle
            } else {
                high = middle
            }
        }
        return Date(timeIntervalSince1970: TimeInterval(high))
    }

    /// Dzień i godzina czasu polskiego dla chwili (z dokładnością do minuty, w dół).
    public func local(_ date: Date) -> (day: CalendarDay, time: ClockTime) {
        let seconds = Self.unixSeconds(date)
        let local = seconds + offset(seconds)
        let dayNumber = Self.floorDivision(local, 86_400)
        let minutes = (local - dayNumber * 86_400) / 60
        return (CalendarDay(daysSinceEpoch: dayNumber), ClockTime(hour: minutes / 60, minute: minutes % 60)!)
    }

    /// Dzień kalendarzowy czasu polskiego.
    public func day(of date: Date) -> CalendarDay {
        local(date).day
    }

    private func offset(_ unixSeconds: Int) -> Int {
        secondsFromGMT(at: Date(timeIntervalSince1970: TimeInterval(unixSeconds)))
    }

    // MARK: reguła wbudowana

    /// Przesunięcie według reguły Unii Europejskiej dla Polski.
    static func builtInOffset(atUnixSeconds seconds: Int) -> Int {
        let year = CalendarDay(daysSinceEpoch: floorDivision(seconds, 86_400)).year
        let summerStart = lastSundayTransition(year: year, month: 3)
        let summerEnd = lastSundayTransition(year: year, month: 10)
        return seconds >= summerStart && seconds < summerEnd ? 7200 : 3600
    }

    /// Ostatnia niedziela miesiąca (marzec, październik — oba mają 31 dni), 01:00 UTC.
    static func lastSundayTransition(year: Int, month: Int) -> Int {
        let last = CalendarDay(year: year, month: month, day: 31)!
        let sunday = last.adding(days: -(last.weekday.rawValue % 7))
        return sunday.daysSinceEpoch * 86_400 + 3600
    }

    static func unixSeconds(_ date: Date) -> Int {
        Int(date.timeIntervalSince1970.rounded(.down))
    }

    static func floorDivision(_ value: Int, _ divisor: Int) -> Int {
        value >= 0 ? value / divisor : -((-value + divisor - 1) / divisor)
    }
}

/// Dzień emisji po północy (sekcja 6.4). Teleman podaje ramówkę jako „dzień telewizyjny”:
/// wszystkie pozycje strony mają `day` żądanego dnia, a strona sięga za północ (sprawdzone
/// 2026-12-09: TVP 1 od 01:35 do 23:05 i dalej 00:10–04:40 następnego dnia). W liście
/// w kolejności dostawcy dzień przesuwa się o jeden, gdy godzina rozpoczęcia spada względem
/// poprzedniej pozycji o więcej niż 6 godzin (23:05 → 00:10); drobne nieporządki dostawcy
/// (04:50 → 04:40) dnia nie przesuwają. Pozycja z innym `day` niż poprzednia (dostawca sam
/// podał dzień) zaczyna liczenie od nowa.
public enum BroadcastDayResolver {
    /// Spadek godziny (w minutach), od którego dzień przesuwa się o jeden: więcej niż 6 godzin.
    public static let dayChangeDropMinutes = 6 * 60

    /// Dzień kalendarzowy każdej pozycji listy w kolejności dostawcy.
    public static func calendarDays(for items: [ScheduleItem]) -> [CalendarDay] {
        calendarDays(days: items.map(\.day), starts: items.map(\.start))
    }

    /// To samo dla par dzień ramówki i godzina (pozycja bez godziny dzieli dzień poprzedniej).
    public static func calendarDays(days: [CalendarDay], starts: [ClockTime?]) -> [CalendarDay] {
        var result: [CalendarDay] = []
        result.reserveCapacity(days.count)
        var shift = 0
        var previousStart: Int?
        var previousDay: CalendarDay?
        for (day, start) in zip(days, starts) {
            if day != previousDay {
                shift = 0
                previousStart = nil
                previousDay = day
            }
            if let start {
                let minutes = start.minutesSinceMidnight
                if let previousStart, previousStart - minutes > dayChangeDropMinutes {
                    shift += 1
                }
                previousStart = minutes
            }
            result.append(day.adding(days: shift))
        }
        return result
    }
}

/// „Teraz w TV” (`now_tv`) nie ma dnia (sekcja 6.4): program z sekcji „Za chwilę” zaczyna się
/// w ciągu dwóch godzin, więc chwila rozpoczęcia to najbliższe wystąpienie `GG:MM` czasu
/// polskiego od „teraz − 5 minut”.
public enum NowTvBroadcast {
    public static let lookBack: TimeInterval = 5 * 60

    public static func start(of time: ClockTime, now: Date, zone: PolishTimeZone) -> (day: CalendarDay, date: Date) {
        let reference = now.addingTimeInterval(-lookBack)
        let today = zone.day(of: reference)
        let candidate = zone.date(day: today, time: time)
        if candidate >= reference {
            return (today, candidate)
        }
        let tomorrow = today.adding(days: 1)
        return (tomorrow, zone.date(day: tomorrow, time: time))
    }
}

/// Zapis chwil w pliku przypomnień: ISO 8601 z przesunięciem czasu polskiego,
/// np. `2026-12-10T19:30:00+01:00` (sekcja 7). Odczyt przyjmuje też `Z`.
/// Własna implementacja (bez formatterów), żeby wynik był identyczny na Linuksie i na iOS.
public enum ReminderDateFormat {
    public static func string(_ date: Date, zone: PolishTimeZone = .standard) -> String {
        let seconds = PolishTimeZone.unixSeconds(date)
        let offset = zone.secondsFromGMT(at: date)
        let local = seconds + offset
        let dayNumber = PolishTimeZone.floorDivision(local, 86_400)
        let secondOfDay = local - dayNumber * 86_400
        let day = CalendarDay(daysSinceEpoch: dayNumber)
        let sign = offset < 0 ? "-" : "+"
        let offsetMinutes = abs(offset) / 60
        return day.iso + "T" + pad(secondOfDay / 3600) + ":" + pad(secondOfDay % 3600 / 60) + ":" + pad(secondOfDay % 60)
            + sign + pad(offsetMinutes / 60) + ":" + pad(offsetMinutes % 60)
    }

    public static func date(from text: String) -> Date? {
        let characters = Array(text)
        guard characters.count >= 20, characters[10] == "T",
              let day = CalendarDay(iso: String(characters[0..<10])),
              characters[13] == ":", characters[16] == ":",
              let hour = Int(String(characters[11..<13])), let minute = Int(String(characters[14..<16])),
              let second = Int(String(characters[17..<19])),
              (0...23).contains(hour), (0...59).contains(minute), (0...60).contains(second)
        else {
            return nil
        }
        let zonePart = String(characters[19...])
        var offset = 0
        if zonePart == "Z" {
            offset = 0
        } else {
            let zoneCharacters = Array(zonePart)
            guard zoneCharacters.count == 6, zoneCharacters[0] == "+" || zoneCharacters[0] == "-", zoneCharacters[3] == ":",
                  let offsetHours = Int(String(zoneCharacters[1..<3])), let offsetMinutes = Int(String(zoneCharacters[4..<6]))
            else {
                return nil
            }
            offset = (offsetHours * 60 + offsetMinutes) * 60 * (zoneCharacters[0] == "-" ? -1 : 1)
        }
        let local = day.daysSinceEpoch * 86_400 + hour * 3600 + minute * 60 + second
        return Date(timeIntervalSince1970: TimeInterval(local - offset))
    }

    private static func pad(_ value: Int) -> String {
        value < 10 ? "0\(value)" : String(value)
    }
}
