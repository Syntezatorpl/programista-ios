import XCTest

/// Zakładka Telewizja na atrapie (krok 7): oba widoki, wszystkie poziomy nawigacji,
/// ulubione trzema drogami, filtr stacji, stany błędu i ładowania. Dla każdego ekranu:
/// transkrypt dostępności (porównanie ze wzorcem) i audyt dostępności.
final class TelevisionScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_byChannelDownToDetails() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        session.checkScreen("tv-wg-kanalow")

        session.tap("stacja:teleman/TVP-1", "stacja TVP 1")
        session.wait(session.element("dzien:2026-12-08"), "dzień dzisiejszy TVP 1")
        session.checkScreen("tv-stacja-dni")

        session.tap("dzien:2026-12-08", "dzień dzisiejszy")
        session.wait(session.element("program:06:00|Kawa czy herbata?|0"), "pierwszy program")
        session.checkScreen("tv-programy")

        session.tap("program:06:00|Kawa czy herbata?|0", "pierwszy program")
        let text = session.element("detailsText")
        session.wait(text, "opis programu")
        session.waitForLabel(text, "label CONTAINS %@", "Magazyn poranny")
        session.checkScreen("tv-szczegoly")

        // Powrót: lista programów z fokusem na odwiedzonym wierszu.
        session.goBack()
        session.wait(session.element("program:06:00|Kawa czy herbata?|0"), "lista programów po powrocie")
    }

    @MainActor
    func test02_byDayThenCategoriesAndNowTv() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        session.chooseViewMode("wg dni")
        session.wait(session.element("dzien:2026-12-08"), "dzień dzisiejszy")
        session.checkScreen("tv-wg-dni")

        session.tap("dzien:2026-12-08", "dzień dzisiejszy")
        session.wait(session.element("stacja:teleman/TVP-1"), "TVP 1 w dniu")
        session.checkScreen("tv-dzien-stacje")
        session.tap("stacja:teleman/TVP-1", "TVP 1 w dniu")
        session.wait(session.element("program:06:00|Kawa czy herbata?|0"), "programy TVP 1 z widoku wg dni")

        session.goBack()
        session.goBack()
        // Krok 8: ekrany widoku „wg kategorii” i „Teraz w TV” sprawdzają
        // CategoryScreensTests i NowTvScreensTests; tu tylko przejście z ekranu głównego.
        session.chooseViewMode("wg kategorii")
        session.wait(session.element("kategoria:sport"), "kategoria Sportowe w widoku wg kategorii")

        session.chooseViewMode("wg kanałów")
        session.tap("nowTvLink", "Teraz w TV")
        session.wait(session.element("teraz:naglowek-teraz"), "nagłówek Teraz na ekranie Teraz w TV")
    }

    @MainActor
    func test03_favoritesByCustomActionSwipeAndContextMenu() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        let tvp1 = session.element("stacja:teleman/TVP-1")
        session.wait(tvp1, "stacja TVP 1")
        // Bez VoiceOver jedna akcja „Dodaj do ulubionych” na elemencie wiersza — z przesunięcia
        // w bok (dziedziczona z komórki listy); menu kontekstowe akcji nie dokłada.
        let counts = session.printRowActions("telewizja bez VoiceOver", row: "stacja:teleman/TVP-1", action: "Dodaj do ulubionych")
        XCTAssertEqual(counts?.runtime, 1, "bez VoiceOver: liczba akcji „Dodaj do ulubionych” na elemencie wiersza")

        // Przycisk przesunięcia — VoiceOver na urządzeniu wystawia go na pokrętle „Akcje”
        // (krok 17: bez drugiej, jawnej akcji o tej samej nazwie).
        session.performSwipeAction("Dodaj do ulubionych", on: "stacja:teleman/TVP-1", "TVP 1")
        session.waitForLabel(tvp1, "label == %@", "TVP 1, ulubiona")
        session.checkScreen("tv-ulubiona")
        session.performSwipeAction("Usuń z ulubionych", on: "stacja:teleman/TVP-1", "TVP 1, ulubiona")
        session.waitForLabel(tvp1, "label == %@", "TVP 1")

        // Przesunięcie w bok.
        let polsat = session.element("stacja:teleman/Polsat")
        polsat.swipeLeft()
        let swipeButton = session.button("Dodaj do ulubionych")
        if session.wait(swipeButton, "przycisk przesunięcia „Dodaj do ulubionych”") {
            swipeButton.tap()
        }
        session.waitForLabel(polsat, "label == %@", "Polsat, ulubiona")

        // Menu kontekstowe.
        polsat.press(forDuration: 1.5)
        let menuButton = session.button("Usuń z ulubionych")
        if session.wait(menuButton, "pozycja menu kontekstowego „Usuń z ulubionych”") {
            menuButton.tap()
        }
        session.waitForLabel(polsat, "label == %@", "Polsat")
    }

    @MainActor
    func test04_stationFilter() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        let field = session.app.searchFields.firstMatch
        if session.wait(field, "pole filtru stacji") {
            field.tap()
            // Klawisz Return (Szukaj) chowa klawiaturę; filtr zostaje w polu.
            field.typeText("sport" + XCUIKeyboardKey.return.rawValue)
        }
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: session.element("stacja:teleman/TVP-1"))
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed, "TVP 1 nie pasuje do filtru „sport”")
        session.wait(session.element("stacja:teleman/TVP-Sport"), "TVP Sport po filtrze")
        session.checkScreen("tv-filtr")
    }

    @MainActor
    func test05_programListErrorAndRetry() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        // TVP 2 ma w przykładach nagrany błąd sieci przy ramówce.
        session.tap("stacja:teleman/TVP-2", "stacja TVP 2")
        session.tap("dzien:2026-12-08", "dzień dzisiejszy TVP 2")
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
        session.wait(session.element("stacja:teleman/TVP-1"), "stacje po ponowieniu")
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
        let tvp1 = session.element("stacja:teleman/TVP-1")
        session.wait(tvp1, "stacja TVP 1")
        session.tap("refreshButton", "przycisk Odśwież")
        session.wait(tvp1, "stacje po odświeżeniu")
        for command in ["Odśwież", "Wymuś odświeżenie"] {
            session.tap("moreMenu", "menu Więcej")
            let item = session.button(command)
            if session.wait(item, "polecenie „\(command)”") {
                item.tap()
            }
            session.wait(tvp1, "stacje po poleceniu „\(command)”")
        }
    }
}
