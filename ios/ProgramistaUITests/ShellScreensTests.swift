import XCTest

/// Powłoka aplikacji: pasek pięciu zakładek z pełną etykietą zakładki udogodnień i menu
/// „Więcej”. Ekrany otwierane z menu sprawdzają testy archiwum (`ArchiveScreensTests`) i menu
/// Dane i Pomoc (`DataHelpScreensTests`); „Wyczyść cache” działa jak na desktopie, bez osobnego
/// ekranu (`DataHelpScreensTests.test02_clearCache`).
final class ShellScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_tabBarLabels() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        let labels = session.app.tabBars.buttons.allElementsBoundByIndex.map(\.label)
        print("PROGRAMISTA-UI-ZAKLADKI \(labels.joined(separator: " | "))")
        XCTAssertEqual(labels, ["Telewizja", "Programy TV z udogodnieniami", "Radio", "Ulubione", "Szukaj"])

        session.selectTab("Ulubione", index: 3)
        session.wait(session.element(Row.tvFavorite), "lista ulubionych")
    }

    @MainActor
    func test02_moreMenu() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.tap("moreMenu", "menu Więcej")
        session.wait(session.button("Programy archiwalne"), "pozycja Programy archiwalne")
        session.checkScreen("menu-wiecej")
    }
}
