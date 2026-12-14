import XCTest

/// Wyjątki audytu ekranów menu Pomoc: „Zgłoś błąd lub sugestię” i „O programie”.
extension AuditExceptions {
    static let help: [AuditException] =
        systemTextStyle(
            "zglos-blad", ["Zgłoszenie", "Kategoria"], screens: ["zglos-blad-formularz"],
            note: "Formularz zgłoszenia: nagłówek sekcji i nazwa wyboru „Kategoria” (zrzut zglos-blad-formularz-ax5)."
        )
        + choiceMenuValue(
            "zglos-blad", ["Błąd"], screens: ["zglos-blad-formularz"],
            note: "„Kategoria” z wartością „Błąd” na formularzu zgłoszenia, ponad 200 pt nad paskiem zakładek, więc nie przez pasek. Przy największym tekście wybór jest poza ekranem w chwili audytu (zrzut zglos-blad-formularz-ax5)."
        )
        + systemTextStyle(
            "o-programie", ["Paczki dostawców", "Dane zapisywane na urządzeniu"],
            screens: ["o-programie", "o-programie-prywatnosc"],
            note: "O programie i polityka prywatności: nagłówki sekcji niżej na ekranie; nagłówek ekranu „Programista na iOS” i pierwszy nagłówek polityki przechodzą (zrzut o-programie-ax5)."
        )
        + nearTabBar(
            "o-programie-prywatnosc", "Dane zapisywane na urządzeniu", screens: ["o-programie-prywatnosc"],
            types: [.textClipped],
            reason: "Nagłówek sekcji polityki prywatności (`SectionHeader`, styl systemowy, bez limitu linii) leży tuż nad pływającym paskiem zakładek (rama 16,499,343x40, 44 pt nad paskiem — o 4 pt poza strefą ogólnego wyjątku `overTabBar`), więc przy powiększaniu tekstu przez audyt wchodzi pod pasek. Ten sam nagłówek ma wyjątek Dynamic Type (wyżej). Zrzut o-programie-prywatnosc-ax5 pokazuje nagłówek przy największym tekście w czterech wierszach, w całości, bez obcięcia; zrzut o-programie-prywatnosc-ciemny — w zwykłym rozmiarze, nad paskiem zakładek."
        )
}
