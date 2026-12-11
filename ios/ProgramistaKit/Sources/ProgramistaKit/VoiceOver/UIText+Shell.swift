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

    /// Tytuł ekranu głównego zakładki (nazwy zakładek desktopu).
    public var screenTitle: String {
        switch self {
        case .television: return UIText.tabTitle(.tv)
        case .accessibility: return UIText.tabTitle(.tvAccessibility)
        case .radio: return UIText.tabTitle(.radio)
        case .favorites: return UIText.tabTitle(.favorites)
        case .search: return UIText.searchTabTitle
        }
    }

    /// Zakładka z wartości argumentu uruchomienia (`PROGRAMISTA_UI_ZAKLADKA`).
    public init?(launchValue: String) {
        self.init(rawValue: launchValue.lowercased())
    }
}

/// Teksty szkieletu aplikacji (krok 7): menu „Więcej”, nagłówki list i ekrany zastępcze
/// funkcji z kroków 8–10. Nazwy poleceń menu z desktopu (`gui/main_frame.py`) są
/// dosłowne; pozostałe są nowe. Kroki 8–10 dopisują swoje teksty w osobnych plikach
/// `UIText+<Funkcja>.swift`, żeby nie zmieniać tych samych linii.
public enum ShellText {
    // MARK: menu „Więcej” (PLAN.md, sekcja 5)

    /// Nowy: przycisk menu w pasku nawigacji.
    public static let moreMenu = "Więcej"
    /// Menu desktopu „Dane”.
    public static let dataSection = "Dane"
    /// Menu desktopu „Pomoc”.
    public static let helpSection = "Pomoc"
    /// Odśwież (F5): odświeżenie bez pomijania cache.
    public static let refresh = UIText.refresh
    /// Wymuś odświeżenie (Ctrl+R).
    public static let forceRefresh = UIText.forceRefresh
    public static let updateProviders = UIText.updateProviders
    public static let clearCache = UIText.clearCache
    /// Adaptacja „Zgłoś błąd / sugestię…”: ukośnik byłby czytany na głos, a zgłoszenie
    /// trafia do osoby utrzymującej port (jak tytuł formularza `UIText.feedbackTitle`).
    public static let feedback = UIText.feedbackTitle
    /// Nowy (PLAN.md, sekcja 5: ekran „O programie” zamiast „Sprawdź aktualizacje programu…”).
    public static let about = "O programie"
    public static let archive = UIText.archiveTabTitle
    /// Desktop: przycisk „Teraz w TV” w zakładce Telewizja.
    public static let nowTv = UIText.nowTvTitle

    // MARK: listy przeglądarki ramówek

    /// Nowy: nagłówek listy stacji.
    public static let stationsHeader = "Stacje"
    /// Nowy: nagłówek listy dni.
    public static let daysHeader = "Dni"
    /// Desktop „Programy:” — nagłówek bez dwukropka (dwukropek nie wnosi nic w mowie).
    public static let programsHeader = "Programy"
    /// Desktop „Szczegóły:”.
    public static let detailsHeader = "Szczegóły"
    /// Nowy: nagłówek sekcji wyboru widoku.
    public static let viewHeader = "Widok"
    /// Etykieta wyboru widoku (desktop „Widok:”).
    public static let viewPicker = "Widok"
}
