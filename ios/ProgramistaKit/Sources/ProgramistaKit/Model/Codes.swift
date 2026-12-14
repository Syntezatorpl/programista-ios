import Foundation

/// Wartość tekstowa kontraktu z otwartą listą: znane wartości mają stałe, a nieznana
/// (nowszy most) nie psuje dekodowania całej odpowiedzi.
public protocol StringCode: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible,
    ExpressibleByStringLiteral where RawValue == String {
    init(rawValue: String)
}

extension StringCode {
    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    public var description: String { rawValue }
}

/// Rodzaj ramówki — zakładka wersji desktop (`init.kinds`, „Rodzaje ramówek i reguły”).
public struct ScheduleKind: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// „Telewizja”.
    public static let tv: ScheduleKind = "tv"
    /// „Programy TV z udogodnieniami”.
    public static let tvAccessibility: ScheduleKind = "tv_accessibility"
    /// „Radio”.
    public static let radio: ScheduleKind = "radio"
    /// „Ulubione”.
    public static let favorites: ScheduleKind = "favorites"

    public static let all: [ScheduleKind] = [.tv, .tvAccessibility, .radio, .favorites]

    /// Rodzaj wpisu ulubionych stacji zakładki: tylko w Telewizji i Radiu stacje dodaje się
    /// do ulubionych (i tylko tam jest filtr stacji, jak w wersji desktop).
    public var favoriteKind: FavoriteKind? {
        switch self {
        case .tv: return .tv
        case .radio: return .radio
        default: return nil
        }
    }
}

/// Typ treści: filtry i wyniki wyszukiwania, rodzaje paczek dostawców.
public struct ContentKind: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let tv: ContentKind = "tv"
    public static let radio: ContentKind = "radio"
    public static let tvAccessibility: ContentKind = "tv_accessibility"
    public static let archive: ContentKind = "archive"

    /// Kolejność pól wyboru „Typy” na desktopie.
    public static let all: [ContentKind] = [.tv, .radio, .tvAccessibility, .archive]
}

/// Udogodnienie: `AD` (audiodeskrypcja), `JM` (język migowy), `N` (napisy).
public struct AccessibilityFeature: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let audioDescription: AccessibilityFeature = "AD"
    public static let signLanguage: AccessibilityFeature = "JM"
    public static let subtitles: AccessibilityFeature = "N"

    /// Kolejność AD, JM, N (filtry desktopu, pole `features`).
    public static let all: [AccessibilityFeature] = [.audioDescription, .signLanguage, .subtitles]
}

/// Rodzaj wpisu ulubionych (`tv` albo `radio`).
public struct FavoriteKind: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let tv: FavoriteKind = "tv"
    public static let radio: FavoriteKind = "radio"

    /// Przedrostek nazwy stacji rodzaju `favorites`: „TV: ” albo „Radio: ”.
    var namePrefix: String { self == .radio ? "Radio: " : "TV: " }

    /// Przedrostki nazw stacji rodzaju `favorites`.
    static let namePrefixes = [FavoriteKind.tv.namePrefix, FavoriteKind.radio.namePrefix]
}

/// Stan zadania analizy udogodnień.
public struct A11yJobState: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let running: A11yJobState = "running"
    public static let done: A11yJobState = "done"
    public static let failed: A11yJobState = "failed"
    public static let cancelled: A11yJobState = "cancelled"
    /// `none` w kontrakcie: `a11y_index_status` bez żadnego zadania.
    public static let notStarted: A11yJobState = "none"

    public var isFinished: Bool { self != .running }
}

/// Faza zadania analizy udogodnień.
public struct A11yJobPhase: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let start: A11yJobPhase = "start"
    /// Stacje i dni.
    public static let lists: A11yJobPhase = "lists"
    /// Rozgrzewanie cache.
    public static let warmUp: A11yJobPhase = "warm_up"
    /// Pary stacja×dzień.
    public static let pairs: A11yJobPhase = "pairs"
    public static let done: A11yJobPhase = "done"
    public static let failed: A11yJobPhase = "failed"
    public static let cancelled: A11yJobPhase = "cancelled"
}

/// Tryb wyszukiwania: serwer (`online`) albo lokalny indeks przeglądanych ramówek.
public struct SearchMode: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let online: SearchMode = "online"
    public static let local: SearchMode = "local"
}

/// Skąd pochodzi tekst `search_details`.
public struct SearchDetailsSource: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let server: SearchDetailsSource = "server"
    public static let summary: SearchDetailsSource = "summary"
    public static let local: SearchDetailsSource = "local"
    /// `none` w kontrakcie: „Brak szczegółów.”.
    public static let noDetails: SearchDetailsSource = "none"
}

/// Kategoria zgłoszenia: „Błąd” albo „Sugestia”.
public struct FeedbackKind: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let bug: FeedbackKind = "bug"
    public static let suggestion: FeedbackKind = "suggestion"
}

/// Pochodzenie dostawcy rodzaju: pobrana paczka albo dostawca wbudowany w rdzeń.
public struct PackSource: StringCode {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let pack: PackSource = "pack"
    public static let builtin: PackSource = "builtin"
}
