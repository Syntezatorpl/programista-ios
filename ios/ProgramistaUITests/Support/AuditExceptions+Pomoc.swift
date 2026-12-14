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
        // Krok 26: „Kategoria” to `ChoiceMenu` (krok 20) z dwoma napisami — nazwą i wybraną
        // kategorią, jak „Widok” w Szukaj i „Odstęp” w przypomnieniach.
        ["Kategoria", "Błąd"],
        screens: [
            "zglos-blad-formularz", "zglos-blad-formularz-ciemny",
            "zglos-blad-brak-tytulu", "zglos-blad-brak-opisu", "zglos-blad-gotowe",
        ],
        note: "Krok 26, wybór „Kategoria” z wartością „Błąd” (`ChoiceMenu`, oba napisy w kolorze etykiety, bez limitu linii) — ten sam składnik i ten sam wzorzec co „Widok” w Szukaj (AuditExceptions+Szukaj.swift) i „Odstęp” (AuditExceptions+Reminders.swift); zrzut widok-menu-ax5 pokazuje ten składnik w pełnym powiększeniu, zawinięty bez obcięcia. Przebieg 48690973501 (GitHub, pierwszy pełny w repozytorium publicznym): uwagi w 3 z 3 prób na zglos-blad-formularz, zglos-blad-formularz-ciemny i zglos-blad-brak-tytulu (231 i 331 pt nad paskiem zakładek, więc nie przez pasek), a na zglos-blad-brak-opisu w 2 z 3. Ten sam formularz po stuknięciu „Wyślij” (zglos-blad-brak-opisu, zglos-blad-gotowe) jest objęty, bo uwaga nie zależy od położenia na ekranie i na maszynach CI wraca losowo (2 z 3). Bez zglos-blad-formularz-ax5: przy największym tekście wybór jest poza ekranem w chwili audytu (zrzut zglos-blad-formularz-ax5), a ekran przeszedł bez uwag."
    ) + systemTextStyle(
        // Krok 11: bez „Programista na iOS” i „Kto odpowiada za aplikację” (na górze ekranu) —
        // nie miały uwag w żadnym z trzech ostatnich pełnych przebiegów.
        ["Wersje", "Paczki dostawców", "Dane zapisywane na urządzeniu"],
        screens: ["o-programie", "o-programie-ax5", "o-programie-ciemny", "o-programie-prywatnosc"],
        note: "O programie i polityka prywatności: nagłówki sekcji niżej na ekranie; nagłówek ekranu „Programista na iOS” i pierwszy nagłówek polityki przechodzą (zrzut o-programie-ax5)."
    ) + systemTextStyle(
        // Krok 27: nowy, krótszy tekst o porcie (wersja 0.1.1; `ParagraphRow`, .body, jak dawny
        // „Nieoficjalny port…”, który uwag nie miał).
        ["Port aplikacji Programista na iPhone'a i iPada."],
        screens: ["o-programie", "o-programie-ax5", "o-programie-ciemny"],
        note: "Krok 27, tekst o porcie (`AboutText.portNote`, `ParagraphRow` — ten sam składnik co wiersze wersji tuż pod nim, które przechodzą). Przebieg 48793062788 (GitHub, macos-26-intel, symulator x86_64): uwaga „partially unsupported” w 3 z 3 prób na o-programie (rama 16,163,343x72, tekst w dwóch wierszach), a ten sam tekst w tym samym rozmiarze na o-programie-ciemny przeszedł bez uwag; zrzut o-programie-ax5 pokazuje go w pełnym powiększeniu, w czterech wierszach, bez obcięcia, a zrzut o-programie-ciemny — w całości. Przebieg 48802955909 (ten sam kod aplikacji): o-programie z wyjątkiem bez innych uwag, o-programie-ciemny znów bez uwag, a o-programie-ax5 — który w 48793062788 przeszedł — tym razem z tą samą uwagą w 3 z 3 prób (rama 16,270,343x279, 34 pt nad paskiem zakładek: przy powiększaniu przez audyt tekst wchodzi pod pasek). Uwaga przychodzi i znika na tych samych ekranach przy tym samym kodzie, więc wyjątek obejmuje wszystkie trzy, jak nagłówki „Wersje” i „Paczki dostawców” wyżej."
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
        AuditException(
            type: .contrast, region: .anywhere, screens: ["zglos-blad-gotowe"], elementLabel: "Błąd",
            reason: "Krok 26: wybrana kategoria „Błąd” (`ChoiceMenu`, kolor etykiety) na formularzu przewiniętym do „Wyślij” leży u góry ekranu (rama 290,98 w przebiegu 48690973501, 3 z 3 prób), tuż pod szklanym przyciskiem „Więcej” systemowego paska nawigacji, w górnej strefie wygaszania treści iOS 26 (scroll edge effect): audyt mierzy kontrast na tle przejścia. Napis leży poza 24-punktową strefą ogólnego wyjątku `belowNavigationBar`. Ten sam napis niżej na ekranie (zglos-blad-formularz y 332, zglos-blad-brak-tytulu y 232, zglos-blad-brak-opisu y 137, także w trybie ciemnym) i „Kategoria” w tym samym wierszu, z lewej, przechodzą audyt kontrastu."
        ),
        AuditException(
            type: .textClipped, region: .anywhere, screens: ["o-programie-prywatnosc"], elementLabel: "Dane zapisywane na urządzeniu",
            reason: "Krok 28 (przebieg na Macu): nagłówek sekcji polityki prywatności (`SectionHeader`, styl systemowy, bez limitu linii) leży tuż nad pływającym paskiem zakładek (rama 16,499,343x40, 44 pt nad paskiem — o 4 pt poza strefą ogólnego `overTabBar`), więc przy powiększaniu tekstu przez audyt wchodzi pod pasek — ten sam powód co „Wyślij” wyżej. Ten sam nagłówek ma już wyjątek Dynamic Type (wyżej, „O programie i polityka prywatności”). Lokalny Mac z Intelem (Xcode 26.5, symulator iOS 26.5, 2026-12-13): uwaga w 3 z 3 prób w pełnym przebiegu na 2dfda2d i ponownie w 3 z 3 w osobnym przebiegu test04. Zrzut o-programie-prywatnosc-ax5 (test05, od kroku 28) pokazuje nagłówek przy największym tekście w czterech wierszach, w całości, bez obcięcia; zrzut o-programie-prywatnosc-ciemny — w zwykłym rozmiarze, nad paskiem zakładek."
        ),
    ]
}
