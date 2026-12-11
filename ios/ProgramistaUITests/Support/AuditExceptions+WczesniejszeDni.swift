import XCTest

/// Wyjątki audytu ekranów z przyciskiem „Pokaż wcześniejsze dni” (krok 28).
///
/// Przebieg 48835772125 (Intel, 3 z 3 prób): uwaga Dynamic Type „partially unsupported” dla
/// nagłówka „Dni” na listach „wg dni” Telewizji i Radia (także w trybie ciemnym) i dla samego
/// przycisku w zakładce udogodnień, gdzie leży 27 pt nad pływającym paskiem zakładek. Ten sam
/// nagłówek na tych samych ekranach bez przycisku (`tv-wg-dni`, `radio-wg-dni`) przechodzi —
/// przycisk spycha go o wysokość wiersza niżej, bliżej paska zakładek (reguła położenia
/// z przeglądu w kroku 11, `systemTextStyleReason`). Zrzuty `wczesniejsze-dni-tv-wg-dni-ax5`
/// i `-po-ciemny`: nagłówek i przycisk w pełnym powiększeniu, przycisk przy AX5 zawinięty
/// w dwóch wierszach, bez obcięcia.
extension AuditExceptions {
    static let earlierDays: [AuditException] = systemTextStyle(
        ["Dni", "Pokaż wcześniejsze dni"],
        screens: [
            "wczesniejsze-dni-tv-wg-dni", "wczesniejsze-dni-tv-wg-dni-ciemny", "wczesniejsze-dni-tv-wg-dni-ax5",
            "wczesniejsze-dni-radio-wg-dni", "wczesniejsze-dni-ulubione-wg-dni", "wczesniejsze-dni-udogodnienia-wg-dni",
            "wczesniejsze-dni-tv-stacja", "wczesniejsze-dni-ulubione-stacja", "wczesniejsze-dni-kategoria",
        ],
        note: "Krok 28: nagłówek „Dni” pod przyciskiem „Pokaż wcześniejsze dni” i sam przycisk nisko na ekranie (zrzuty wczesniejsze-dni-tv-wg-dni-ax5, -ciemny)."
    )
}
