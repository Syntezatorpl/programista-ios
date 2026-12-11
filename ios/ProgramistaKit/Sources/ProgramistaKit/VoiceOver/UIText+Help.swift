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

/// Wiersz wyboru pliku logu w formularzu zgłoszenia.
public struct LogFileRow: Identifiable, Hashable, Sendable {
    public let file: LogFileInfo
    /// „Dziś, wtorek, 8 grudnia, 12:00”.
    public let label: String

    public var id: String { file.path }

    public init(file: LogFileInfo, today: CalendarDay) {
        self.file = file
        self.label = FeedbackText.logFileLabel(name: file.name, today: today)
    }
}

/// Teksty ekranu „O programie” (krok 10). Ekran zastępuje „Sprawdź aktualizacje
/// programu…” desktopu (PLAN.md, sekcja 5: iOS nie pozwala aplikacji instalować
/// własnych aktualizacji), więc wszystkie teksty są nowe.
public enum AboutText {
    public static let title = ShellText.about
    public static let appName = "Programista na iOS"
    /// Od wersji 0.1.1 bez „Nieoficjalny … nie wydaje ani nie wspiera”: autor wersji na komputery
    /// zgodził się na port i jego udostępnienie (docs/ios/PLAN.md, 6.4; brzmienie — decyzja
    /// właściciela z 2026-12-11).
    public static let portNote = "Port aplikacji Programista na iPhone'a i iPada."
    public static let versionsHeader = "Wersje"
    public static let packsHeader = DataMenuText.packsHeader
    /// Zamiennik „Sprawdź aktualizacje programu…”.
    public static let updatesNote =
        "Aplikacja na iOS nie może sama się aktualizować. Nową wersję instaluje się tak samo jak pierwszą: przez Sideloadly albo TestFlight."
    public static let packsNote = "Paczki dostawców aktualizuje polecenie Aktualizuj dostawców w menu Więcej."
    public static let authorHeader = "Autor i podziękowania"
    public static let author = "Autor oryginalnej aplikacji Programista: Michał Dziwisz."
    /// Autor aplikacji na iOS i informacja o Claude (wersja 0.1.1; brzmienie — decyzja
    /// właściciela z 2026-12-11). Bez danych kontaktowych: adres jest tylko w polityce prywatności.
    public static let iosAuthor =
        "Aplikację na iOS przygotował Adrian Potrzebowski z użyciem Claude, asystenta AI firmy Anthropic."
    public static let thanksAuthor =
        "Dziękujemy autorowi za udostępnienie kodu na licencji MIT. Paczki dostawców, z których korzysta aplikacja, pochodzą z jego repozytorium."
    public static let thanksBeeWare =
        "Dziękujemy projektowi BeeWare za Python-Apple-support, dzięki któremu Python działa na iOS."
    public static let licensesHeader = "Licencje"
    /// Wiersz otwierający pełny tekst licencji oryginału (plik `LICENSE`).
    public static let programistaLicenseRow = "Programista, licencja MIT, pełny tekst"
    public static let programistaLicenseTitle = "Licencja MIT"
    public static let licensesNote = "Pełne teksty licencji bibliotek Pythona są dołączone do aplikacji."
    public static let providersLicenseNote =
        "Paczki dostawców nie mają pliku licencji. Aplikacja pobiera je z serwera autora, tak jak wersja na komputery."
    public static let logHeader = "Plik logu"
    public static let showLog = "Pokaż log"
    public static let shareLog = "Udostępnij log"
    public static let noLog = "Brak pliku logu."
    public static let logTitle = "Log"
    public static let logEmpty = "Plik logu jest pusty."
    public static let logReadError = "Nie udało się odczytać pliku logu."
    public static let privacyRow = "Polityka prywatności"
    public static let privacyTitle = "Polityka prywatności"

    /// „Aplikacja: wersja 0.0.4, kompilacja 5”.
    public static func appVersionRow(version: String, build: String?) -> String {
        guard let build = VoiceOverLabels.cleaned(build), build != version else {
            return "Aplikacja: wersja \(version)"
        }
        return "Aplikacja: wersja \(version), kompilacja \(build)"
    }

    /// „Rdzeń z wersji na komputery: 0.2.0”.
    public static func coreVersionRow(_ version: String) -> String {
        "Rdzeń z wersji na komputery: \(version)"
    }

    /// „Python 3.13.18”.
    public static func pythonRow(_ version: String) -> String {
        "Python \(version)"
    }

    /// „Bieżący log: Dziś, wtorek, 8 grudnia, 12:00”.
    public static func currentLogRow(_ label: String) -> String {
        "Bieżący log: \(label)"
    }

    /// Podsumowanie podglądu logu: „Liczba wierszy: 12.” albo, gdy pokazano tylko końcówkę,
    /// „Końcówka pliku: 300 z 1250 wierszy.”.
    public static func logSummary(shown: Int, total: Int) -> String {
        shown < total ? "Końcówka pliku: \(shown) z \(total) wierszy." : "Liczba wierszy: \(total)."
    }
}

extension CountedNoun {
    /// „1 wiersz”, „2 wiersze”, „5 wierszy” (podgląd logu, krok 10).
    public static let line = CountedNoun(one: "wiersz", few: "wiersze", many: "wierszy")
}
