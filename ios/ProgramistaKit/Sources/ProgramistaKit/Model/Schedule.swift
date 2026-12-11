import Foundation

/// Klucz stacji: identyfikatory stacji mogą się powtarzać u różnych dostawców,
/// więc kluczem jest para dostawca i stacja (kontrakt, „Stacja”).
public struct StationID: Hashable, Sendable, CustomStringConvertible {
    public let providerId: String
    public let sourceId: String

    public init(providerId: String, sourceId: String) {
        self.providerId = providerId
        self.sourceId = sourceId
    }

    public var description: String { "\(providerId)/\(sourceId)" }
}

/// Stacja (`Source` rdzenia). Do mostu wystarczą `provider_id`, `id` i `name`;
/// pozostałe pola są odsyłane bez zmian, jeśli przyszły.
public struct Station: Hashable, Sendable, Codable, Identifiable {
    public var providerId: String
    /// Pole `id` kontraktu: identyfikator stacji u dostawcy. W rodzaju `favorites`
    /// to nieprzezroczysty tekst JSON (`{"k":"tv","p":"teleman","s":"TVP-1"}`).
    public var sourceId: String
    /// Nazwa do pokazania; w rodzaju `favorites` z prefiksem „TV: ” albo „Radio: ”.
    public var name: String
    /// Obecne w wynikach metod ramówek; w pozycjach ramówki brak.
    public var isFavorite: Bool?
    /// Tylko w rodzaju `favorites`: wpis ulubionych, z którego powstała stacja.
    public var favorite: FavoriteEntry?
    /// Tylko w `live_sport`: dni transmisji stacji.
    public var days: [CalendarDay]?

    public init(
        providerId: String, sourceId: String, name: String,
        isFavorite: Bool? = nil, favorite: FavoriteEntry? = nil, days: [CalendarDay]? = nil
    ) {
        self.providerId = providerId
        self.sourceId = sourceId
        self.name = name
        self.isFavorite = isFavorite
        self.favorite = favorite
        self.days = days
    }

    public var id: StationID { StationID(providerId: providerId, sourceId: sourceId) }

    enum CodingKeys: String, CodingKey {
        case providerId = "provider_id"
        case sourceId = "id"
        case name
        case isFavorite = "is_favorite"
        case favorite
        case days
    }
}

/// Wpis ulubionych: `{kind, provider_id, source_id, name?}`.
public struct FavoriteEntry: Hashable, Sendable, Codable {
    public var kind: FavoriteKind
    public var providerId: String
    public var sourceId: String
    /// Nazwa bez prefiksu; brak w wyniku `favorite_remove`.
    public var name: String?

    public init(kind: FavoriteKind, providerId: String, sourceId: String, name: String? = nil) {
        self.kind = kind
        self.providerId = providerId
        self.sourceId = sourceId
        self.name = name
    }

    enum CodingKeys: String, CodingKey {
        case kind
        case providerId = "provider_id"
        case sourceId = "source_id"
        case name
    }
}

/// Pozycja ramówki (`ScheduleItem` rdzenia). Swift odsyła ją do metod szczegółów
/// dokładnie w tej postaci, w jakiej przyszła — dlatego puste pola są zapisywane jako
/// `null`, a nie pomijane (kontrakt, „Przekazywanie pozycji do `get_details`”).
///
/// Ten sam typ opisuje pozycje wyników wyszukiwania (dodatkowe `kind`, `kind_label`)
/// i archiwum (dodatkowe `display_title`, `details_text`).
public struct ScheduleItem: Hashable, Sendable, Codable {
    public var providerId: String
    /// Stacja pozycji: tylko `provider_id`, `id`, `name`.
    public var source: Station
    public var day: CalendarDay
    public var start: ClockTime?
    /// Wielu dostawców nie podaje końca.
    public var end: ClockTime?
    public var title: String
    /// Zwykle rodzaj programu, np. „serial”.
    public var subtitle: String?
    /// Nieprzezroczysty odnośnik dostawcy do szczegółów.
    public var detailsRef: String?
    /// Skrót opisu pokazywany od razu, przed pobraniem pełnego.
    public var detailsSummary: String?
    /// Udogodnienia w kolejności dostawcy.
    public var accessibility: [AccessibilityFeature]

