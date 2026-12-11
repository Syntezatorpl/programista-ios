import XCTest

/// Krok 28 — wcześniejsze dni (rozszerzenie spoza wersji desktop; propozycja właściciela
/// z 2026-12-11, „Tak, wszędzie”). Atrapa `wczesniejsze-dni`: listy dni mają minione dni do
/// dołożenia, a „Pokaż wcześniejsze dni” dokłada przedwczoraj i wczoraj (niedziela 6 i
/// poniedziałek 7 grudnia; „dziś” przykładów to wtorek 8 grudnia). W pozostałych wariantach
/// atrapy przycisku nie ma, więc dotychczasowe transkrypty się nie zmieniają.
///
/// Dla każdej listy: przycisk na początku listy dni, po użyciu minione dni nad dotychczasowymi,
/// ogłoszenie z liczbą, przycisk znika, stan zostaje po „Odśwież”; minione dni otwierają się
/// jak pozostałe. Transkrypty i audyt — także w trybie ciemnym i przy największym Dynamic Type.
final class EarlierDaysScreensTests: XCTestCase {
    static let scenario = "wczesniejsze-dni"
    static let yesterday = "dzien:2026-12-07"
    static let dayBefore = "dzien:2026-12-06"
    static let today = "dzien:2026-12-08"

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    /// Przycisk, jego położenie nad dniami, użycie, ogłoszenie i kolejność dni po użyciu.
    @MainActor
    @discardableResult
    func loadEarlierDays(_ session: AppSession, screen: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let button = session.element("earlierDaysButton")
        guard session.wait(button, "„Pokaż wcześniejsze dni”", file: file, line: line) else { return false }
        XCTAssertEqual(button.label, "Pokaż wcześniejsze dni", file: file, line: line)
        XCTAssertFalse(session.element(Self.yesterday).exists, "minione dni ukryte przed użyciem", file: file, line: line)
        // Lista jest leniwa: wiersz poniżej ekranu (udogodnienia na iPhonie SE — filtry nad
        // dniami) nie istnieje. Kolejność i tak sprawdza transkrypt.
        let first = session.element(Self.today)
        if first.waitForExistence(timeout: 5) {
            XCTAssertLessThan(button.frame.minY, first.frame.minY, "przycisk nad dniami", file: file, line: line)
        }
        session.checkScreen(screen, file: file, line: line)

        session.scrollTo("earlierDaysButton", "„Pokaż wcześniejsze dni”", file: file, line: line).tap()
        session.waitUntilGone(button, "przycisk po użyciu", file: file, line: line)
        let yesterday = session.scrollTo(Self.yesterday, "wczoraj", file: file, line: line)
        XCTAssertEqual(yesterday.label, "Wczoraj, poniedziałek, 7 grudnia", file: file, line: line)
        let dayBefore = session.element(Self.dayBefore)
        if dayBefore.exists {
            XCTAssertLessThan(dayBefore.frame.minY, yesterday.frame.minY, "minione dni rosnąco", file: file, line: line)
        }
        if first.exists {
            XCTAssertLessThan(yesterday.frame.minY, first.frame.minY, "minione dni nad dotychczasowymi", file: file, line: line)
        }
        let lines = session.transcriptLines("\(screen)-po", containing: ["Wczytano wcześniejsze dni"])
        XCTAssertTrue(lines.contains("- Wczytano wcześniejsze dni: 2."), "ogłoszenie z liczbą: \(lines)", file: file, line: line)
        session.checkScreen("\(screen)-po", file: file, line: line)
        return true
    }

