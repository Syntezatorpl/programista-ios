import XCTest

/// Wyjątki audytu zakładki „Programy TV z udogodnieniami” (krok 9; wspólna weryfikacja
/// kroków 8–10).
extension AuditExceptions {
    static let accessibilityTab: [AuditException] = systemTextStyle(
        ["Stacje", "Dni", "Analiza udogodnień", "Analizowanie udogodnień…", "22 procent, krok 4 z 18"],
        screens: [
            "udogodnienia-wg-kanalow", "udogodnienia-wg-kanalow-ax5", "udogodnienia-wg-kanalow-ciemny",
            "udogodnienia-wg-dni", "udogodnienia-po-analizie",
            "udogodnienia-analiza", "udogodnienia-analiza-ax5", "udogodnienia-analiza-ciemny",
            "udogodnienia-przerywanie",
        ],
        note: "Udogodnienia: nagłówki „Stacje”, „Dni”, „Analiza udogodnień” i teksty postępu analizy (zrzuty udogodnienia-wg-kanalow-ax5, udogodnienia-analiza-ax5)."
    )
}
