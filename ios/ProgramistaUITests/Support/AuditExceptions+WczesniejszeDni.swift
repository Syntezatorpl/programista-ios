import XCTest

/// Wyjątki audytu ekranów z przyciskiem „Pokaż wcześniejsze dni”: nagłówek „Dni” na listach
/// „wg dni” Telewizji i Radia oraz sam przycisk w zakładce udogodnień, gdzie leży 27 pt nad
/// pływającym paskiem zakładek. Ten sam nagłówek na tych samych ekranach bez przycisku
/// (`tv-wg-dni`, `radio-wg-dni`) przechodzi — przycisk spycha go o wysokość wiersza niżej, bliżej
/// paska zakładek (reguła położenia, `systemTextStyleReason`).
extension AuditExceptions {
    static let earlierDays: [AuditException] = systemTextStyle(
        "wczesniejsze-dni", ["Dni", "Pokaż wcześniejsze dni"],
        screens: ["wczesniejsze-dni-tv-wg-dni", "wczesniejsze-dni-radio-wg-dni", "wczesniejsze-dni-udogodnienia-wg-dni"],
        note: "Nagłówek „Dni” pod przyciskiem „Pokaż wcześniejsze dni” i sam przycisk nisko na ekranie. Zrzuty wczesniejsze-dni-tv-wg-dni-ax5 i -po-ciemny: nagłówek i przycisk w pełnym powiększeniu, przycisk przy AX5 zawinięty w dwóch wierszach, bez obcięcia."
    )
}
