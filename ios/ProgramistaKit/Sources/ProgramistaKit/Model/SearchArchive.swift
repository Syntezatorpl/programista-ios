import Foundation

/// Klucz stacji z wynikami wyszukiwania: ta sama stacja może wystąpić w kilku typach.
public struct SearchSourceID: Hashable, Sendable, CustomStringConvertible {
    public let kind: ContentKind
    public let providerId: String
    public let sourceId: String

    public var description: String { "\(kind.rawValue)/\(providerId)/\(sourceId)" }
}

/// Stacja z wynikami wyszukiwania. Gdy kilka stacji ma tę samą nazwę, `name`
/// ma dopisek typu, np. „TVP 1 (TV z udogodnieniami)”.
public struct SearchSource: Hashable, Sendable, Codable, Identifiable {
    public var providerId: String
    public var sourceId: String
    public var name: String
    public var kind: ContentKind
    /// „Telewizja”, „Radio”, „TV z udogodnieniami”, „Archiwum”.
    public var kindLabel: String
    /// Dni z wynikami (tylko w `sources`, widok „wg kanałów”).
    public var days: [CalendarDay]?
    /// Krok 20: liczba wyników stacji (w `sources` — wszystkie dni, w `days[].sources` — ten
    /// dzień); brak w `search_schedule` i w odpowiedziach sprzed kroku 20.
    public var count: Int?

    public init(providerId: String, sourceId: String, name: String, kind: ContentKind, kindLabel: String, days: [CalendarDay]? = nil, count: Int? = nil) {
        self.providerId = providerId
        self.sourceId = sourceId
        self.name = name
        self.kind = kind
        self.kindLabel = kindLabel
        self.days = days
        self.count = count
    }

    public var id: SearchSourceID {
        SearchSourceID(kind: kind, providerId: providerId, sourceId: sourceId)
    }

    enum CodingKeys: String, CodingKey {
        case providerId = "provider_id"
        case sourceId = "id"
        case name, kind
        case kindLabel = "kind_label"
        case days, count
    }
}

/// Dzień z wynikami (widok „wg dni”).
public struct SearchDayGroup: Hashable, Sendable, Codable, Identifiable {
    public var day: CalendarDay
    public var sources: [SearchSource]
    /// Krok 20: liczba wyników dnia (brak w odpowiedziach sprzed kroku 20).
    public var count: Int?

    public init(day: CalendarDay, sources: [SearchSource], count: Int? = nil) {
        self.day = day
        self.sources = sources
        self.count = count
    }

    public var id: CalendarDay { day }
}

/// Stan wyszukiwania: wynik `search` i `search_more`.
public struct SearchResults: Hashable, Sendable, Codable {
    /// Brak przy pustej frazie.
    public var searchId: String?
    public var query: String
    public var kinds: [ContentKind]
    public var pageSize: Int
    /// Brak przy pustej frazie.
    public var mode: SearchMode?
    public var count: Int
    public var cursor: Int?
    public var hasMore: Bool
    /// Przycisk „Pokaż więcej”: tylko online i gdy jest więcej.
    public var canLoadMore: Bool
    /// Przy trybie lokalnym powód, np. „Nie udało się połączyć z serwerem wyszukiwania.”.
    public var warning: String?
    /// Pasek stanu desktopu, np. „Wyniki (online): 200 • następna strona”.
    public var statusText: String
    /// „Wyniki: N”.
    public var resultsLabel: String
    public var sources: [SearchSource]
    public var days: [SearchDayGroup]

    public init(
        searchId: String?, query: String, kinds: [ContentKind] = ContentKind.all, pageSize: Int = 100,
        mode: SearchMode?, count: Int, cursor: Int? = nil, hasMore: Bool = false, canLoadMore: Bool = false,
        warning: String? = nil, statusText: String, sources: [SearchSource], days: [SearchDayGroup]
    ) {
        self.searchId = searchId
        self.query = query
        self.kinds = kinds
        self.pageSize = pageSize
        self.mode = mode
        self.count = count
        self.cursor = cursor
        self.hasMore = hasMore
        self.canLoadMore = canLoadMore
        self.warning = warning
        self.statusText = statusText
        self.resultsLabel = "Wyniki: \(count)"
        self.sources = sources
        self.days = days
    }

    enum CodingKeys: String, CodingKey {
        case searchId = "search_id"
        case query, kinds
        case pageSize = "page_size"
        case mode, count, cursor
        case hasMore = "has_more"
        case canLoadMore = "can_load_more"
        case warning
        case statusText = "status_text"
        case resultsLabel = "results_label"
        case sources, days
    }
}

/// Wynik `search_schedule`: wyniki dla stacji i dnia.
public struct SearchSchedule: Hashable, Sendable, Codable {
    public var searchId: String
    public var source: SearchSource
    public var day: CalendarDay
    public var count: Int
    /// Pozycje ramówki z `kind` i `kind_label`; `end` zawsze puste.
    public var items: [ScheduleItem]

    public init(searchId: String, source: SearchSource, day: CalendarDay, items: [ScheduleItem]) {
        self.searchId = searchId
        self.source = source
        self.day = day
        self.count = items.count
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case searchId = "search_id"
        case source, day, count, items
    }
}

/// Wynik `search_details`.
public struct SearchDetails: Hashable, Sendable, Codable {
    public var text: String
    public var source: SearchDetailsSource

    public init(text: String, source: SearchDetailsSource) {
        self.text = text
        self.source = source
    }
}

/// Miesiąc archiwum z nazwą („Styczeń”…„Grudzień”).
public struct ArchiveMonth: Hashable, Sendable, Codable {
    public var month: Int
    public var name: String

    public init(month: Int, name: String) {
        self.month = month
        self.name = name
    }
}

/// Wynik `archive_years`: lata od najnowszego i nazwy miesięcy.
public struct ArchiveYears: Hashable, Sendable, Codable {
    public var count: Int
    public var years: [Int]
    public var months: [ArchiveMonth]

    public init(years: [Int], months: [ArchiveMonth]) {
        self.count = years.count
        self.years = years
        self.months = months
    }
}

/// Wynik `archive_days_in_month`.
public struct ArchiveMonthDays: Hashable, Sendable, Codable {
    public var year: Int
    public var month: Int
    public var monthName: String
    public var count: Int
    /// Pusta lista: miesiąc bez stron w archiwum.
    public var days: [CalendarDay]

    public init(year: Int, month: Int, monthName: String, days: [CalendarDay]) {
        self.year = year
        self.month = month
        self.monthName = monthName
        self.count = days.count
        self.days = days
    }

    enum CodingKeys: String, CodingKey {
        case year, month
        case monthName = "month_name"
        case count, days
    }
}

/// Wynik `archive_sources_for_day`.
public struct ArchiveDayStations: Hashable, Sendable, Codable {
    public var day: CalendarDay
    public var count: Int
    public var sources: [Station]

    public init(day: CalendarDay, sources: [Station]) {
        self.day = day
        self.count = sources.count
        self.sources = sources
    }
}

/// Wynik `archive_schedule`: pozycje z `display_title` i `details_text`.
public struct ArchiveSchedule: Hashable, Sendable, Codable {
    public var source: Station
    public var day: CalendarDay
    public var count: Int
    public var items: [ScheduleItem]

    public init(source: Station, day: CalendarDay, items: [ScheduleItem]) {
        self.source = source
        self.day = day
        self.count = items.count
        self.items = items
    }
}
