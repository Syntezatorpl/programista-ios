import XCTest

/// Zakładka Ulubione na atrapie: sekcje Radio i Telewizja (wiersze bez prefiksu „Radio: ” /
/// „TV: ”), wejście w ulubioną przez dni i programy do szczegółów, usuwanie z menu
/// kontekstowego i w trybie edycji (aktywacja wiersza usuwa stację), ogłoszenie po usunięciu,
/// pusta lista, widok „wg dni”. Dla każdego układu ekranu: transkrypt dostępności i audyt;
/// stany różniące się od listy tylko treścią (po powrocie, po usunięciu) mają sam transkrypt.
/// Lista także przy największym Dynamic Type i w trybie ciemnym. Usuwanie jak przy VoiceOver
/// (akcje nazwane) sprawdza `FavoriteRowActionsTests`.
///
/// Atrapa: lista ulubionych to przykład `list_sources--favorites` (Radio: Polskie Radio
/// Jedynka, TV: TVP 1). Usunięcie zmienia listę na ekranie, ale ponowne wczytanie listy
/// znów dałoby przykład, więc testy nie odświeżają listy po usunięciu. Przykładów
/// `days_for_source` i `sources_for_day` dla ulubionych nie ma — atrapa odpowiada
/// przykładami Telewizji.
final class FavoritesScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_listDaysProgramsAndBack() {
        let session = AppSession(tab: "ulubione")
        session.launch()
        session.wait(session.element(Row.radioFavorite), "Polskie Radio Jedynka")
        session.wait(session.element(Row.tvFavorite), "TVP 1")
        session.waitForLabel(session.element(Row.tvFavorite), "label == %@", "TVP 1")
        session.checkScreen("ulubione-lista")

        session.tap(Row.tvFavorite, "TV: TVP 1")
        session.wait(session.element(Row.today), "dzień dzisiejszy TV: TVP 1")
        session.checkScreen("ulubione-stacja-dni")

        session.tap(Row.today, "dzień dzisiejszy")
        session.wait(session.element(Row.kawa), "pierwszy program")
        session.checkScreen("ulubione-programy")

        session.tap(Row.kawa, "pierwszy program")
        session.wait(session.element("detailsHeader"), "nagłówek szczegółów")
        session.wait(session.element("detailsText"), "opis programu")

        // Powrót do listy: bez przycisku „Usuń z ulubionych: …” nad listą, wiersze jak przed wejściem.
        session.goBack()
        session.goBack()
        session.goBack()
        session.wait(session.element(Row.tvFavorite), "TVP 1 po powrocie")
        XCTAssertFalse(session.element("removeFavoriteButton").exists, "bez przycisku „Usuń z ulubionych: …” nad listą")
        session.checkTranscript("ulubione-po-powrocie")
    }

    @MainActor
    func test02_removeByContextMenuToEmptyList() {
        let session = launchAndRemoveRadio()
        session.wait(session.element(Row.tvFavorite), "TVP 1 zostaje")
        session.checkTranscript("ulubione-po-usunieciu")

        let tv = session.element(Row.tvFavorite)
        session.performContextMenuAction("Usuń z ulubionych", on: Row.tvFavorite, "TVP 1")
        session.waitUntilGone(tv, "TVP 1 po usunięciu z menu kontekstowego")
        session.wait(session.element("emptyText"), "komunikat pustej listy")
        session.wait(session.element("emptyHint"), "podpowiedź pustej listy")
        session.checkScreen("ulubione-pusta")
    }

    /// Tryb edycji bez VoiceOver: system łączy swój przycisk usuwania z wierszem w jeden element
    /// („Usuń, TVP 1”), a aktywacja wiersza usuwa stację, zamiast otwierać jej dni.
    @MainActor
    func test03_removeByContextMenuAndInEditMode() {
        let session = launchAndRemoveRadio()
        session.tap("editButton", "przycisk Edytuj")
        let tv = session.element(Row.tvFavorite)
        session.wait(tv, "TVP 1 w trybie edycji")
        session.checkScreen("ulubione-edycja")
        print("PROGRAMISTA-UI-EDYCJA wiersz w trybie edycji: „\(tv.label)”")
        tv.tap()
        XCTAssertFalse(
            session.element(Row.today).waitForExistence(timeout: 2),
            "aktywacja wiersza w trybie edycji nie otwiera dni stacji"
        )
        if !session.waitUntilGone(tv, "TVP 1 po aktywacji w trybie edycji") {
            print("PROGRAMISTA-UI-EDYCJA przyciski: \(session.app.buttons.allElementsBoundByIndex.map(\.label))")
        }
        session.wait(session.element("emptyText"), "pusta lista po trybie edycji")
    }

    /// Wspólny początek testów usuwania: Ulubione, Polskie Radio Jedynka usunięte z menu
    /// kontekstowego. Testy zostają osobne: ogłoszenia z jednej sesji trafiłyby do transkryptów
    /// kolejnych ekranów.
    @MainActor
    private func launchAndRemoveRadio(file: StaticString = #filePath, line: UInt = #line) -> AppSession {
        let session = AppSession(tab: "ulubione")
        session.launch()
        let radio = session.element(Row.radioFavorite)
        session.wait(radio, "Polskie Radio Jedynka", file: file, line: line)
        session.performContextMenuAction("Usuń z ulubionych", on: Row.radioFavorite, "Polskie Radio Jedynka", file: file, line: line)
        session.waitUntilGone(radio, "Polskie Radio Jedynka po usunięciu", file: file, line: line)
        return session
    }

    @MainActor
    func test04_byDayView() {
        let session = AppSession(tab: "ulubione")
        session.launch()
        session.wait(session.element(Row.radioFavorite), "lista ulubionych")
        session.chooseViewMode("wg dni")
        session.wait(session.element(Row.today), "dzień dzisiejszy")
        session.checkScreen("ulubione-wg-dni")

        session.tap(Row.today, "dzień dzisiejszy")
        // Atrapa: stacje dnia z przykładu Telewizji (bez prefiksów i wpisów ulubionych).
        session.wait(session.element(Row.tvp1), "stacje dnia")
        session.checkScreen("ulubione-dzien-stacje")
        session.tap(Row.tvp1, "TVP 1 w dniu")
        session.wait(session.element(Row.kawa), "programy z widoku wg dni")
    }

    @MainActor
    func test05_largestDynamicType() {
        walkKeyScreen(AppSession(tab: "ulubione", largestText: true), suffix: "ax5")
    }

    @MainActor
    func test06_darkMode() {
        walkKeyScreen(AppSession(tab: "ulubione", dark: true), suffix: "ciemny")
    }

    @MainActor
    private func walkKeyScreen(_ session: AppSession, suffix: String) {
        session.launch()
        session.wait(session.element("viewModePicker"), "wybór widoku")
        session.scrollTo(Row.tvFavorite, "TVP 1")
        session.screenshot("ulubione-lista-\(suffix)")
        session.audit("ulubione-lista-\(suffix)")
    }
}
