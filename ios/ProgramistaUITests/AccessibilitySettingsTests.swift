import XCTest

/// Ekrany kluczowe przy największym rozmiarze Dynamic Type (AX5) i w trybie ciemnym:
/// audyt dostępności i zrzuty ekranu do przejrzenia (artefakt CI, `zrzuty/`).
/// Transkrypty tych wariantów nie są zapisywane — kolejność i etykiety są te same co
/// w ustawieniach domyślnych (sprawdza je `TelevisionScreensTests`). Przy AX5 wiersze
/// są poniżej ekranu, więc test do nich przewija (lista jest leniwa).
final class AccessibilitySettingsTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_largestDynamicType() {
        walkKeyScreens(AppSession(tab: "telewizja", largestText: true), suffix: "ax5")
    }

    @MainActor
    func test02_darkMode() {
        walkKeyScreens(AppSession(tab: "telewizja", dark: true), suffix: "ciemny")
    }

    @MainActor
    private func walkKeyScreens(_ session: AppSession, suffix: String) {
        session.launch()
        let picker = session.element("viewModePicker")
        session.wait(picker, "wybór widoku")
        // „Widok” mieści się na szerokości ekranu i ma cel dotyku co najmniej 44 pt.
        let screen = session.app.frame
        XCTAssertGreaterThanOrEqual(picker.frame.height, 44, "cel dotyku „Widok” niższy niż 44 pt (\(suffix))")
        XCTAssertGreaterThanOrEqual(picker.frame.minX, 0, "„Widok” wychodzi poza ekran z lewej (\(suffix))")
        XCTAssertLessThanOrEqual(picker.frame.maxX, screen.maxX + 0.5, "„Widok” wychodzi poza szerokość ekranu (\(suffix))")
        session.screenshot("tv-wg-kanalow-\(suffix)")
        session.audit("tv-wg-kanalow-\(suffix)")

        session.scrollAndTap("stacja:teleman/TVP-1", "stacja TVP 1")
        session.wait(session.element("dzien:2026-12-08"), "dzień dzisiejszy")
        session.screenshot("tv-stacja-dni-\(suffix)")
        session.audit("tv-stacja-dni-\(suffix)")

        session.tap("dzien:2026-12-08", "dzień dzisiejszy")
        session.wait(session.element("program:06:00|Kawa czy herbata?|0"), "pierwszy program")
        session.screenshot("tv-programy-\(suffix)")
        session.audit("tv-programy-\(suffix)")

        session.scrollAndTap("program:06:00|Kawa czy herbata?|0", "pierwszy program")
        session.wait(session.element("detailsHeader"), "nagłówek szczegółów")
        session.screenshot("tv-szczegoly-\(suffix)")
        let text = session.scrollTo("detailsText", "opis programu")
        session.waitForLabel(text, "label CONTAINS %@", "Magazyn poranny")
        session.screenshot("tv-szczegoly-opis-\(suffix)")
        session.audit("tv-szczegoly-\(suffix)")

        // Krok 9: zakładka udogodnień — filtry, wybór widoku i lista stacji.
        session.selectTab("Programy TV z udogodnieniami", index: 1)
        session.scrollTo("stacja:tvp/tvp1", "stacja TVP 1 z udogodnieniami")
        session.screenshot("udogodnienia-wg-kanalow-\(suffix)")
        session.audit("udogodnienia-wg-kanalow-\(suffix)")
    }
}