    @MainActor
    func test01_televisionByDayAndStationDays() {
        let session = AppSession(tab: "telewizja", scenario: Self.scenario)
        session.launch()
        session.chooseViewMode("wg dni")
        guard loadEarlierDays(session, screen: "wczesniejsze-dni-tv-wg-dni") else { return }

        // Miniony dzień otwiera stacje tego dnia.
        session.tap(Self.yesterday, "wczoraj")
        XCTAssertTrue(session.element("stacja:teleman/TVP-1").waitForExistence(timeout: 10), "stacje minionego dnia")
        session.goBack()
        // „Odśwież” w pasku: minione dni zostają, przycisku nie ma.
        session.tap("refreshButton", "Odśwież")
        XCTAssertTrue(session.element(Self.yesterday).waitForExistence(timeout: 10), "minione dni po „Odśwież”")
        XCTAssertFalse(session.element("earlierDaysButton").waitForExistence(timeout: 3), "po „Odśwież” bez przycisku")

        // Dni kanału (widok „wg kanałów”): własny przycisk, minione dni otwierają programy.
        session.chooseViewMode("wg kanałów")
        session.tap("stacja:teleman/TVP-1", "stacja TVP 1")
        guard loadEarlierDays(session, screen: "wczesniejsze-dni-tv-stacja") else { return }
        session.tap(Self.yesterday, "wczoraj")
        XCTAssertTrue(session.element("program:06:00|Kawa czy herbata?|0").waitForExistence(timeout: 10), "programy minionego dnia")
    }

    @MainActor
    func test02_radioFavoritesAndCategory() {
        let radio = AppSession(tab: "radio", scenario: Self.scenario)
        radio.launch()
        radio.chooseViewMode("wg dni")
        loadEarlierDays(radio, screen: "wczesniejsze-dni-radio-wg-dni")

        let favorites = AppSession(tab: "ulubione", scenario: Self.scenario)
        favorites.launch()
        favorites.wait(favorites.element(FavoritesScreensTests.tv), "TVP 1 w Ulubionych")
        favorites.tap(FavoritesScreensTests.tv, "TV: TVP 1")
        loadEarlierDays(favorites, screen: "wczesniejsze-dni-ulubione-stacja")
        favorites.goBack()
        favorites.chooseViewMode("wg dni")
        loadEarlierDays(favorites, screen: "wczesniejsze-dni-ulubione-wg-dni")

        let category = AppSession(tab: "telewizja", scenario: Self.scenario)
        category.launch()
        category.chooseViewMode("wg kategorii")
        category.tap("kategoria:popularne", "kategoria Popularne")
        category.tap("stacja:teleman/TVP-1", "TVP 1 w kategorii")
        guard loadEarlierDays(category, screen: "wczesniejsze-dni-kategoria") else { return }
        category.tap(Self.yesterday, "wczoraj")
        XCTAssertTrue(category.element("program:06:00|Kawa czy herbata?|0").waitForExistence(timeout: 10), "programy minionego dnia")
    }

    @MainActor
    func test03_accessibilityTab() {
        let session = AppSession(tab: "udogodnienia", scenario: Self.scenario)
        session.launch()
        session.chooseViewMode("wg dni")
        loadEarlierDays(session, screen: "wczesniejsze-dni-udogodnienia-wg-dni")
    }

    @MainActor
    func test04_darkModeAndLargestText() {
        for (suffix, session) in [
            ("ciemny", AppSession(tab: "telewizja", scenario: Self.scenario, dark: true)),
            ("ax5", AppSession(tab: "telewizja", scenario: Self.scenario, largestText: true)),
        ] {
            session.launch()
            session.chooseViewMode("wg dni")
            let button = session.element("earlierDaysButton")
            guard session.wait(button, "„Pokaż wcześniejsze dni” (\(suffix))") else { continue }
            session.screenshot("wczesniejsze-dni-tv-wg-dni-\(suffix)")
            session.checkScreen("wczesniejsze-dni-tv-wg-dni-\(suffix)")
            session.scrollTo("earlierDaysButton", "„Pokaż wcześniejsze dni” (\(suffix))").tap()
            session.scrollTo(Self.yesterday, "wczoraj (\(suffix))")
            session.screenshot("wczesniejsze-dni-tv-wg-dni-po-\(suffix)")
            session.checkScreen("wczesniejsze-dni-tv-wg-dni-po-\(suffix)")
            session.app.terminate()
        }
    }
}
