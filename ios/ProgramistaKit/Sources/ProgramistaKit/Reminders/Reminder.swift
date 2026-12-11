import Foundation

/// Krok 16a: klucz stacji przypomnienia (`docs/ios/powiadomienia.md`, sekcja 6.5): rodzaj
/// (`tv`, `radio`, `tv_accessibility`), `provider_id` i `source_id`. W Ulubionych — stacja
/// z pola `favorite` (ta sama co w zakładce Telewizja albo Radio), w „Teraz w TV” i widoku
/// kategorii — stacja Teleman rodzaju `tv`, w wyszukiwaniu — rodzaj z pola `kind` pozycji.
public struct ReminderStationKey: Hashable, Sendable, Codable {
    public var kind: ScheduleKind
    public var providerId: String
    public var sourceId: String

    public init(kind: ScheduleKind, providerId: String, sourceId: String) {
        self.kind = kind
        self.providerId = providerId
        self.sourceId = sourceId
    }

    /// Stacja do zapytań mostu (`get_schedule`, `category_schedule` potrzebują tylko
    /// `provider_id`, `id` i `name`).
    public func station(name: String) -> Station {
        Station(providerId: providerId, sourceId: sourceId, name: name)
    }

    enum CodingKeys: String, CodingKey {
        case kind = "rodzaj"
        case providerId = "provider_id"
        case sourceId = "source_id"
    }
}

/// Skąd pochodzi pozycja przypomnienia — decyduje o metodzie szczegółów (jak
/// `ProgramDetailsModel.Source`) i o zapytaniu przy uzgadnianiu z ramówką (sekcja 6.6).
/// W pliku: `{"typ": "schedule", "rodzaj": "tv"}`, `{"typ": "category", "category_id": "sport"}`,
/// `{"typ": "search"}`, `{"typ": "now_tv"}`.
public enum ReminderSource: Hashable, Sendable, Codable {
    /// `get_schedule` zakładki (`tv`, `tv_accessibility`, `radio`, `favorites`).
    case schedule(kind: ScheduleKind)
    /// `category_schedule` widoku „wg kategorii”; także wycinek transmisji na żywo przy kanale
    /// sportowym (krok 18 — szczegóły przez `category_details`, kategoria `sport`).
    case category(categoryId: String)
    /// `search_schedule` — wyniki wyszukiwania.
    case search
    /// `now_tv` — sekcja „Za chwilę”.
    case nowTv

    /// Kategoria kanałów sportowych (kontrakt: „Sportowe” ma zawsze `sport`).
    public static let liveSportCategoryId = "sport"

    enum CodingKeys: String, CodingKey {
        case type = "typ"
        case kind = "rodzaj"
        case categoryId = "category_id"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "schedule":
            self = .schedule(kind: try container.decode(ScheduleKind.self, forKey: .kind))
        case "category":
            self = .category(categoryId: try container.decode(String.self, forKey: .categoryId))
        case "search":
            self = .search
        case "now_tv":
            self = .nowTv
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: container, debugDescription: "Nieznane źródło „\(type)”.")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .schedule(let kind):
            try container.encode("schedule", forKey: .type)
            try container.encode(kind, forKey: .kind)
        case .category(let categoryId):
            try container.encode("category", forKey: .type)
            try container.encode(categoryId, forKey: .categoryId)
        case .search:
            try container.encode("search", forKey: .type)
        case .nowTv:
            try container.encode("now_tv", forKey: .type)
        }
    }
}

/// Pozycja z mostu dokładnie w postaci, w jakiej przyszła (kontrakt: „Swift odsyła pozycję
/// dokładnie taką, jaką dostał”), żeby szczegóły otwierane z powiadomienia działały tak samo
/// jak z listy.
public enum ReminderProgram: Hashable, Sendable {
    case schedule(ScheduleItem)
    case nowTv(NowTvItem)

    public var title: String {
        switch self {
        case .schedule(let item): return item.title
        case .nowTv(let item): return item.title
        }
    }

    public var start: ClockTime? {
        switch self {
        case .schedule(let item): return item.start
        case .nowTv(let item): return item.start
        }
    }

    public var end: ClockTime? {
        switch self {
        case .schedule(let item): return item.end
        case .nowTv(let item): return item.end
        }
    }

    public var station: Station {
        switch self {
        case .schedule(let item): return item.source
        case .nowTv(let item): return item.source
        }
    }

    /// Tytuł do pokazania (jak w wierszu): bez skrajnych białych znaków, pusty — „bez tytułu”.
    public var displayTitle: String {
        VoiceOverLabels.displayTitle(title)
    }
}

/// Wynik ostatniego uzgodnienia z ramówką (sekcja 6.6) — adnotacja na liście przypomnień.
public struct ReminderCheck: Hashable, Sendable, Codable {
    public enum Result: Hashable, Sendable {
        /// Program jest w ramówce o tej samej godzinie.
        case matches
        /// Godzina poprawiona automatycznie; adnotacja „godzina zmieniona z 19:25”.
        case timeChanged(from: ClockTime)
        /// O tej godzinie jest teraz inny program; adnotacja „w ramówce jest teraz: <tytuł>”.
        case otherTitle(String)
        /// „nie ma w aktualnej ramówce”.
        case missing
        /// Ustawione z wyników wyszukiwania bez odpowiedzi ramówki; „nie sprawdzono w ramówce”.
        case unverified
    }

