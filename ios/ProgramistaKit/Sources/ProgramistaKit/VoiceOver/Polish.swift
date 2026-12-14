import Foundation

/// Rzeczownik z formami do odmiany po liczebniku.
///
/// Polski ma trzy formy po liczebniku: 1 program, 2–4 programy (także 22–24, 32–34…,
/// ale nie 12–14), 5 i więcej programów (także 0, 11–19, 21, 25…). Po czasowniku
/// („Wczytano …”) rzeczowniki żeńskie mają w liczbie pojedynczej biernik:
/// „Wczytano 1 stację”, a mianownik „1 stacja” służy do etykiet.
public struct CountedNoun: Hashable, Sendable {
    /// Mianownik liczby pojedynczej: „1 stacja”.
    public let one: String
    /// Biernik liczby pojedynczej: „Wczytano 1 stację”.
    public let oneAccusative: String
    /// 2–4, 22–24…: „2 stacje”.
    public let few: String
    /// 0, 5–21, 25…: „5 stacji”.
    public let many: String

    public init(one: String, oneAccusative: String? = nil, few: String, many: String) {
        self.one = one
        self.oneAccusative = oneAccusative ?? one
        self.few = few
        self.many = many
    }

    public static let program = CountedNoun(one: "program", few: "programy", many: "programów")
    public static let station = CountedNoun(one: "stacja", oneAccusative: "stację", few: "stacje", many: "stacji")
    public static let day = CountedNoun(one: "dzień", few: "dni", many: "dni")
    public static let result = CountedNoun(one: "wynik", few: "wyniki", many: "wyników")
    public static let category = CountedNoun(one: "kategoria", oneAccusative: "kategorię", few: "kategorie", many: "kategorii")
    public static let year = CountedNoun(one: "rok", few: "lata", many: "lat")
    public static let month = CountedNoun(one: "miesiąc", few: "miesiące", many: "miesięcy")
    /// Tylko w mianowniku (etykiety): „2 dostawcy”, „5 dostawców”.
    public static let provider = CountedNoun(one: "dostawca", few: "dostawcy", many: "dostawców")
    public static let file = CountedNoun(one: "plik", few: "pliki", many: "plików")
    /// „1 wiersz”, „2 wiersze”, „5 wierszy” (podgląd logu).
    public static let line = CountedNoun(one: "wiersz", few: "wiersze", many: "wierszy")
    /// Czas przypomnień.
    static let minute = CountedNoun(one: "minuta", oneAccusative: "minutę", few: "minuty", many: "minut")
    static let hour = CountedNoun(one: "godzina", oneAccusative: "godzinę", few: "godziny", many: "godzin")
}

/// Odmiana po liczebniku.
public enum PolishPlural {
    public enum Category: Sendable, Hashable {
        case one, few, many
    }

    public static func category(for count: Int) -> Category {
        let value = abs(count)
        if value == 1 {
            return .one
        }
        let lastDigit = value % 10
        let lastTwo = value % 100
        if (2...4).contains(lastDigit), !(12...14).contains(lastTwo) {
            return .few
        }
        return .many
    }

    /// Liczba z rzeczownikiem w mianowniku: „1 stacja”, „2 stacje”, „5 stacji”.
    public static func nominative(_ count: Int, _ noun: CountedNoun) -> String {
        "\(count) \(form(count, noun, accusative: false))"
    }

    /// Liczba z rzeczownikiem po czasowniku: „1 stację”, „2 stacje”, „5 stacji”.
    public static func accusative(_ count: Int, _ noun: CountedNoun) -> String {
        "\(count) \(form(count, noun, accusative: true))"
    }

    public static func form(_ count: Int, _ noun: CountedNoun, accusative: Bool) -> String {
        switch category(for: count) {
        case .one: return accusative ? noun.oneAccusative : noun.one
        case .few: return noun.few
        case .many: return noun.many
        }
    }
}

/// Polskie nazwy dni i miesięcy z własnych tabel — niezależne od ustawień systemu,
/// więc identyczne na Linuksie i na iOS.
public enum PolishNames {
    public static func weekday(_ weekday: Weekday) -> String {
        switch weekday {
        case .monday: return "poniedziałek"
        case .tuesday: return "wtorek"
        case .wednesday: return "środa"
        case .thursday: return "czwartek"
        case .friday: return "piątek"
        case .saturday: return "sobota"
        case .sunday: return "niedziela"
        }
    }

    /// Dopełniacz: „7 grudnia”.
    public static let monthsGenitive = [
        "stycznia", "lutego", "marca", "kwietnia", "maja", "czerwca",
        "lipca", "sierpnia", "września", "października", "listopada", "grudnia",
    ]

    /// Mianownik wielką literą, jak `archive_years.months` mostu: „Styczeń”.
    public static let monthsNominative = [
        "Styczeń", "Luty", "Marzec", "Kwiecień", "Maj", "Czerwiec",
        "Lipiec", "Sierpień", "Wrzesień", "Październik", "Listopad", "Grudzień",
    ]

    public static func monthGenitive(_ month: Int) -> String {
        (1...12).contains(month) ? monthsGenitive[month - 1] : String(month)
    }

    public static func monthNominative(_ month: Int) -> String {
        (1...12).contains(month) ? monthsNominative[month - 1] : String(month)
    }

    /// Pierwsza litera mała (np. nazwa miesiąca w środku zdania).
    public static func lowercasingFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.lowercased() + text.dropFirst()
    }

    /// Pierwsza litera wielka (początek zdania).
    static func uppercasingFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}

/// Polskie etykiety dni, np. „Dziś, poniedziałek, 7 grudnia” (PLAN.md, sekcja 5).
public enum DayLabels {
    /// - „Dziś, poniedziałek, 7 grudnia”, „Jutro, wtorek, 8 grudnia”, „Wczoraj, niedziela, 6 grudnia”;
    /// - dalej sam dzień tygodnia i data: „środa, 9 grudnia”;
    /// - z rokiem, gdy różni się od roku „dziś”: „środa, 1 marca 1995”.
    public static func label(for day: CalendarDay, today: CalendarDay) -> String {
        var text = "\(PolishNames.weekday(day.weekday)), \(day.day) \(PolishNames.monthGenitive(day.month))"
        if day.year != today.year {
            text += " \(day.year)"
        }
        switch today.days(until: day) {
        case 0: return "Dziś, " + text
        case 1: return "Jutro, " + text
        case -1: return "Wczoraj, " + text
        default: return text
        }
    }

    /// Ta sama etykieta wewnątrz zdania („Ładowanie stacji: dziś, wtorek, 8 grudnia…”).
    public static func inlineLabel(for day: CalendarDay, today: CalendarDay) -> String {
        PolishNames.lowercasingFirst(label(for: day, today: today))
    }
}
