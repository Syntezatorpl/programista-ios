import Foundation

/// Teksty formularza „Zgłoś błąd lub sugestię” (krok 10; `FeedbackDialog` w
/// `gui/feedback_dialog.py`). Pola i przyciski desktopu są w `UIText` (krok 5);
/// tu są teksty nowe, bo zgłoszenie idzie przez systemowy arkusz udostępniania,
/// a nie do usługi Sygnalista autora (PLAN.md, sekcja 5: zamiennik).
public enum FeedbackText {
    /// Nowy: opis działania formularza na początku ekranu.
    public static let intro =
        "Po naciśnięciu Wyślij aplikacja przygotuje zgłoszenie i otworzy systemowy arkusz udostępniania. Wybierz w nim aplikację, na przykład Mail."
    /// Adaptacja ostrzeżenia desktopu „Uwaga: jeśli wpiszesz e-mail, będzie publiczny
    /// w zgłoszeniu na GitHub.” — zgłoszenie z portu nie trafia na GitHub.
    public static let emailNote = "Uwaga: e-mail trafi do treści zgłoszenia, więc zobaczy go każdy, komu je wyślesz."
    /// Krok 17 (punkt 76 testu na telefonie, propozycja właściciela): pola wymagane
    /// oznaczone słowem — na ekranie i dla VoiceOver; desktop: „Tytuł:” i „Opis:”.
    public static let titleField = "\(UIText.feedbackTitleField) (wymagane)"
    public static let descriptionField = "\(UIText.feedbackDescriptionField) (wymagane)"
    /// Desktop: nazwa dostępna pola ścieżki logu „Plik logu” (z przyciskiem „Wybierz…”).
    public static let logFilePicker = "Plik logu"
    /// Nowy: arkusz udostępniania ukończony (desktop po wysłaniu: „Wysłano zgłoszenie.”;
    /// aplikacja nie wie, czy wybrana aplikacja już je wysłała).
    public static let shared = "Zgłoszenie przekazano do wybranej aplikacji."
    /// Nowy.
    public static let shareUnavailable = "Nie udało się otworzyć arkusza udostępniania. Spróbuj ponownie."
    /// Nowy: nagłówek sekcji kategorii i pól.
    public static let reportHeader = "Zgłoszenie"
    /// Nowy: nagłówek sekcji „Dołącz log”.
    public static let logHeader = "Log"

    /// Nowy: plik logu jako dzień i godzina uruchomienia, np. „Dziś, wtorek, 8 grudnia, 12:00”
    /// (nazwa `programista-RRRRMMDD-GGMMSS.log`; inna nazwa zostaje bez zmian).
    public static func logFileLabel(name: String, today: CalendarDay) -> String {
        let prefix = "programista-"
        guard name.hasPrefix(prefix) else { return name }
        let rest = Array(name.dropFirst(prefix.count))
        guard rest.count >= 15, rest[8] == "-" else { return name }
        let date = String(rest[0..<8])
        let time = String(rest[9..<15])
        guard isDigits(date), isDigits(time),
              let year = Int(date.prefix(4)),
              let month = Int(date.dropFirst(4).prefix(2)),
              let dayNumber = Int(date.suffix(2)),
              let day = CalendarDay(year: year, month: month, day: dayNumber)
        else {
            return name
        }
        return "\(DayLabels.label(for: day, today: today)), \(time.prefix(2)):\(time.dropFirst(2).prefix(2))"
    }

    /// Same cyfry ASCII 0–9 (bez innych cyfr Unicode).
    private static func isDigits(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { $0.value >= 48 && $0.value <= 57 }
    }
}
