import Foundation

/// Krok 8: teksty ekranu „Teraz w TV” (`gui/now_tv_dialog.py`, przycisk w `TvTab`
/// w `gui/schedule_tabs.py`). Teksty z desktopu są dosłowne; nowe — oznaczone „Nowy”.
public enum NowTvText {
    /// Tytuł okna i nazwa przycisku „Teraz w TV”.
    public static let title = UIText.nowTvTitle

    /// Desktop: podpowiedź przycisku „Teraz w TV” w zakładce Telewizja (podpowiedź VoiceOver
    /// wiersza na ekranie głównym Telewizji).
    public static let entryHint = "Pokaż programy emitowane teraz i rozpoczynające się za chwilę"

    /// Desktop: tekst nad listą.
    public static let description = UIText.nowTvDescription

    /// Nowy: kolumny „Od” i „Do” na ekranie: „19:30–20:05” (VoiceOver czyta zakres słowami
    /// z etykiety wiersza: „od 19:30 do 20:05”).
    public static func timeColumn(start: ClockTime?, end: ClockTime?) -> String {
        if let start, let end {
            return "\(start.text)–\(end.text)"
        }
        return VoiceOverLabels.timeRange(start: start, end: end)
    }
}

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
