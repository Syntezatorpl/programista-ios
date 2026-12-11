import XCTest

/// Wyjątki audytu zakładki Szukaj (krok 9; wspólna weryfikacja kroków 8–10).
extension AuditExceptions {
    static let search: [AuditException] = systemTextStyle(
        [
            // Krok 11: bez „Wyniki: 100” i „Wyniki: 104” — nie wróciły w żadnym z czterech
            // ostatnich pełnych przebiegów. „Wyniki: 2” (ekran szukaj-bez-sieci, lista przewinięta
            // przez test) też nie wracał w trzech, ale w pełnym przebiegu 12 kroku 11 był
            // w 3 z 3 prób — wyjątek przywrócony.
            "Widok", "Pokaż więcej", "Wyniki: 0", "Wyniki: 2",
            "Wyszukiwanie online (jeśli dostępne) z fallbackiem na lokalny cache.",
            // Krok 19: „Widok” to `Menu` z dwoma napisami — nazwą i wybranym widokiem. Przebieg 22:
            // drugi napis w 3 z 3 prób na szukaj-wg-dni i szukaj-wiecej-blad (jak „Widok” wyżej),
            // a ten sam składnik w Telewizji i Ulubionych przechodzi; zrzuty widok-menu-ax5
            // i szukaj-wyniki-ax5 pokazują go w pełnym powiększeniu.
            "wg kanałów", "wg dni",
        ],
        screens: [
            "szukaj-wyniki", "szukaj-wyniki-ax5", "szukaj-wyniki-ciemny", "szukaj-wg-dni", "szukaj-wiecej",
            "szukaj-wiecej-blad", "szukaj-blad", "szukaj-bez-sieci", "szukaj-bez-sieci-brak-wynikow",
        ],
        note: "Szukaj: etykieta wyboru „Widok” i wybrany widok („wg kanałów”, „wg dni”), „Pokaż więcej”, nagłówek wyników i podpowiedź (zrzut szukaj-wyniki-ax5)."
    ) + [
        AuditException(
            type: .dynamicType, region: .anywhere, screens: ["szukaj-bez-sieci"], elementLabel: "TVP 1 (Telewizja)",
            detail: "font sizes are unsupported",
            reason: "Wiersz stacji w wynikach (tekst .body). Te same wiersze tym samym widokiem na ekranie wyników online (szukaj-wyniki) przechodzą audyt Dynamic Type bez uwag, a zrzut szukaj-wyniki-ax5 pokazuje je w pełnym powiększeniu. Na ekranie wyników z pobranych danych audyt na Codemagic zgłasza je jako nieskalujące się."
        ),
        AuditException(
            type: .dynamicType, region: .anywhere, screens: ["szukaj-bez-sieci"], elementLabel: "TVP 1 (TV z udogodnieniami)",
            detail: "font sizes are unsupported",
            reason: "Jak „TVP 1 (Telewizja)”: ten sam widok wiersza przechodzi audyt na ekranie wyników online (szukaj-wyniki); tu leży nisko, nad paskiem zakładek."
        ),
        AuditException(
            type: .dynamicType, region: .noElement, screens: ["szukaj-bez-sieci"],
            reason: "Uwaga Dynamic Type bez wskazanego elementu, tylko na ekranie wyników z pobranych danych; wszystkie teksty tego ekranu mają style systemowe, a te same wiersze na ekranie wyników online przechodzą audyt. Uwagi z elementem nie są tym wyjątkiem objęte."
        ),
        AuditException(
            type: .textClipped, region: .noElement, screens: ["szukaj-bez-sieci"],
            reason: "Uwaga o obciętym tekście bez wskazanego elementu, tylko na ekranie wyników z pobranych danych (jak uwaga Dynamic Type bez elementu na tym ekranie). Wiersze nie mają limitu linii; zrzut szukaj-wyniki-ax5 pokazuje wyniki zawinięte bez obcięcia."
        ),
        AuditException(
            type: .dynamicType, region: .anywhere, screens: ["szukaj-blad"], elementLabel: "Spróbuj ponownie",
            reason: "Ten sam przycisk (`RetryButton`) co na ekranie błędu listy stacji Telewizji (wyjątek `tv-blad-listy`, krok 7): wyżej na ekranie przechodzi audyt, a tu leży nisko (pod wierszem stanu i nagłówkiem wyników), więc przy powiększaniu tekstu przez audyt wchodzi pod pływający pasek zakładek."
        ),
        AuditException(
            type: .textClipped, region: .anywhere, screens: ["szukaj-blad"], elementLabel: "Spróbuj ponownie",
            reason: "Jak uwaga Dynamic Type tego przycisku na tym ekranie: przy powiększaniu wchodzi pod pływający pasek zakładek. Przycisk nie ma limitu linii."
        ),
    ]
}
