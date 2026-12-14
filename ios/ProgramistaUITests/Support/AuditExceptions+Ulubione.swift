import XCTest

/// Wyjątki audytu zakładki Ulubione.
extension AuditExceptions {
    static let favorites: [AuditException] = systemTextStyle(
        "ulubione", ["Telewizja"], screens: ["ulubione-lista", "ulubione-lista-ax5"],
        note: "Ulubione: nagłówek sekcji „Telewizja” — ten sam nagłówek „Radio” wyżej na ekranie przechodzi (zrzut ulubione-lista-ax5)."
    )
}