    /// Wyniki wyszukiwania: typ według dostawcy (kolumna „Typ”).
    public var kind: ContentKind?
    public var kindLabel: String?
    /// Archiwum: „tytuł — podtytuł” albo sam tytuł (kolumna „Tytuł” desktopu).
    public var displayTitle: String?
    /// Archiwum: gotowy tekst panelu „Opis”.
    public var detailsText: String?

    public init(
        providerId: String, source: Station, day: CalendarDay,
        start: ClockTime? = nil, end: ClockTime? = nil, title: String,
        subtitle: String? = nil, detailsRef: String? = nil, detailsSummary: String? = nil,
        accessibility: [AccessibilityFeature] = [],
        kind: ContentKind? = nil, kindLabel: String? = nil,
        displayTitle: String? = nil, detailsText: String? = nil
    ) {
        self.providerId = providerId
        self.source = source
        self.day = day
        self.start = start
        self.end = end
        self.title = title
        self.subtitle = subtitle
        self.detailsRef = detailsRef
        self.detailsSummary = detailsSummary
        self.accessibility = accessibility
        self.kind = kind
        self.kindLabel = kindLabel
        self.displayTitle = displayTitle
        self.detailsText = detailsText
    }

    enum CodingKeys: String, CodingKey {
        case providerId = "provider_id"
        case source, day, start, end, title, subtitle
        case detailsRef = "details_ref"
        case detailsSummary = "details_summary"
        case accessibility
        case kind
        case kindLabel = "kind_label"
        case displayTitle = "display_title"
        case detailsText = "details_text"
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(providerId, forKey: .providerId)
        try container.encode(source, forKey: .source)
        try container.encode(day, forKey: .day)
        try container.encodeNullable(start, forKey: .start)
        try container.encodeNullable(end, forKey: .end)
        try container.encode(title, forKey: .title)
        try container.encodeNullable(subtitle, forKey: .subtitle)
        try container.encodeNullable(detailsRef, forKey: .detailsRef)
        try container.encodeNullable(detailsSummary, forKey: .detailsSummary)
        try container.encode(accessibility, forKey: .accessibility)
        // Pola wyników wyszukiwania i archiwum tylko wtedy, gdy pozycja je miała.
        try container.encodeIfPresent(kind, forKey: .kind)
        try container.encodeIfPresent(kindLabel, forKey: .kindLabel)
        try container.encodeIfPresent(displayTitle, forKey: .displayTitle)
        try container.encodeIfPresent(detailsText, forKey: .detailsText)
    }
}

extension KeyedEncodingContainer {
    /// Zapis wartości albo jawnego `null` (zamiast pominięcia klucza).
    mutating func encodeNullable<T: Encodable>(_ value: T?, forKey key: Key) throws {
        if let value {
            try encode(value, forKey: key)
        } else {
            try encodeNil(forKey: key)
        }
    }
}

/// Indeks udogodnień, z którego pochodzą listy rodzaju `tv_accessibility`
/// (pole `a11y_index` list i `result` stanu zadania).
public struct A11yIndexSummary: Hashable, Sendable, Codable {
    public var jobId: String?
    public var today: CalendarDay?
    public var sources: Int
    public var days: Int
    public var pairs: Int
    public var pairsWithFeatures: Int
    public var pairsWithoutFeatures: Int
    public var pairsUnknown: Int

    public init(
        jobId: String? = nil, today: CalendarDay? = nil, sources: Int, days: Int, pairs: Int,
        pairsWithFeatures: Int, pairsWithoutFeatures: Int, pairsUnknown: Int
    ) {
        self.jobId = jobId
        self.today = today
        self.sources = sources
        self.days = days
        self.pairs = pairs
        self.pairsWithFeatures = pairsWithFeatures
        self.pairsWithoutFeatures = pairsWithoutFeatures
        self.pairsUnknown = pairsUnknown
    }

    enum CodingKeys: String, CodingKey {
        case jobId = "job_id"
        case today, sources, days, pairs
        case pairsWithFeatures = "pairs_with_features"
        case pairsWithoutFeatures = "pairs_without_features"
        case pairsUnknown = "pairs_unknown"
    }
}

/// Filtry AD/JM/N. W ustawieniach bez `features`; w wynikach list i ramówki
/// udogodnień `features` to udogodnienia faktycznie użyte do filtrowania.
public struct AccessibilityFilters: Hashable, Sendable, Codable {
    public var ad: Bool
    public var jm: Bool
    public var n: Bool
    public var features: [AccessibilityFeature]?

