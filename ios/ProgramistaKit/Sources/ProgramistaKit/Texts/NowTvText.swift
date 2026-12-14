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
