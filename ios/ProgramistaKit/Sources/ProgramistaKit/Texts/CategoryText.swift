import Foundation

/// Teksty widoku „wg kategorii” Telewizji (`TvTab` w `gui/schedule_tabs.py`).
public enum CategoryText {
    /// Nowy: nagłówek listy kategorii na ekranie głównym Telewizji (desktop: węzły
    /// pierwszego poziomu drzewa „Nawigacja:”).
    public static let categoriesHeader = "Kategorie"

    /// Desktop: komunikat po pobraniu pustej listy transmisji na żywo.
    public static let noLiveBroadcasts = "Teleman.pl nie zwrócił transmisji na żywo."

    /// Nowy: liczba stacji pod nazwą kategorii na ekranie: „3 stacje”.
    public static func stationCount(_ count: Int) -> String {
        PolishPlural.nominative(count, .station)
    }
}
