import XCTest

/// Wyjątki audytu ekranu „Teraz w TV”, także z ustawionym przypomnieniem.
extension AuditExceptions {
    static let nowTv: [AuditException] = systemTextStyle(
        "teraz-w-tv", ["Załadowano programy: 3. Emitowane teraz: 2.", "Teraz, 2 programy", "Za chwilę, 1 program"],
        screens: ["teraz-w-tv", "teraz-w-tv-ax5", "przypomnienia-teraz-w-tv"],
        note: "Teraz w TV: wiersz stanu i nagłówki sekcji (zrzut teraz-w-tv-ax5)."
    )
}
