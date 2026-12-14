import XCTest

/// Wyjątki audytu ekranów przypomnień. Wszystkie to uwagi Dynamic Type „partially unsupported”
/// dla tekstu w stylach systemowych bez ograniczeń (`SectionHeader`, `Text`, `CommandRowButton`,
/// `ChoiceMenu`), które wracały w każdej próbie audytu: element leży w dolnej części ekranu
/// (odstęp od paska zakładek w logu `do-paska-zakladek`), a powiększanie tekstu przez audyt
/// spycha go pod pasek albo poza ekran. Zrzuty przy AX5 (`przypomnienia-*-ax5`,
/// `RemindersScreensTests.test10`) pokazują te teksty w pełnym powiększeniu.
extension AuditExceptions {
    /// Ekrany szczegółów programu z sekcją „Przypomnienie”: sekcja jest pod opisem, więc na
    /// iPhonie SE leży 20–90 pt nad paskiem zakładek.
    static let reminderDetailsScreens = [
        "tv-szczegoly", "kategorie-szczegoly", "szukaj-szczegoly", "udogodnienia-szczegoly", "radio-szczegoly",
        "teraz-w-tv-szczegoly", "przypomnienia-szczegoly",
    ]

    static let reminders: [AuditException] =
        systemTextStyle(
            "szczegoly",
            [
                "Przypomnienie", "Bez przypomnienia.",
                "Przypomnienie niedostępne: program jest emitowany teraz.",
                "Przypomnienie niedostępne: emisja już minęła.",
            ],
            screens: reminderDetailsScreens,
            note: "Szczegóły programu: nagłówek i stan sekcji „Przypomnienie” (tv-szczegoly: 91 i 19 pt, przypomnienia-szczegoly: 91 i 39 pt nad paskiem zakładek)."
        )
        + systemTextStyle(
            "przypomnienia-lista", ["Jutro, środa, 9 grudnia"], screens: ["przypomnienia-lista"],
            note: "Lista przypomnień: nagłówek drugiego dnia (64 pt nad paskiem zakładek); nagłówek pierwszego dnia wyżej przechodzi."
        )
        + systemTextStyle(
            "przypomnienia-arkusz", ["Powtórzenia", "Odstęp", "Przypomnienia o 19:20 i 19:30."],
            screens: ["przypomnienia-arkusz"],
            note: "Arkusz „Przypomnienie”: nagłówek sekcji, nazwa wyboru odstępu i podsumowanie w dolnej części arkusza (174, 86 i -16 pt względem paska zakładek ekranu pod arkuszem); nagłówki wyżej przechodzą, zrzuty przypomnienia-arkusz-ax5 i -dol-ax5 pokazują pełne powiększenie."
        )
        + choiceMenuValue(
            "przypomnienia-arkusz", ["10 minut"], screens: ["przypomnienia-arkusz"],
            note: "„Odstęp” w arkuszu „Przypomnienie”, 75 pt nad paskiem zakładek ekranu pod arkuszem."
        )
        + systemTextStyle(
            "przypomnienia-ustawienia-odmowa", ["Otwórz Ustawienia"], screens: ["przypomnienia-ustawienia-odmowa"],
            note: "Ustawienia powiadomień przy odmowie: przycisk `CommandRowButton` (ten sam składnik co „Spróbuj ponownie”, który na innych ekranach przechodzi)."
        )
}
