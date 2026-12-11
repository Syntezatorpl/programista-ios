import XCTest

/// Zakładka „Programy TV z udogodnieniami” na atrapie (krok 9): filtry, oba widoki,
/// wszystkie poziomy nawigacji, analiza udogodnień z postępem i przerwaniem, odświeżenie
/// (nowa analiza). Dla każdego ekranu: transkrypt dostępności i audyt. Ekran główny przy
/// największym Dynamic Type i w trybie ciemnym sprawdza `AccessibilitySettingsTests`,
/// ekran postępu analizy — `test05`.
final class AccessibilityTabScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_byChannelDownToDetails() {
        let session = AppSession(tab: "udogodnienia")
        session.launch()
        session.wait(session.element("stacja:tvp/tvp1"), "stacja TVP 1 z udogodnieniami")
        // Filtry z ustawień (atrapa: wszystkie zaznaczone) jako przełączniki.
        for identifier in ["filtr-AD", "filtr-JM", "filtr-N"] {
            let toggle = session.element(identifier)
            if session.wait(toggle, "przełącznik \(identifier)") {
                XCTAssertEqual(toggle.value as? String, "1", "\(identifier) zaznaczony")
            }
        }
        session.checkScreen("udogodnienia-wg-kanalow")

        session.tap("stacja:tvp/tvp1", "stacja TVP 1")
        session.wait(session.element("dzien:2026-12-08"), "dzień dzisiejszy TVP 1")
        session.checkScreen("udogodnienia-stacja-dni")

        session.tap("dzien:2026-12-08", "dzień dzisiejszy")
        let program = session.element("program:19:30|Wiadomości|0")
        session.wait(program, "program z udogodnieniami")
        // Udogodnienia pełnymi słowami w etykiecie wiersza.
        session.waitForLabel(program, "label == %@", "19:30, Wiadomości, program, napisy, język migowy")
        session.checkScreen("udogodnienia-programy")

        session.tap("program:19:30|Wiadomości|0", "program z udogodnieniami")
        let text = session.element("detailsText")
        session.wait(text, "opis programu")
        session.waitForLabel(text, "label CONTAINS %@", "Magazyn poranny")
        session.checkScreen("udogodnienia-szczegoly")
    }

    @MainActor
    func test02_byDay() {
        let session = AppSession(tab: "udogodnienia")
        session.launch()
        session.wait(session.element("stacja:tvp/tvp1"), "stacja TVP 1 z udogodnieniami")
        session.chooseViewMode("wg dni")
        // Na iPhonie SE ostatni dzień leży pod przełącznikami filtrów, za ekranem (lista leniwa).
        session.scrollTo("dzien:2026-12-11", "ostatni dzień z udogodnieniami")
        session.checkScreen("udogodnienia-wg-dni")

        session.tap("dzien:2026-12-08", "dzień dzisiejszy")
        session.wait(session.element("stacja:tvp/tvp2"), "TVP 2 w dniu")
        // Bez pola „Filtr stacji” — desktop nie ma go w tej zakładce.
        XCTAssertFalse(session.app.searchFields.firstMatch.exists, "pole filtru stacji w zakładce udogodnień")
        session.checkScreen("udogodnienia-dzien-stacje")
        session.tap("stacja:tvp/tvp1", "TVP 1 w dniu")
        session.wait(session.element("program:19:30|Wiadomości|0"), "programy TVP 1 z widoku wg dni")
    }

    @MainActor
    func test03_refreshRunsNewAnalysis() {
        let session = AppSession(tab: "udogodnienia")
        session.launch()
        let tvp1 = session.element("stacja:tvp/tvp1")
        session.wait(tvp1, "stacja TVP 1 z udogodnieniami")
        // Odśwież liczy indeks od nowa (desktop: `refresh_all`); atrapa kończy analizę
        // przy pierwszym odpytaniu, a listy zostają na ekranie.
        session.tap("refreshButton", "przycisk Odśwież")
        let section = session.element("analysisAction")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: section)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed, "analiza zakończona")
        session.wait(tvp1, "stacje po analizie")
        session.checkTranscript("udogodnienia-po-analizie")

        for command in ["Odśwież", "Wymuś odświeżenie"] {
            session.tap("moreMenu", "menu Więcej")
            let item = session.button(command)
            if session.wait(item, "polecenie „\(command)”") {
                item.tap()
            }
            session.wait(tvp1, "stacje po poleceniu „\(command)”")
        }
    }

    @MainActor
    func test04_analysisProgressAndCancel() {
        let session = AppSession(tab: "udogodnienia", scenario: "analiza-udogodnien")
        session.launch()
        let progress = session.element("analysisProgress")
        session.wait(progress, "postęp analizy")
        session.waitForLabel(progress, "value == %@", "22 procent, krok 4 z 18")
        session.checkScreen("udogodnienia-analiza")

        session.tap("analysisAction", "Przerwij analizę")
        session.waitForLabel(progress, "label == %@", "Przerywanie analizy…")
        session.checkTranscript("udogodnienia-przerywanie")
    }

    @MainActor
    func test05_analysisLargestTextAndDarkMode() {
        for (largestText, dark, suffix) in [(true, false, "ax5"), (false, true, "ciemny")] {
            let session = AppSession(tab: "udogodnienia", scenario: "analiza-udogodnien", dark: dark, largestText: largestText)
            session.launch()
            let progress = session.scrollTo("analysisProgress", "postęp analizy")
            session.waitForLabel(progress, "value == %@", "22 procent, krok 4 z 18")
            session.screenshot("udogodnienia-analiza-\(suffix)")
            session.audit("udogodnienia-analiza-\(suffix)")
            session.app.terminate()
        }
    }
}
