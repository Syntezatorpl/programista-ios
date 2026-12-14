import XCTest

/// Widok „wg kategorii” Telewizji na atrapie: kategorie → stacje kategorii → dni → programy
/// → szczegóły; przełącznik „Pokaż tylko programy na żywo” tylko w kategorii Sport, z listą
/// stacji, dni i programów z transmisji; filtr stacji zakładki w kategoriach i w stacjach
/// kategorii; ulubione na wierszu stacji kategorii. Dla każdego układu ekranu transkrypt
/// i audyt; lista programów (układ jak `tv-programy`) i stacje Sportu na żywo (jak przed
/// włączeniem przełącznika) mają sam transkrypt. Lista kategorii i stacje Sportu także przy
/// największym Dynamic Type i w trybie ciemnym.
final class CategoryScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    private func openCategories(_ session: AppSession) {
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.chooseViewMode("wg kategorii")
        session.wait(session.element("kategoria:sport"), "kategoria Sportowe")
    }

    @MainActor
    func test01_categoriesDownToDetails() {
        let session = AppSession(tab: "telewizja")
        openCategories(session)
        session.wait(session.element("kategoria:popularne"), "kategoria Popularne")
        session.checkScreen("kategorie-lista")

        session.tap("kategoria:popularne", "kategoria Popularne")
        session.wait(session.element(Row.tvp1), "TVP 1 w kategorii")
        session.expectNoLiveToggle("stacje kategorii Popularne — przełącznik tylko w kategorii Sport")
        session.checkScreen("kategorie-stacje")

        session.tap(Row.tvp1, "TVP 1 w kategorii")
        session.wait(session.element(Row.today), "dzień dzisiejszy")
        session.checkScreen("kategorie-dni")

        session.tap(Row.today, "dzień dzisiejszy")
        session.wait(session.element(Row.kawa), "pierwszy program")
        session.checkTranscript("kategorie-programy")

        session.tap(Row.kawa, "pierwszy program")
        let text = session.element("detailsText")
        session.wait(text, "opis programu")
        session.waitForLabel(text, "label CONTAINS %@", "Transmisja meczu.")
        session.checkScreen("kategorie-szczegoly")

        // Powrót do listy kategorii: kategorie zostają (bez ponownego wczytania).
        session.goBack()
        session.goBack()
        session.goBack()
        session.goBack()
        session.wait(session.element("kategoria:popularne"), "lista kategorii po powrocie")
    }

    @MainActor
    func test02_sportLiveOnlyToggle() {
        let session = AppSession(tab: "telewizja")
        openCategories(session)
        session.tap("kategoria:sport", "kategoria Sportowe")
        session.wait(session.element("stacja:teleman/TVP-Sport"), "TVP Sport")
        let toggle = session.liveToggle
        if session.wait(toggle, "przełącznik Pokaż tylko programy na żywo") {
            session.waitForValue(toggle, "0")
        }
        session.checkScreen("kategorie-sport")

        // Włączenie: stacje z transmisjami na żywo (ogłoszenie z liczbą transmisji).
        session.toggleSwitch("liveOnlyToggle", "przełącznik Pokaż tylko programy na żywo")
        session.waitForValue(toggle, "1")
        session.wait(session.element("stacja:teleman/TVP-Sport"), "TVP Sport z transmisjami")
        session.checkTranscript("kategorie-sport-na-zywo")

        session.tap("stacja:teleman/TVP-Sport", "TVP Sport")
        session.wait(session.element("dzien:2026-12-09"), "dzień transmisji jutro")
        session.checkScreen("kategorie-sport-dni")

        session.tap("dzien:2026-12-09", "jutro")
        let match = session.element("program:20:45|Piłka nożna: Liga Mistrzów|0")
        session.wait(match, "transmisja na żywo")
        session.checkScreen("kategorie-sport-programy")

        // Wyłączenie: znów stacje kategorii (ogłoszenie „Wyłączono filtr…”).
        session.goBack()
        session.goBack()
        session.toggleSwitch("liveOnlyToggle", "przełącznik Pokaż tylko programy na żywo")
        session.waitForValue(toggle, "0")
        session.wait(session.element("stacja:teleman/Polsat-Sport"), "Polsat Sport po wyłączeniu filtru")
    }

    @MainActor
    func test03_stationFilterAcrossTree() {
        let session = AppSession(tab: "telewizja")
        openCategories(session)
        session.filterStations("sport")
        session.waitUntilGone(session.element("kategoria:popularne"), "Popularne nie mają stacji „sport”")
        let sport = session.element("kategoria:sport")
        session.wait(sport, "Sportowe po filtrze")
        session.waitForLabel(sport, "label == %@", "Sportowe, 2 stacje")
        session.checkScreen("kategorie-filtr")

        session.tap("kategoria:sport", "Sportowe")
        session.wait(session.element("stacja:teleman/TVP-Sport"), "TVP Sport po filtrze")
        let innerField = session.app.searchFields.firstMatch
        if session.wait(innerField, "pole filtru na ekranie stacji") {
            XCTAssertEqual(innerField.value as? String, "sport", "filtr ekranu głównego przechodzi do stacji kategorii")
        }
    }

    @MainActor
    func test04_favoriteOnCategoryStation() {
        let session = AppSession(tab: "telewizja")
        openCategories(session)
        session.tap("kategoria:popularne", "kategoria Popularne")
        let tvp1 = session.element(Row.tvp1)
        session.wait(tvp1, "TVP 1 w kategorii")
        session.performSwipeAction("Dodaj do ulubionych", on: Row.tvp1, "TVP 1 w kategorii")
        session.waitForLabel(tvp1, "label == %@", "TVP 1, ulubiona")
        session.performSwipeAction("Usuń z ulubionych", on: Row.tvp1, "TVP 1, ulubiona, w kategorii")
        session.waitForLabel(tvp1, "label == %@", "TVP 1")
    }

    @MainActor
    func test05_largestDynamicType() {
        walkKeyScreens(AppSession(tab: "telewizja", largestText: true), suffix: "ax5")
    }

    @MainActor
    func test06_darkMode() {
        walkKeyScreens(AppSession(tab: "telewizja", dark: true), suffix: "ciemny")
    }

    @MainActor
    private func walkKeyScreens(_ session: AppSession, suffix: String) {
        session.launch()
        session.wait(session.element("viewModePicker"), "wybór widoku")
        session.chooseViewMode("wg kategorii")
        session.scrollTo("kategoria:sport", "kategoria Sportowe")
        session.screenshot("kategorie-lista-\(suffix)")
        session.audit("kategorie-lista-\(suffix)")

        session.scrollAndTap("kategoria:sport", "kategoria Sportowe")
        session.wait(session.liveToggle, "przełącznik na żywo")
        session.scrollTo("stacja:teleman/Polsat-Sport", "Polsat Sport")
        session.screenshot("kategorie-sport-\(suffix)")
        session.audit("kategorie-sport-\(suffix)")
    }
}
