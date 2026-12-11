import XCTest

/// Wyjątki audytu ekranów przypomnień (krok 16b). Każdy wpis pochodzi z przebiegu, w którym
/// uwaga wróciła w 3 z 3 prób (przebieg 25, Codemagic), i dotyczy konkretnej etykiety na
/// konkretnych ekranach. Wszystkie to uwagi Dynamic Type „partially unsupported” dla tekstu
/// w stylach systemowych bez ograniczeń (`SectionHeader`, `Text`, `CommandRowButton`, natywny
/// `Picker`), z tym samym wzorcem co wyjątki kroków 8–11 (`AuditExceptions+TekstSystemowy.swift`):
/// element leży w dolnej części ekranu (odstęp od paska zakładek w logu `do-paska-zakladek`),
/// a powiększanie tekstu przez audyt spycha go pod pasek albo poza ekran. Zrzuty przy AX5
/// (`przypomnienia-*-ax5`, `RemindersScreensTests.test10`) pokazują te teksty w pełnym
/// powiększeniu.
extension AuditExceptions {
    /// Ekrany szczegółów programu z sekcją „Przypomnienie” (kroki 7–9 i 16b): sekcja jest pod
    /// opisem, więc na iPhonie SE leży 20–90 pt nad paskiem zakładek.
    static let reminderDetailsScreens = [
        "tv-szczegoly", "kategorie-szczegoly", "szukaj-szczegoly", "udogodnienia-szczegoly", "radio-szczegoly",
        "teraz-w-tv-szczegoly", "przypomnienia-szczegoly", "przypomnienia-szczegoly-niedostepne",
    ]

    static let reminders: [AuditException] =
        systemTextStyle(
            [
                "Przypomnienie", "Bez przypomnienia.",
                "Przypomnienie niedostępne: program jest emitowany teraz.",
                "Przypomnienie niedostępne: emisja już minęła.",
            ],
            screens: reminderDetailsScreens,
            note: "Szczegóły programu: nagłówek i stan sekcji „Przypomnienie” (przebieg 25: tv-szczegoly 91 i 19 pt, przypomnienia-szczegoly 91 i 39 pt nad paskiem zakładek)."
        )
        + systemTextStyle(
            ["Przypomnienie", "Przypomnienie niedostępne: program jest emitowany teraz."],
            screens: ["tv-szczegoly-ciemny"],
            note: "Krok 26: wariant ciemny ekranu tv-szczegoly (AccessibilitySettingsTests.test02). Przebieg 48690973501 (GitHub): te same uwagi co na jasnym, 3 z 3 prób, 91 i 19 pt nad paskiem zakładek; zrzut tv-szczegoly-ciemny pokazuje sekcję bez obcięcia. Jedyny inny audytowany wariant ekranów tej listy, tv-szczegoly-ax5, przeszedł bez uwag (przy AX5 sekcja jest pod paskiem zakładek, zrzut tv-szczegoly-opis-ax5), więc wyjątku nie ma."
        )
        + systemTextStyle(
            ["Załadowano programy: 3. Emitowane teraz: 2.", "Teraz, 2 programy", "Za chwilę, 1 program"],
            screens: ["przypomnienia-teraz-w-tv"],
            note: "Teraz w TV z przypomnieniem: te same teksty i ten sam wyjątek co na ekranie teraz-w-tv (AuditExceptions+TerazWTV.swift)."
        )
        + systemTextStyle(
            ["Jutro, środa, 9 grudnia"],
            screens: ["przypomnienia-lista", "przypomnienia-lista-ciemny", "przypomnienia-lista-ax5"],
            note: "Lista przypomnień: nagłówek drugiego dnia (przebiegi 25 i 26: 64 pt nad paskiem zakładek, także w trybie ciemnym); nagłówek pierwszego dnia wyżej przechodzi."
        )
        + systemTextStyle(
            [
                "Powtórzenia", "Odstęp", "Przypomnienia o 19:20 i 19:30.", "Przypomnienia o 19:15 i 19:25.",
                "Przypomnienie o 19:15.",
            ],
            screens: ["przypomnienia-arkusz", "przypomnienia-arkusz-ciemny", "przypomnienia-arkusz-ax5"],
            note: "Arkusz „Przypomnienie”: nagłówek sekcji, wybór odstępu i podsumowanie w dolnej części arkusza (przebieg 25: 174, 86 i -16 pt, przebieg 26 w trybie ciemnym: 174 i 35 pt względem paska zakładek ekranu pod arkuszem); nagłówki wyżej przechodzą, zrzuty przypomnienia-arkusz-ax5 i -dol-ax5 pokazują pełne powiększenie."
        )
        + systemTextStyle(
            ["2 minuty", "5 minut", "10 minut", "15 minut", "30 minut", "godzinę"],
            screens: [
                "przypomnienia-arkusz", "przypomnienia-arkusz-ciemny", "przypomnienia-arkusz-ax5",
                "przypomnienia-ustawienia", "przypomnienia-ustawienia-ciemny", "przypomnienia-ustawienia-ax5",
                "przypomnienia-ustawienia-dol-ax5", "przypomnienia-ustawienia-dol-ciemny",
            ],
            note: "Krok 20: „Odstęp” to `ChoiceMenu` (jak „Widok”) z dwoma napisami — nazwą i wybranym odstępem. Przebieg 30: drugi napis („10 minut”) w 3 z 3 prób na przypomnienia-arkusz, 75 pt nad paskiem zakładek ekranu pod arkuszem — ten sam wzorzec co drugi napis „Widok” w Szukaj (krok 19, AuditExceptions+Szukaj.swift)."
        )
        + systemTextStyle(
            ["Otwórz Ustawienia"],
            screens: ["przypomnienia-ustawienia-odmowa"],
            note: "Ustawienia powiadomień przy odmowie: przycisk `CommandRowButton` (ten sam składnik co „Spróbuj ponownie”, który na innych ekranach przechodzi); uwaga w 3 z 3 prób w przebiegu 25."
        )
}
