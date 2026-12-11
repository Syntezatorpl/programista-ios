import Foundation

/// Teksty ekranów Programów archiwalnych (krok 10; `ArchiveTab` w `gui/schedule_tabs.py`).
/// Teksty desktopu są dosłowne; „nowy” — dla iOS, bo drzewo desktopu zamieniono
/// na nawigację w głąb (rok → miesiąc → dzień → stacja → programy → szczegóły).
public enum ArchiveText {
    /// Adaptacja „Wybierz: Rok → Miesiąc → Dzień → Stacja”: strzałki VoiceOver czyta
    /// na głos („strzałka w prawo”), więc kolejność poziomów jest zdaniem.
    public static let hint = "Wybierz rok, potem miesiąc, dzień i stację."
    /// Nowy: nagłówek listy lat.
    public static let yearsHeader = "Lata"
    /// Nowy: nagłówek listy miesięcy.
    public static let monthsHeader = "Miesiące"
    /// Nagłówek listy dni (jak w przeglądarce ramówek).
    public static let daysHeader = ShellText.daysHeader
    /// Nagłówek listy stacji (jak w przeglądarce ramówek).
    public static let stationsHeader = ShellText.stationsHeader
    /// Nagłówek listy programów (desktop „Programy:”).
    public static let programsHeader = ShellText.programsHeader
    /// Ładowanie lat — „Ładowanie…” desktopu.
    public static let loadingYears = UIText.loading

    /// Nowy: tytuł ekranu miesięcy roku, „Rok 1995” (desktop: wiersz „1995” w drzewie).
    public static func yearTitle(_ year: Int) -> String {
        "Rok \(year)"
    }
}