    /// Kiedy sprawdzono (dla `unverified` — kiedy próbowano).
    public var date: Date
    public var result: Result

    public init(date: Date, result: Result) {
        self.date = date
        self.result = result
    }

    /// Adnotacja do wiersza listy przypomnień albo brak.
    public var annotation: String? {
        switch result {
        case .matches: return nil
        case .timeChanged(let from): return ReminderText.annotationTimeChanged(from: from)
        case .otherTitle(let title): return ReminderText.annotationOtherTitle(title)
        case .missing: return ReminderText.annotationMissing
        case .unverified: return ReminderText.annotationUnverified
        }
    }

    enum CodingKeys: String, CodingKey {
        case date = "kiedy"
        case result = "wynik"
        case previousStart = "poprzednia_godzina"
        case title = "tytul"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try ReminderCoding.decodeDate(container, .date)
        switch try container.decode(String.self, forKey: .result) {
        case "zgodne": result = .matches
        case "zmieniona_godzina": result = .timeChanged(from: try container.decode(ClockTime.self, forKey: .previousStart))
        case "inny_tytul": result = .otherTitle(try container.decode(String.self, forKey: .title))
        case "brak_w_ramowce": result = .missing
        case "nie_sprawdzono": result = .unverified
        default: result = .unverified
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ReminderDateFormat.string(date), forKey: .date)
        switch result {
        case .matches:
            try container.encode("zgodne", forKey: .result)
        case .timeChanged(let from):
            try container.encode("zmieniona_godzina", forKey: .result)
            try container.encode(from, forKey: .previousStart)
        case .otherTitle(let title):
            try container.encode("inny_tytul", forKey: .result)
            try container.encode(title, forKey: .title)
        case .missing:
            try container.encode("brak_w_ramowce", forKey: .result)
        case .unverified:
            try container.encode("nie_sprawdzono", forKey: .result)
        }
    }
}

/// Klucz programu (sekcja 6.5): klucz stacji, bezwzględna chwila rozpoczęcia i tytuł
/// znormalizowany. Ten sam program z różnych ekranów daje ten sam klucz.
public struct ReminderProgramKey: Hashable, Sendable {
    public var station: ReminderStationKey
    public var start: Date
    public var title: String

    public init(station: ReminderStationKey, start: Date, title: String) {
        self.station = station
        self.start = start
        self.title = ReminderNormalization.title(title)
    }

    /// Klucz luźny: nazwa stacji bez prefiksów i dopisków, chwila, tytuł — ten sam program
    /// u różnych dostawców (np. TVP 1 z Telewizji i z udogodnień).
    public static func looseKey(stationName: String, start: Date, title: String) -> String {
        "\(ReminderNormalization.stationName(stationName))|\(Int(start.timeIntervalSince1970))|\(ReminderNormalization.title(title))"
    }
}

/// Normalizacja tytułów i nazw stacji do porównań (sekcja 6.5).
public enum ReminderNormalization {
    /// Małe litery, zwinięte białe znaki, bez kropek na końcu.
    public static func title(_ text: String) -> String {
        var collapsed = text.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        while collapsed.hasSuffix(".") {
            collapsed.removeLast()
            collapsed = collapsed.trimmingCharacters(in: .whitespaces)
        }
        return collapsed
    }

    /// Prefiksy Ulubionych.
    static let favoritePrefixes = ["TV: ", "Radio: "]

    /// Nazwa stacji bez prefiksu „TV: ”/„Radio: ” i dopisku typu z wyszukiwania
    /// („TVP 1 (Telewizja)”), małymi literami.
    public static func stationName(_ name: String) -> String {
        title(displayStationName(name))
    }

    /// Nazwa do pokazania: bez prefiksu Ulubionych i bez dopisku typu z wyszukiwania.
    public static func displayStationName(_ name: String) -> String {
        var text = name.trimmingCharacters(in: .whitespaces)
        for prefix in favoritePrefixes where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
        }
        for kind in ContentKind.all {
            let suffix = " (\(UIText.contentKindLabel(kind)))"
            if text.hasSuffix(suffix) {
                text = String(text.dropLast(suffix.count))
            }
        }
        return text
    }
}

/// Przypomnienie o jednej emisji jednego programu (sekcje 1 i 7).
public struct Reminder: Hashable, Sendable, Identifiable {
    /// Rdzeń identyfikatorów powiadomień (`przyp.<uuid>.<numer>`).
    public let id: UUID
    public var created: Date
    public var stationKey: ReminderStationKey
    /// Nazwa stacji do pokazania (bez prefiksu Ulubionych i dopisku typu).
    public var stationName: String
    /// Tytuł z mostu.
    public var title: String
    /// Dzień ramówki z mostu (dzień listy, z której przyszła pozycja — do uzgadniania).
    public var day: CalendarDay
    /// Godzina rozpoczęcia z mostu (czas polski).
    public var start: ClockTime
    /// Bezwzględna chwila rozpoczęcia (po regułach 6.3 i 6.4).
    public var startDate: Date
    public var source: ReminderSource
    public var program: ReminderProgram
    /// Własny czas (arkusz „Przypomnienie”); `nil` — czas domyślny z ustawień (sekcja 5.4).
    public var customTiming: ReminderTiming?
    /// Ostatnie uzgodnienie z ramówką.
    public var check: ReminderCheck?

