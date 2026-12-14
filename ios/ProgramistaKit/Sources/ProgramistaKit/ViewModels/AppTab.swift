import Foundation

/// Zakładki paska aplikacji (PLAN.md, sekcja 5: „Nawigacja główna”). iPhone mieści pięć
/// pozycji; Programy archiwalne oraz polecenia menu Dane i Pomoc są w menu „Więcej”.
public enum AppTab: String, CaseIterable, Hashable, Sendable, Identifiable {
    case television = "telewizja"
    case accessibility = "udogodnienia"
    case radio
    case favorites = "ulubione"
    case search = "szukaj"

    public var id: String { rawValue }

    /// Krótki napis na pasku zakładek.
    public var title: String {
        switch self {
        case .television: return "Telewizja"
        case .accessibility: return "Udogodnienia"
        case .radio: return "Radio"
        case .favorites: return "Ulubione"
        case .search: return "Szukaj"
        }
    }

    /// Etykieta VoiceOver — pełna nazwa zakładki desktopu, gdy napis jest skrócony.
    public var accessibilityLabel: String {
        switch self {
        case .accessibility: return UIText.tabTitle(.tvAccessibility)
        default: return title
        }
    }

    /// Nazwy, które rozpoznaje Sterowanie głosem: napis z ekranu i pełna nazwa.
    public var userInputLabels: [String] {
        title == accessibilityLabel ? [title] : [title, accessibilityLabel]
    }

    /// Symbol SF Symbols (ikona obok napisu; sama ikona niczego nie przekazuje).
    public var symbolName: String {
        switch self {
        case .television: return "tv"
        case .accessibility: return "captions.bubble"
        case .radio: return "radio"
        case .favorites: return "star"
        case .search: return "magnifyingglass"
        }
    }

    /// Zakładka z wartości argumentu uruchomienia (`PROGRAMISTA_UI_ZAKLADKA`).
    public init?(launchValue: String) {
        self.init(rawValue: launchValue.lowercased())
    }
}
