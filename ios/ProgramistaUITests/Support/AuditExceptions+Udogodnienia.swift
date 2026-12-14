import XCTest

/// Wyjątki audytu zakładki „Programy TV z udogodnieniami”.
extension AuditExceptions {
    static let accessibilityTab: [AuditException] = systemTextStyle(
        "udogodnienia", ["Stacje", "Dni", "Analiza udogodnień", "Analizowanie udogodnień…", "22 procent, krok 4 z 18"],
        screens: ["udogodnienia-wg-kanalow", "udogodnienia-wg-dni", "udogodnienia-analiza"],
        note: "Udogodnienia: nagłówki „Stacje”, „Dni”, „Analiza udogodnień” i teksty postępu analizy (zrzuty udogodnienia-wg-kanalow-ax5, udogodnienia-analiza-ax5)."
    )
}
