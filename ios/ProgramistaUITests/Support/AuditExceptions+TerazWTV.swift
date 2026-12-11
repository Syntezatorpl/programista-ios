import XCTest

/// Wyjątki audytu ekranu „Teraz w TV” (krok 8; wspólna weryfikacja kroków 8–10).
extension AuditExceptions {
    static let nowTv: [AuditException] = systemTextStyle(
        ["Załadowano programy: 3. Emitowane teraz: 2.", "Teraz, 2 programy", "Za chwilę, 1 program"],
        screens: ["teraz-w-tv", "teraz-w-tv-ax5", "teraz-w-tv-ciemny"],
        note: "Teraz w TV: wiersz stanu i nagłówki sekcji (zrzut teraz-w-tv-ax5)."
    )
}
