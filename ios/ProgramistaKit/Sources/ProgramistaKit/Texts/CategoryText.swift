import Foundation

/// Krok 8: teksty widoku „wg kategorii” Telewizji (`TvTab` w `gui/schedule_tabs.py`).
public enum CategoryText {
    /// Nowy: nagłówek listy kategorii na ekranie głównym Telewizji (desktop: węzły
    /// pierwszego poziomu drzewa „Nawigacja:”).
    public static let categoriesHeader = "Kategorie"

    /// Desktop: pole wyboru „Pokaż tylko programy na żywo” (bez znaku skrótu „&”).
    public static let liveOnlyToggle = UIText.liveOnlyToggle

    /// Desktop: podpowiedź pola wyboru.
    public static let liveOnlyHint = UIText.liveOnlyHint

    /// Desktop: komunikat po pobraniu pustej listy transmisji na żywo.
    public static let noLiveBroadcasts = "Teleman.pl nie zwrócił transmisji na żywo."

    /// Nowy: liczba stacji pod nazwą kategorii na ekranie: „3 stacje”.
    public static func stationCount(_ count: Int) -> String {
        PolishPlural.nominative(count, .station)
    }
}
