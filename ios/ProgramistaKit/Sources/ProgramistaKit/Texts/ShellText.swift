import Foundation

/// Teksty szkieletu aplikacji: menu „Więcej” i nagłówki list. Nazwy poleceń menu z desktopu
/// (`gui/main_frame.py`) są dosłowne; pozostałe są nowe.
public enum ShellText {
    // MARK: menu „Więcej”

    /// Nowy: przycisk menu w pasku nawigacji.
    public static let moreMenu = "Więcej"
    /// Menu desktopu „Dane”.
    public static let dataSection = "Dane"
    /// Menu desktopu „Pomoc”.
    public static let helpSection = "Pomoc"
    /// Nowy: ekran „O programie” zamiast „Sprawdź aktualizacje programu…”.
    public static let about = "O programie"

    // MARK: listy przeglądarki ramówek

    /// Nowy: nagłówek listy stacji.
    public static let stationsHeader = "Stacje"
    /// Nowy: nagłówek listy dni.
    public static let daysHeader = "Dni"
    /// Desktop „Programy:” — nagłówek bez dwukropka (dwukropek nie wnosi nic w mowie).
    public static let programsHeader = "Programy"
    /// Desktop „Szczegóły:”.
    public static let detailsHeader = "Szczegóły"
    /// Etykieta wyboru widoku (desktop „Widok:”).
    public static let viewPicker = "Widok"
}
