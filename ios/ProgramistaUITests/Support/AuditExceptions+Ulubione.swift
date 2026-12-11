import XCTest

/// Wyjątki audytu zakładki Ulubione (krok 8; wspólna weryfikacja kroków 8–10).
extension AuditExceptions {
    static let favorites: [AuditException] = systemTextStyle(
        // Krok 11: bez „Radio” — nagłówek wyżej na ekranie nie miał uwagi w żadnym z trzech
        // ostatnich pełnych przebiegów (wcześniej tylko niepowtarzalna, 1 z 3 prób).
        ["Telewizja"],
        screens: [
            // Krok 17: bez ekranów „ulubione-przycisk-usun-*” (przycisk nad listą usunięty).
            "ulubione-lista", "ulubione-lista-ax5", "ulubione-lista-ciemny", "ulubione-po-powrocie",
        ],
        note: "Ulubione: nagłówek sekcji „Telewizja” — ten sam nagłówek „Radio” wyżej na ekranie przechodzi (zrzut ulubione-lista-ax5)."
    )
}
