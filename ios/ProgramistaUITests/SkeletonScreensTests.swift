import XCTest

/// Szkielet aplikacji (krok 7): pasek pięciu zakładek z pełną etykietą zakładki
/// udogodnień, ekrany zastępcze kroków 8–10 i menu „Więcej” z każdą pozycją.
final class SkeletonScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_placeholderTabs() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        let labels = session.app.tabBars.buttons.allElementsBoundByIndex.map(\.label)
        print("PROGRAMISTA-UI-ZAKLADKI \(labels.joined(separator: " | "))")
        XCTAssertEqual(labels, ["Telewizja", "Programy TV z udogodnieniami", "Radio", "Ulubione", "Szukaj"])
        if labels.count > 1, labels[1] != "Programy TV z udogodnieniami" {
            session.printDiagnostics("pasek zakładek")
        }

        // Kroki 8 i 9: zakładki udogodnień, Ulubione i Szukaj nie są już zastępcze
        // (AccessibilityTabScreensTests, FavoritesScreensTests, SearchScreensTests).
        session.selectTab("Ulubione", index: 3)
        session.wait(session.element("ulubiona:tv/teleman/TVP-1"), "lista ulubionych (krok 8, ekrany: FavoritesScreensTests)")
    }

    @MainActor
    func test02_moreMenuAndDestinations() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        session.tap("moreMenu", "menu Więcej")
        session.wait(session.button("Programy archiwalne"), "pozycja Programy archiwalne")
        session.checkScreen("menu-wiecej")
        session.button("Programy archiwalne").tap()

        // Krok 10: pozycje menu otwierają prawdziwe ekrany (transkrypty i audyt:
        // ArchiveScreensTests, DataHelpScreensTests). „Wyczyść cache” działa jak na
        // desktopie bez osobnego ekranu (DataHelpScreensTests.test02_clearCache).
        let destinations: [(item: String, element: String)] = [
            ("Programy archiwalne", "archiveHint"),
            ("Aktualizuj dostawców", "updateStatus"),
            ("Zgłoś błąd lub sugestię", "feedbackIntro"),
            ("O programie", "screenHeading"),
        ]
        for (index, destination) in destinations.enumerated() {
            if index > 0 {
                session.tap("moreMenu", "menu Więcej")
                let item = session.button(destination.item)
                if session.wait(item, "pozycja „\(destination.item)”") {
                    item.tap()
                }
            }
            session.wait(session.element(destination.element), "ekran „\(destination.item)”")
            session.goBack()
            session.wait(session.element("stacja:teleman/TVP-1"), "powrót do Telewizji")
        }
    }
}
