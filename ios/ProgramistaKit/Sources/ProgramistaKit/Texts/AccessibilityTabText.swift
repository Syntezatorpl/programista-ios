import Foundation

/// Teksty zakładki „Programy TV z udogodnieniami” (krok 9). Teksty desktopu
/// (`TvAccessibilityTab` w `gui/schedule_tabs.py`) i mostu są dosłowne; „nowy” — dla iOS
/// (desktop nie ma przerwania analizy ani paska postępu).
public enum AccessibilityTabText {
    /// Nagłówek sekcji filtrów: desktop „Udogodnienia:” bez dwukropka (jak „Programy”
    /// w kroku 7 — dwukropek nic nie wnosi w mowie).
    public static let filtersHeader = "Udogodnienia"
    /// Nowy: nagłówek sekcji stanu analizy.
    public static let analysisHeader = "Analiza udogodnień"
    /// Nowy: po naciśnięciu „Przerwij analizę”, zanim most zakończy trwające zapytania.
    public static let cancelling = "Przerywanie analizy…"
    /// Tekst mostu po przerwaniu (`a11y_index_status`, stan `cancelled`).
    public static let cancelled = "Przerwano analizowanie udogodnień."
    /// Tekst mostu bez analizy (`a11y_index_status`, stan `none`).
    public static let notAnalyzed = "Udogodnienia nie zostały jeszcze przeanalizowane."

    /// Pola wyboru w kolejności desktopu: Audiodeskrypcja, Język migowy, Napisy.
    public static let filterOrder: [AccessibilityFeature] = AccessibilityFeature.all

    /// Identyfikator pola wyboru filtra (testy interfejsu): `filtr-AD`, `filtr-JM`, `filtr-N`.
    public static func filterIdentifier(_ feature: AccessibilityFeature) -> String {
        "filtr-\(feature.rawValue)"
    }
}