    public init(ad: Bool = true, jm: Bool = true, n: Bool = true, features: [AccessibilityFeature]? = nil) {
        self.ad = ad
        self.jm = jm
        self.n = n
        self.features = features
    }

    public func isEnabled(_ feature: AccessibilityFeature) -> Bool {
        switch feature {
        case .audioDescription: return ad
        case .signLanguage: return jm
        case .subtitles: return n
        default: return false
        }
    }

    public func setting(_ feature: AccessibilityFeature, to enabled: Bool) -> AccessibilityFilters {
        var copy = self
        switch feature {
        case .audioDescription: copy.ad = enabled
        case .signLanguage: copy.jm = enabled
        case .subtitles: copy.n = enabled
        default: break
        }
        copy.features = nil
        return copy
    }

    /// Udogodnienia użyte do filtrowania: zaznaczone, a gdy żadne — wszystkie (reguła 9).
    public var effectiveFeatures: [AccessibilityFeature] {
        let selected = AccessibilityFeature.all.filter { isEnabled($0) }
        return selected.isEmpty ? AccessibilityFeature.all : selected
    }
}

/// Wynik `list_sources`.
public struct SourceList: Hashable, Sendable, Codable {
    public var kind: ScheduleKind
    public var count: Int
    public var sources: [Station]
    public var a11yIndex: A11yIndexSummary?
    public var filters: AccessibilityFilters?

    public init(kind: ScheduleKind, sources: [Station], a11yIndex: A11yIndexSummary? = nil, filters: AccessibilityFilters? = nil) {
        self.kind = kind
        self.count = sources.count
        self.sources = sources
        self.a11yIndex = a11yIndex
        self.filters = filters
    }

    enum CodingKeys: String, CodingKey {
        case kind, count, sources
        case a11yIndex = "a11y_index"
        case filters
    }
}

/// Wynik `list_days`.
public struct DayList: Hashable, Sendable, Codable {
    public var kind: ScheduleKind
    public var today: CalendarDay
    public var count: Int
    public var days: [CalendarDay]
    public var a11yIndex: A11yIndexSummary?
    public var filters: AccessibilityFilters?
    /// Krok 28 (wersja 6): bez `past_days` — czy prośba o minione dni dołoży choć jeden
    /// dzień (przycisk „Pokaż wcześniejsze dni”). Brak w odpowiedziach sprzed kroku 28.
    public var canLoadEarlier: Bool?
    /// Krok 28: lista z minionymi dniami (`past_days`).
    public var pastDays: Bool?
    /// Krok 28: ile dni dołożyła prośba o minione dni.
    public var earlierCount: Int?

    public init(
        kind: ScheduleKind, today: CalendarDay, days: [CalendarDay], a11yIndex: A11yIndexSummary? = nil,
        filters: AccessibilityFilters? = nil, canLoadEarlier: Bool? = nil, pastDays: Bool? = nil, earlierCount: Int? = nil
    ) {
        self.kind = kind
        self.today = today
        self.count = days.count
        self.days = days
        self.a11yIndex = a11yIndex
        self.filters = filters
        self.canLoadEarlier = canLoadEarlier
        self.pastDays = pastDays
        self.earlierCount = earlierCount
    }

    enum CodingKeys: String, CodingKey {
        case kind, today, count, days
        case a11yIndex = "a11y_index"
        case filters
        case canLoadEarlier = "can_load_earlier"
        case pastDays = "past_days"
        case earlierCount = "earlier_count"
    }
}

/// Wynik `days_for_source`.
public struct StationDays: Hashable, Sendable, Codable {
    public var kind: ScheduleKind
    public var source: Station
    public var today: CalendarDay
    public var count: Int
    public var days: [CalendarDay]
    public var a11yIndex: A11yIndexSummary?
    public var filters: AccessibilityFilters?
    /// Krok 28 (wersja 6): bez `past_days` — czy prośba o minione dni dołoży choć jeden
    /// dzień (przycisk „Pokaż wcześniejsze dni”). Brak w odpowiedziach sprzed kroku 28.
    public var canLoadEarlier: Bool?
    /// Krok 28: lista z minionymi dniami (`past_days`).
    public var pastDays: Bool?
    /// Krok 28: ile dni dołożyła prośba o minione dni.
    public var earlierCount: Int?

