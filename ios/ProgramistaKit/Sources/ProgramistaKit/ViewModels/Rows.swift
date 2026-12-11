import Foundation

/// Wiersz stacji gotowy do narysowania: jeden element dostępności z pełną etykietą
/// i (w zakładkach Telewizja i Radio) nazwą akcji ulubionych.
public struct StationRow: Identifiable, Hashable, Sendable {
    public let station: Station
    /// Nazwa na ekranie: zwykle `station.name`; w Ulubionych bez prefiksu „TV: ” / „Radio: ”,
    /// bo rodzaj podaje nagłówek sekcji (krok 17).
    public let name: String
    public let accessibilityLabel: String
    /// „Dodaj do ulubionych” / „Usuń z ulubionych” albo brak, gdy rodzaj nie ma ulubionych.
    public let favoriteActionName: String?

    public var id: StationID { station.id }

    public init(station: Station, supportsFavorites: Bool, displayName: String? = nil) {
        self.station = station
        let name = displayName ?? station.name
        self.name = name
        self.accessibilityLabel = VoiceOverLabels.stationRow(station, showsFavoriteState: supportsFavorites, name: name)
        self.favoriteActionName = supportsFavorites
            ? VoiceOverLabels.favoriteActionName(isFavorite: station.isFavorite == true)
            : nil
    }
}

/// Wiersz dnia z polską etykietą.
public struct DayRow: Identifiable, Hashable, Sendable {
    public let day: CalendarDay
    public let accessibilityLabel: String

    public var id: CalendarDay { day }

    public init(day: CalendarDay, today: CalendarDay) {
        self.day = day
        self.accessibilityLabel = VoiceOverLabels.dayRow(day, today: today)
    }

    /// Krok 20: dzień z wynikami wyszukiwania — z liczbą wyników („Dziś, wtorek, 8 grudnia,
    /// 3 wyniki”); bez liczby — jak zwykły wiersz dnia.
    public init(day: CalendarDay, today: CalendarDay, resultCount: Int?) {
        self.day = day
        let label = VoiceOverLabels.dayRow(day, today: today)
        self.accessibilityLabel = resultCount.map { label + ", " + PolishPlural.nominative($0, .result) } ?? label
    }
}

/// Wiersz programu: dane kolumn desktopu i pełna etykieta VoiceOver.
public struct ProgramRow: Identifiable, Hashable, Sendable {
    public enum Style: Hashable, Sendable {
        /// Ramówki zakładek i widoku kategorii: godzina, tytuł, rodzaj, udogodnienia.
        case schedule
        /// Wyniki wyszukiwania: dodatkowo typ.
        case search
        /// Archiwum: „tytuł — podtytuł”.
        case archive
    }

    /// Stały w obrębie listy, także po jej przeładowaniu (godzina, tytuł, numer powtórzenia).
    public let id: String
    public let item: ScheduleItem
    public let accessibilityLabel: String
    /// Kolumna „Od”: `GG:MM` albo pusty tekst.
    public let timeText: String
    /// Kolumna „Tytuł”.
    public let titleText: String
    /// Rodzaj programu (podtytuł), jeśli jest i różni się od tytułu.
    public let subtitleText: String?
    /// Kolumna „Udogodnienia”: „audiodeskrypcja, napisy”.
    public let featuresText: String?
    /// Kolumna „Typ” (wyniki wyszukiwania).
    public let kindText: String?

    init(id: String, item: ScheduleItem, style: Style) {
        let label: String
        let title: String
        var kind: String?
        switch style {
        case .schedule:
            label = VoiceOverLabels.programRow(item)
            title = VoiceOverLabels.displayTitle(item.title)
        case .search:
            label = VoiceOverLabels.searchResultRow(item)
            title = VoiceOverLabels.displayTitle(item.title)
            kind = VoiceOverLabels.cleaned(item.kindLabel) ?? item.kind.map(UIText.contentKindLabel)
        case .archive:
            label = VoiceOverLabels.archiveRow(item)
            title = VoiceOverLabels.displayTitle(VoiceOverLabels.cleaned(item.displayTitle) ?? item.title)
        }
        var subtitle = VoiceOverLabels.cleaned(item.subtitle)
        if style == .archive || subtitle?.lowercased() == title.lowercased() {
            subtitle = nil
        }
        self.id = id
        self.item = item
        self.accessibilityLabel = label
        self.timeText = item.start?.text ?? ""
        self.titleText = title
        self.subtitleText = subtitle
        self.featuresText = item.accessibility.isEmpty ? nil : VoiceOverLabels.featureList(item.accessibility)
        self.kindText = kind
    }

    /// Wiersze listy z identyfikatorami odpornymi na przeładowanie.
    public static func makeRows(_ items: [ScheduleItem], style: Style) -> [ProgramRow] {
        var seen: [String: Int] = [:]
        return items.map { item in
            let base = "\(item.start?.text ?? "-")|\(item.title)"
            let occurrence = seen[base, default: 0]
            seen[base] = occurrence + 1
            return ProgramRow(id: "\(base)|\(occurrence)", item: item, style: style)
        }
    }
}

/// Wiersz „Teraz w TV”.
public struct NowTvRow: Identifiable, Hashable, Sendable {
    public let id: String
    public let item: NowTvItem
    public let accessibilityLabel: String
    /// Kolumny „Od” i „Do”.
    public let startText: String
    public let endText: String

    init(id: String, item: NowTvItem) {
        self.id = id
        self.item = item
        self.accessibilityLabel = VoiceOverLabels.nowTvRow(item)
        self.startText = item.start?.text ?? ""
        self.endText = item.end?.text ?? ""
    }

    public static func makeRows(_ items: [NowTvItem]) -> [NowTvRow] {
        var seen: [String: Int] = [:]
        return items.map { item in
            let base = "\(item.source.id)|\(item.start?.text ?? "-")|\(item.title)"
            let occurrence = seen[base, default: 0]
            seen[base] = occurrence + 1
            return NowTvRow(id: "\(base)|\(occurrence)", item: item)
        }
    }
}

/// Wiersz kategorii stacji.
public struct CategoryRow: Identifiable, Hashable, Sendable {
    public let category: TvCategory
    /// Liczba stacji po filtrze nazw (i po filtrze na żywo w kategorii Sport).
    public let stationCount: Int
    public let accessibilityLabel: String

    public var id: String { category.id }

    public init(category: TvCategory, stationCount: Int) {
        self.category = category
        self.stationCount = stationCount
        self.accessibilityLabel = VoiceOverLabels.categoryRow(name: category.name, stationCount: stationCount)
    }
}

/// Sekcja zakładki Ulubione (Radio, Telewizja).
public struct FavoriteSection: Identifiable, Hashable, Sendable {
    public let kind: FavoriteKind
    public let title: String
    public let rows: [StationRow]

    public var id: FavoriteKind { kind }
}

/// Normalizacja filtru stacji jak na desktopie (`_on_source_filter_changed`:
/// białe znaki zwinięte, porównanie bez wielkości liter).
enum StationFilter {
    static func normalized(_ query: String) -> String {
        query.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    static func apply(_ query: String, to stations: [Station]) -> [Station] {
        let needle = normalized(query)
        guard !needle.isEmpty else { return stations }
        return stations.filter { $0.name.lowercased().contains(needle) }
    }

    static func matches(_ query: String, name: String) -> Bool {
        let needle = normalized(query)
        return needle.isEmpty || name.lowercased().contains(needle)
    }
}
