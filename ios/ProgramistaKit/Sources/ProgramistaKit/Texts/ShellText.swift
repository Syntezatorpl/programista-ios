import Foundation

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
