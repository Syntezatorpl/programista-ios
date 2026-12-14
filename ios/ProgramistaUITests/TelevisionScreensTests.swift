import XCTest

/// Zakładka Telewizja na atrapie: oba widoki, wszystkie poziomy nawigacji, ulubione
/// przesunięciem i z menu kontekstowego, filtr stacji, stany błędu i ładowania, „Pokaż
/// wcześniejsze programy”. Dla każdego ekranu: transkrypt dostępności (porównanie ze wzorcem)
/// i audyt dostępności.
final class TelevisionScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_byChannelDownToDetails() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.checkScreen("tv-wg-kanalow")

        session.tap(Row.tvp1, "stacja TVP 1")
        session.wait(session.element(Row.today), "dzień dzisiejszy TVP 1")
        session.checkScreen("tv-stacja-dni")

        session.tap(Row.today, "dzień dzisiejszy")
        session.wait(session.element(Row.kawa), "pierwszy program")
        session.checkScreen("tv-programy")

        session.tap(Row.kawa, "pierwszy program")
        let text = session.element("detailsText")
        session.wait(text, "opis programu")
        session.waitForLabel(text, "label CONTAINS %@", "Magazyn poranny")
        session.checkScreen("tv-szczegoly")

        // Powrót: lista programów z fokusem na odwiedzonym wierszu.
        session.goBack()
        session.wait(session.element(Row.kawa), "lista programów po powrocie")
    }

    @MainActor
    func test02_byDayThenCategoriesAndNowTv() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.chooseViewMode("wg dni")
        session.wait(session.element(Row.today), "dzień dzisiejszy")
        session.checkScreen("tv-wg-dni")

        session.tap(Row.today, "dzień dzisiejszy")
        session.wait(session.element(Row.tvp1), "TVP 1 w dniu")
        session.checkScreen("tv-dzien-stacje")
        session.tap(Row.tvp1, "TVP 1 w dniu")
        session.wait(session.element(Row.kawa), "programy TVP 1 z widoku wg dni")

        session.goBack()
        session.goBack()
        // Ekrany widoku „wg kategorii” i „Teraz w TV” sprawdzają CategoryScreensTests
        // i NowTvScreensTests; tu tylko przejście z ekranu głównego.
        session.chooseViewMode("wg kategorii")
        session.wait(session.element("kategoria:sport"), "kategoria Sportowe w widoku wg kategorii")

        session.chooseViewMode("wg kanałów")
        session.tap("nowTvLink", "Teraz w TV")
        session.wait(session.element("teraz:naglowek-teraz"), "nagłówek Teraz na ekranie Teraz w TV")
    }

    @MainActor
    func test03_favoritesBySwipeAndContextMenu() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        let tvp1 = session.element(Row.tvp1)
        session.wait(tvp1, "stacja TVP 1")
        // Bez VoiceOver jedna akcja „Dodaj do ulubionych” na elemencie wiersza — z przesunięcia
        // w bok (dziedziczona z komórki listy); menu kontekstowe akcji nie dokłada.
        session.assertRowActions("telewizja bez VoiceOver", row: Row.tvp1, expected: ["Dodaj do ulubionych"])

        // Przesunięcie w bok.
        session.performSwipeAction("Dodaj do ulubionych", on: Row.tvp1, "TVP 1")
        session.waitForLabel(tvp1, "label == %@", "TVP 1, ulubiona")
        session.checkScreen("tv-ulubiona")
        session.performSwipeAction("Usuń z ulubionych", on: Row.tvp1, "TVP 1, ulubiona")
        session.waitForLabel(tvp1, "label == %@", "TVP 1")

        // Menu kontekstowe.
        let polsat = session.element("stacja:teleman/Polsat")
        XCTAssertTrue(session.performContextMenuAction("Dodaj do ulubionych", on: "stacja:teleman/Polsat", "Polsat"))
        session.waitForLabel(polsat, "label == %@", "Polsat, ulubiona")
        XCTAssertTrue(session.performContextMenuAction("Usuń z ulubionych", on: "stacja:teleman/Polsat", "Polsat, ulubiona"))
        session.waitForLabel(polsat, "label == %@", "Polsat")
    }

    @MainActor
    func test04_stationFilter() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.filterStations("sport")
        session.waitUntilGone(session.element(Row.tvp1), "TVP 1 nie pasuje do filtru „sport”")
        session.wait(session.element("stacja:teleman/TVP-Sport"), "TVP Sport po filtrze")
        session.checkScreen("tv-filtr")
    }

    @MainActor
    func test05_programListErrorAndRetry() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        // TVP 2 ma w przykładach nagrany błąd sieci przy ramówce.
        session.tap("stacja:teleman/TVP-2", "stacja TVP 2")
        session.tap(Row.today, "dzień dzisiejszy TVP 2")
        session.wait(session.element("errorText"), "komunikat błędu ramówki")
        session.wait(session.element("retryButton"), "przycisk Spróbuj ponownie")
        session.checkScreen("tv-programy-blad")
        session.element("retryButton").tap()
        session.wait(session.element("errorText"), "błąd po ponowieniu (atrapa nadal zwraca błąd)")
    }

    @MainActor
    func test06_stationListErrorThenRetry() {
        let session = AppSession(tab: "telewizja", scenario: "blad-listy")
        session.launch()
        session.wait(session.element("errorText"), "komunikat błędu listy stacji")
        session.checkScreen("tv-blad-listy")
        session.tap("retryButton", "Spróbuj ponownie")
        session.wait(session.element(Row.tvp1), "stacje po ponowieniu")
    }

    @MainActor
    func test07_loadingState() {
        let session = AppSession(tab: "telewizja", scenario: "wolny")
        session.launch()
        session.wait(session.element("statusLoading"), "wskaźnik ładowania")
        session.checkScreen("tv-ladowanie")
    }

    @MainActor
    func test08_refreshButtonAndMenuCommands() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        let tvp1 = session.element(Row.tvp1)
        session.wait(tvp1, "stacja TVP 1")
        session.tap("refreshButton", "przycisk Odśwież")
        session.wait(tvp1, "stacje po odświeżeniu")
        for command in ["Odśwież", "Wymuś odświeżenie"] {
            session.openFromMenu(command)
            session.wait(tvp1, "stacje po poleceniu „\(command)”")
        }
    }

    /// „Pokaż wcześniejsze programy” na dzisiejszej liście TVP 1 (rozszerzenie spoza wersji
    /// desktop; atrapa `wczesniejsze-programy` — dzień ucięty jak na Teleman.pl): przycisk na
    /// górze listy, po użyciu wcześniejszy program nad dotychczasowymi, ogłoszenie z liczbą,
    /// przycisk znika, stan zostaje po „Odśwież”; program, który trwa — bez opcji przypomnienia.
    @MainActor
    func test09_earlierProgramsOnTodaysList() {
        let session = AppSession(tab: "telewizja", scenario: "wczesniejsze-programy")
        session.launch()
        session.tap(Row.tvp1, "stacja TVP 1")
        session.tap(Row.today, "dzień dzisiejszy TVP 1")
        let button = session.element("earlierProgramsButton")
        guard session.wait(button, "„Pokaż wcześniejsze programy”") else { return }
        XCTAssertEqual(button.label, "Pokaż wcześniejsze programy")
        let kawa = session.element(Row.kawa)
        XCTAssertFalse(kawa.exists, "ucięta lista zaczyna się od Wiadomości")
        XCTAssertLessThan(button.frame.minY, session.element(Row.wiadomosci).frame.minY, "przycisk nad programami")
        session.checkScreen("tv-programy-wczesniejsze")

        button.tap()
        session.wait(kawa, "wcześniejszy program „Kawa czy herbata?”")
        session.waitUntilGone(button, "przycisk po użyciu")
        XCTAssertLessThan(kawa.frame.minY, session.element(Row.wiadomosci).frame.minY, "wcześniejszy program nad dotychczasowymi")
        let lines = session.transcriptLines("tv-programy-po-wczesniejszych", containing: ["Wczytano wcześniejsze programy"])
        XCTAssertTrue(lines.contains("- Wczytano wcześniejsze programy: 1."), "ogłoszenie z liczbą: \(lines)")
        // „Odśwież” w pasku: wcześniejsze programy zostają.
        session.tap("refreshButton", "Odśwież")
        XCTAssertTrue(kawa.waitForExistence(timeout: 10), "wcześniejszy program po „Odśwież”")
        XCTAssertFalse(button.waitForExistence(timeout: 3), "po „Odśwież” bez przycisku")

        // Na końcu, bo przytrzymanie wiersza bez menu kontekstowego może otworzyć szczegóły:
        // program, który trwa (06:00–19:30, „teraz” 19:00) — bez opcji przypomnienia.
        session.openContextMenu(on: kawa)
        XCTAssertFalse(session.button("Przypomnij 15 minut przed").waitForExistence(timeout: 3), "program trwa — bez opcji")
    }
}
