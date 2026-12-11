import XCTest

/// Wyjątki audytu ekranów menu Pomoc: „Zgłoś błąd lub sugestię” i „O programie” (krok 10;
/// wspólna weryfikacja kroków 8–10).
extension AuditExceptions {
    static let help: [AuditException] = systemTextStyle(
        [
            "Zgłoszenie", "Log", "Tytuł jest wymagany.", "Opis jest wymagany.",
            "Uwaga: e-mail trafi do treści zgłoszenia, więc zobaczy go każdy, komu je wyślesz.",
        ],
        screens: [
            "zglos-blad-formularz", "zglos-blad-formularz-ax5", "zglos-blad-formularz-ciemny",
            "zglos-blad-brak-tytulu", "zglos-blad-brak-opisu", "zglos-blad-gotowe",
        ],
        note: "Zgłoś błąd: nagłówki sekcji, komunikaty walidacji i uwaga o adresie e-mail (zrzut zglos-blad-formularz-ax5)."
    ) + systemTextStyle(
        // Krok 11: bez „Programista na iOS” i „Kto odpowiada za aplikację” (na górze ekranu) —
        // nie miały uwag w żadnym z trzech ostatnich pełnych przebiegów.
        ["Wersje", "Paczki dostawców", "Dane zapisywane na urządzeniu"],
        screens: ["o-programie", "o-programie-ax5", "o-programie-ciemny", "o-programie-prywatnosc"],
        note: "O programie i polityka prywatności: nagłówki sekcji niżej na ekranie; nagłówek ekranu „Programista na iOS” i pierwszy nagłówek polityki przechodzą (zrzut o-programie-ax5)."
    ) + [
        AuditException(
            type: .dynamicType, region: .noElement,
            screens: ["zglos-blad-brak-tytulu", "zglos-blad-brak-opisu", "zglos-blad-gotowe"],
            reason: "Uwaga Dynamic Type bez wskazanego elementu, tylko na formularzu po stuknięciu „Wyślij” (z komunikatem walidacji albo gotowym zgłoszeniem); wszystkie teksty formularza mają style systemowe (zrzut zglos-blad-formularz-ax5). Uwagi z elementem nie są tym wyjątkiem objęte."
        ),
        AuditException(
            type: .dynamicType, region: .anywhere,
            screens: ["zglos-blad-brak-tytulu", "zglos-blad-brak-opisu", "zglos-blad-gotowe"], elementLabel: "Wyślij",
            reason: "Przycisk „Wyślij” (`CommandRowButton`, tekst .body w kolorze etykiety, jak „Spróbuj ponownie”) leży na tych ekranach tuż nad pływającym paskiem zakładek (y 505–529 pt na iPhonie SE), więc przy powiększaniu tekstu przez audyt wchodzi pod pasek i nie da się go zmierzyć — ten sam powód co wyjątek `tv-blad-listy` (krok 7). Przy największym tekście formularz przewija się normalnie (zrzut zglos-blad-formularz-ax5)."
        ),
        AuditException(
            type: .textClipped, region: .anywhere,
            screens: ["zglos-blad-brak-tytulu", "zglos-blad-brak-opisu", "zglos-blad-gotowe"], elementLabel: "Wyślij",
            reason: "Jak uwaga Dynamic Type przycisku „Wyślij” na tych ekranach: przy powiększaniu wchodzi pod pływający pasek zakładek. Przycisk nie ma limitu linii."
        ),
    ]
}
