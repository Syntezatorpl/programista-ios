import XCTest

/// Wyjątki audytu zakładki Szukaj.
extension AuditExceptions {
    /// Ekrany wyników wyszukiwania z wyborem „Widok”, nagłówkiem wyników i podpowiedzią.
    static let searchScreens = [
        "szukaj-wyniki", "szukaj-wg-dni", "szukaj-wiecej", "szukaj-wiecej-blad", "szukaj-blad",
        "szukaj-bez-sieci", "szukaj-bez-sieci-brak-wynikow",
    ]

    static let search: [AuditException] =
        systemTextStyle(
            "szukaj",
            ["Widok", "Pokaż więcej", "Wyniki: 0", "Wyszukiwanie online (jeśli dostępne) z fallbackiem na lokalny cache."],
            screens: searchScreens,
            note: "Szukaj: nazwa wyboru „Widok”, „Pokaż więcej”, nagłówek wyników i podpowiedź (zrzut szukaj-wyniki-ax5)."
        )
        + choiceMenuValue(
            "szukaj", ["wg kanałów", "wg dni"], screens: searchScreens,
            note: "Wybrany widok wyników „Widok” (zrzuty tv-wg-kanalow-ax5 i szukaj-wyniki-ax5)."
        )
        + systemTextStyle(
            "szukaj-bez-sieci", ["TVP 1 (Telewizja)", "TVP 1 (TV z udogodnieniami)", "1 wynik"],
            screens: ["szukaj-bez-sieci"],
            note: "Wiersze stacji w wynikach z pobranych danych (nazwa i liczba wyników, tekst .body). Te same wiersze tym samym widokiem na ekranie wyników online (szukaj-wyniki) przechodzą audyt, a zrzut szukaj-wyniki-ax5 pokazuje je w pełnym powiększeniu. Uwaga „unsupported” pojawia się, gdy lista wyników leży niżej na ekranie i wiersze są 36–56 pt nad paskiem zakładek."
        )
        + noElement(
            "szukaj-bez-sieci", screens: ["szukaj-bez-sieci"], types: [.dynamicType, .textClipped],
            reason: "Uwaga Dynamic Type albo o obciętym tekście bez wskazanego elementu, tylko na ekranie wyników z pobranych danych; wszystkie teksty tego ekranu mają style systemowe, wiersze nie mają limitu linii, a te same wiersze na ekranie wyników online przechodzą audyt. Zrzut szukaj-wyniki-ax5 pokazuje wyniki zawinięte bez obcięcia."
        )
        + nearTabBar(
            "szukaj-blad", "Spróbuj ponownie", screens: ["szukaj-blad"],
            reason: "Ten sam przycisk (`RetryButton`) co na ekranie błędu listy stacji Telewizji (wyjątek `tv-blad-listy`): wyżej na ekranie przechodzi audyt, a tu leży nisko (pod wierszem stanu i nagłówkiem wyników), więc przy powiększaniu tekstu przez audyt wchodzi pod pływający pasek zakładek. Przycisk nie ma limitu linii."
        )
}