    public init(
        kind: ScheduleKind, source: Station, today: CalendarDay, days: [CalendarDay],
        canLoadEarlier: Bool? = nil, pastDays: Bool? = nil, earlierCount: Int? = nil
    ) {
        self.kind = kind
        self.source = source
        self.today = today
        self.count = days.count
        self.days = days
        self.canLoadEarlier = canLoadEarlier
        self.pastDays = pastDays
        self.earlierCount = earlierCount
    }

    enum CodingKeys: String, CodingKey {
        case kind, source, today, count, days
        case a11yIndex = "a11y_index"
        case filters
        case canLoadEarlier = "can_load_earlier"
        case pastDays = "past_days"
        case earlierCount = "earlier_count"
    }
}

/// Wynik `sources_for_day`.
public struct DayStations: Hashable, Sendable, Codable {
    public var kind: ScheduleKind
    public var day: CalendarDay
    public var today: CalendarDay
    /// Czy dzień jest na liście z `list_days` (w udogodnieniach: w indeksie).
    public var dayListed: Bool
    public var count: Int
    public var sources: [Station]
    public var a11yIndex: A11yIndexSummary?
    public var filters: AccessibilityFilters?
    /// Krok 28: zapytanie z minionymi dniami (`past_days`).
    public var pastDays: Bool?

    public init(kind: ScheduleKind, day: CalendarDay, today: CalendarDay, dayListed: Bool = true, sources: [Station], pastDays: Bool? = nil) {
        self.kind = kind
        self.day = day
        self.today = today
        self.dayListed = dayListed
        self.count = sources.count
        self.sources = sources
        self.pastDays = pastDays
    }

    enum CodingKeys: String, CodingKey {
        case kind, day, today
        case dayListed = "day_listed"
        case count, sources
        case a11yIndex = "a11y_index"
        case filters
        case pastDays = "past_days"
    }
}

/// Wynik `get_schedule`.
public struct ScheduleResult: Hashable, Sendable, Codable {
    public var kind: ScheduleKind
    public var source: Station
    public var day: CalendarDay
    public var count: Int
    public var items: [ScheduleItem]
    /// Udogodnienia: liczba pozycji przed filtrami.
    public var allCount: Int?
    public var filters: AccessibilityFilters?
    /// Udogodnienia: „Brak programów spełniających wybrane udogodnienia.” albo brak.
    public var message: String?
    /// Krok 20: dzisiejsza ramówka zaczyna się od trwającego programu (Teleman.pl), a most może
    /// dołożyć wcześniejsze programy (`full_day`). Brak w odpowiedziach sprzed kroku 20.
    public var canLoadEarlier: Bool?
    /// Krok 20: lista z wcześniejszymi programami (cała doba).
    public var fullDay: Bool?
    /// Krok 20: ile pozycji na początku listy to wcześniejsze programy.
    public var earlierCount: Int?

    public init(
        kind: ScheduleKind, source: Station, day: CalendarDay, items: [ScheduleItem], allCount: Int? = nil,
        filters: AccessibilityFilters? = nil, message: String? = nil,
        canLoadEarlier: Bool? = nil, fullDay: Bool? = nil, earlierCount: Int? = nil
    ) {
        self.kind = kind
        self.source = source
        self.day = day
        self.count = items.count
        self.items = items
        self.allCount = allCount
        self.filters = filters
        self.message = message
        self.canLoadEarlier = canLoadEarlier
        self.fullDay = fullDay
        self.earlierCount = earlierCount
    }

    enum CodingKeys: String, CodingKey {
        case kind, source, day, count, items
        case allCount = "all_count"
        case filters, message
        case canLoadEarlier = "can_load_earlier"
        case fullDay = "full_day"
        case earlierCount = "earlier_count"
    }
}

/// Wynik `get_details`.
public struct ScheduleDetails: Hashable, Sendable, Codable {
    public var kind: ScheduleKind
    /// Może być pusty — wtedy interfejs zostawia skrót albo tytuł.
    public var text: String

    public init(kind: ScheduleKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// Wynik z samym tekstem (`category_details`).
public struct DetailsText: Hashable, Sendable, Codable {
    public var text: String

    public init(text: String) {
        self.text = text
    }
}

/// Wynik z samym komunikatem (`clear_cache`).
public struct MessageResult: Hashable, Sendable, Codable {
    public var message: String

    public init(message: String) {
        self.message = message
    }
}
