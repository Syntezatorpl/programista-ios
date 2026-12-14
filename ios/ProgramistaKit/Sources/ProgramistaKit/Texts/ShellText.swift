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
    /// Odśwież: odświeżenie bez pomijania cache.
    public static let refresh = UIText.refresh
    /// Wymuś odświeżenie: z pominięciem cache.
    public static let forceRefresh = UIText.forceRefresh
    public static let updateProviders = UIText.updateProviders
    public static let clearCache = UIText.clearCache
    /// Adaptacja „Zgłoś błąd / sugestię…”: ukośnik byłby czytany na głos, a zgłoszenie
    /// trafia do osoby utrzymującej port (jak tytuł formularza `UIText.feedbackTitle`).
    public static let feedback = UIText.feedbackTitle
    /// Nowy: ekran „O programie” zamiast „Sprawdź aktualizacje programu…”.
    public static let about = "O programie"
    public static let archive = UIText.archiveTabTitle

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