    public init(
        id: UUID = UUID(), created: Date, stationKey: ReminderStationKey, stationName: String,
        title: String, day: CalendarDay, start: ClockTime, startDate: Date,
        source: ReminderSource, program: ReminderProgram,
        customTiming: ReminderTiming? = nil, check: ReminderCheck? = nil
    ) {
        self.id = id
        self.created = created
        self.stationKey = stationKey
        self.stationName = stationName
        self.title = title
        self.day = day
        self.start = start
        self.startDate = startDate
        self.source = source
        self.program = program
        self.customTiming = customTiming
        self.check = check
    }

    /// Czas obowiązujący: własny albo domyślny z ustawień.
    public func timing(_ settings: ReminderSettings) -> ReminderTiming {
        customTiming ?? settings.defaultTiming
    }

    public var usesDefaultTiming: Bool { customTiming == nil }

    public var displayTitle: String { VoiceOverLabels.displayTitle(title) }

    public var programKey: ReminderProgramKey {
        ReminderProgramKey(station: stationKey, start: startDate, title: title)
    }

    public var looseKey: String {
        ReminderProgramKey.looseKey(stationName: stationName, start: startDate, title: title)
    }

    /// Źródło szczegółów programu — ten sam ekran co z listy (sekcja 6.8).
    public var detailsSource: ProgramDetailsModel.Source {
        switch (source, program) {
        case (_, .nowTv(let item)):
            return .nowTv(item: item)
        case (.schedule(let kind), .schedule(let item)):
            return .schedule(kind: kind, item: item)
        case (.category, .schedule(let item)):
            return .category(item: item)
        case (.search, .schedule(let item)):
            return .search(item: item)
        case (.nowTv, .schedule(let item)):
            return .schedule(kind: .tv, item: item)
        }
    }
}

extension Reminder: Codable {
    enum CodingKeys: String, CodingKey {
        case id
        case created = "utworzono"
        case stationKey = "klucz_stacji"
        case stationName = "nazwa_stacji"
        case title = "tytul"
        case day = "dzien"
        case start
        case startDate = "poczatek"
        case source = "zrodlo"
        case program = "pozycja"
        case leadMinutes = "wyprzedzenie_min"
        case intervalMinutes = "odstep_min"
        case check = "uzgodnienie"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        created = try ReminderCoding.decodeDate(container, .created)
        stationKey = try container.decode(ReminderStationKey.self, forKey: .stationKey)
        stationName = try container.decode(String.self, forKey: .stationName)
        title = try container.decode(String.self, forKey: .title)
        day = try container.decode(CalendarDay.self, forKey: .day)
        start = try container.decode(ClockTime.self, forKey: .start)
        startDate = try ReminderCoding.decodeDate(container, .startDate)
        source = try container.decode(ReminderSource.self, forKey: .source)
        if source == .nowTv {
            program = .nowTv(try container.decode(NowTvItem.self, forKey: .program))
        } else {
            program = .schedule(try container.decode(ScheduleItem.self, forKey: .program))
        }
        // Brak `wyprzedzenie_min` — czas domyślny; `odstep_min: null` — bez odstępów.
        if let lead = try container.decodeIfPresent(Int.self, forKey: .leadMinutes) {
            customTiming = ReminderTiming(
                leadMinutes: lead, intervalMinutes: try container.decodeIfPresent(Int.self, forKey: .intervalMinutes)
            )
        } else {
            customTiming = nil
        }
        check = try container.decodeIfPresent(ReminderCheck.self, forKey: .check)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(ReminderDateFormat.string(created), forKey: .created)
        try container.encode(stationKey, forKey: .stationKey)
        try container.encode(stationName, forKey: .stationName)
        try container.encode(title, forKey: .title)
        try container.encode(day, forKey: .day)
        try container.encode(start, forKey: .start)
        try container.encode(ReminderDateFormat.string(startDate), forKey: .startDate)
        try container.encode(source, forKey: .source)
        switch program {
        case .schedule(let item): try container.encode(item, forKey: .program)
        case .nowTv(let item): try container.encode(item, forKey: .program)
        }
        if let customTiming {
            try container.encode(customTiming.leadMinutes, forKey: .leadMinutes)
            try container.encodeNullable(customTiming.intervalMinutes, forKey: .intervalMinutes)
        }
        try container.encodeIfPresent(check, forKey: .check)
    }
}

enum ReminderCoding {
    static func decodeDate<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) throws -> Date {
        let text = try container.decode(String.self, forKey: key)
        guard let date = ReminderDateFormat.date(from: text) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Data „\(text)” nie ma formatu ISO 8601.")
        }
        return date
    }
}
