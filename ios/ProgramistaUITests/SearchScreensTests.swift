import XCTest

/// Zakładka Szukaj na atrapie: wyniki online wg kanałów i wg dni, wszystkie poziomy
/// nawigacji, „Pokaż więcej”, brak sieci (wyniki z pobranych danych), błędy z „Spróbuj
/// ponownie”. Serwer wyszukiwania autora nie jest używany — tylko przykładowe odpowiedzi
/// mostu. Dla każdego ekranu: transkrypt dostępności i audyt.
///
/// Na iPhonie SE wiersze wyników leżą poniżej pola frazy, typów i wiersza stanu, a lista
/// tworzy wiersze leniwie — dlatego test przewija do nich (`scrollTo`, `scrollBackTo`).
final class SearchScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        // Audyt ekranu wyników w widoku „wg dni” potrafi zawiesić się do limitu czasu testu —
        // przy tym teście krótszy limit, żeby zawieszenie nie zjadło przebiegu (XCTest zaokrągla
        // w górę do pełnej minuty).
        if name.contains("test02_byDayAndShowMore") {
            executionTimeAllowance = 180
        }
        continueAfterFailure = true
    }

    @MainActor
    func test01_onlineResultsDownToDetails() {
        let session = AppSession(tab: "szukaj")
        session.launch()
        session.wait(session.element("searchField"), "pole frazy")
        session.wait(session.element("typ-archive"), "przełącznik Archiwum")
        session.checkScreen("szukaj-start")

        // Atrapa dopasowuje przykład do frazy „wiadomości” (także z polską literą).
        session.searchFor("wiadomości")
        session.waitForLabel(
            session.searchStatus(), "label == %@",
            "Znaleziono 100 wyników online. Dostępna jest następna strona."
        )
        session.scrollTo("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja) w wynikach")
        session.checkScreen("szukaj-wyniki")

        session.scrollAndTap("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja)")
        session.wait(session.element(Row.today), "dzień z wynikami")
        session.checkScreen("szukaj-stacja-dni")

        session.tap(Row.today, "dzień z wynikami")
        let result = session.element(Row.wiadomosci)
        session.wait(result, "wynik Wiadomości")
        session.waitForLabel(result, "label == %@", "19:30, Wiadomości, magazyn informacyjny, Telewizja")
        session.checkScreen("szukaj-programy")

        session.tap(Row.wiadomosci, "wynik Wiadomości")
        let text = session.element("detailsText")
        session.wait(text, "opis wyniku")
        session.waitForLabel(text, "label == %@", "Najważniejsze wydarzenia dnia w kraju i na świecie.")
        session.checkScreen("szukaj-szczegoly")
    }

    @MainActor
    func test02_byDayAndShowMore() {
        let session = AppSession(tab: "szukaj")
        session.launch()
        session.searchFor("wiadomości")
        session.waitForLabel(
            session.searchStatus(), "label == %@",
            "Znaleziono 100 wyników online. Dostępna jest następna strona."
        )
        session.scrollTo("viewModePicker", "wybór widoku wyników")
        session.chooseViewMode("wg dni")
        session.scrollTo("dzien:1995-03-01", "dzień z archiwum")
        session.checkScreen("szukaj-wg-dni")

        session.scrollAndTap(Row.today, "dzień dzisiejszy")
        session.wait(session.element("wynik:tv/teleman/TVP-Info"), "TVP Info w dniu")
        session.checkScreen("szukaj-dzien-stacje")
        session.goBack()

        let more = session.scrollBackTo("showMoreButton", "Pokaż więcej", velocity: .slow)
        if more.exists {
            more.tap()
        }
        let status = session.searchStatusAbove()
        session.waitForLabel(status, "label == %@", "Znaleziono 104 wyniki online.")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: session.element("showMoreButton"))
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed, "bez kolejnej strony przycisk znika")
        session.checkScreen("szukaj-wiecej")
    }

    /// Brak sieci: most bez serwera wyszukiwania szuka w lokalnym indeksie obejrzanych ramówek
    /// i mówi, skąd są wyniki i dlaczego.
    @MainActor
    func test03_offlineSearchUsesDownloadedData() {
        let session = AppSession(tab: "szukaj", scenario: "szukaj-bez-sieci")
        session.launch()
        session.searchFor("teleranek")
        session.waitForLabel(
            session.searchStatus(), "label == %@",
            "Brak wyników (w pobranych danych). Nie udało się połączyć z serwerem wyszukiwania."
        )
        session.checkScreen("szukaj-bez-sieci-brak-wynikow")

        // Pole frazy jest nad wierszem stanu: po przewinięciu w dół trzeba do niego wrócić.
        session.scrollBackTo("searchField", "pole frazy", velocity: .slow)
        session.searchFor("wiadomości", clearing: "teleranek".count)
        session.waitForLabel(
            session.searchStatus(), "label == %@",
            "Znaleziono 2 wyniki w pobranych danych. Nie udało się połączyć z serwerem wyszukiwania."
        )
        XCTAssertFalse(session.element("showMoreButton").exists, "bez sieci nie ma następnej strony")
        session.scrollTo("wynik:tv/teleman/TVP-1", "wyniki z pobranych danych")
        session.checkScreen("szukaj-bez-sieci")

        session.scrollAndTap("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja)")
        session.tap(Row.today, "dzień z wynikami")
        session.tap(Row.wiadomosci, "wynik Wiadomości")
        let text = session.element("detailsText")
        session.wait(text, "szczegóły bez serwera")
        session.waitForLabel(text, "label == %@", "magazyn informacyjny")
    }

    @MainActor
    func test04_errorsOfferRetry() {
        let session = AppSession(tab: "szukaj", scenario: "szukaj-bledy")
        session.launch()
        session.searchFor("wiadomości")
        session.waitForLabel(
            session.searchStatus(), "label == %@",
            "Błąd wyszukiwania: Nie udało się odczytać lub zapisać bazy danych aplikacji."
        )
        session.scrollTo("retryButton", "Spróbuj ponownie po błędzie wyszukiwania")
        session.checkScreen("szukaj-blad")

        session.scrollAndTap("retryButton", "Spróbuj ponownie")
        let more = session.scrollTo("showMoreButton", "Pokaż więcej")
        if more.exists {
            more.tap()
        }
        session.waitForLabel(more, "label == %@", "Spróbuj ponownie")
        let status = session.searchStatusAbove()
        session.waitForLabel(status, "label == %@", "Błąd wyszukiwania: Nie udało się połączyć z serwerem wyszukiwania.")
        session.scrollTo("wynik:tv/teleman/TVP-1", "wyniki zostają po błędzie")
        session.checkScreen("szukaj-wiecej-blad")

        let retry = session.scrollBackTo("showMoreButton", "Spróbuj ponownie (Pokaż więcej)", velocity: .slow)
        if retry.exists {
            retry.tap()
        }
        session.waitForLabel(session.searchStatusAbove(), "label == %@", "Znaleziono 104 wyniki online.")
    }

    @MainActor
    func test05_resultsLargestTextAndDarkMode() {
        for (largestText, dark, suffix) in [(true, false, "ax5"), (false, true, "ciemny")] {
            let session = AppSession(tab: "szukaj", dark: dark, largestText: largestText)
            session.launch()
            session.searchFor("wiadomości")
            session.scrollTo("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja) w wynikach", maxSwipes: 20)
            session.screenshot("szukaj-wyniki-\(suffix)")
            session.audit("szukaj-wyniki-\(suffix)")
            session.app.terminate()
        }
    }

    /// „Pokaż więcej”, gdy druga strona wyników dokłada 20 nowych stacji (atrapa
    /// `szukaj-nowe-stacje`): ogłoszenie mówi, ile stacji doszło, wiersze mają liczbę wyników,
    /// a nowe wiersze na końcu dłuższej niż ekran listy są osiągalne przewijaniem (jak
    /// przesunięcie trzema palcami) i dają się otworzyć.
    @MainActor
    func test06_showMoreAddsReachableStations() {
        let session = AppSession(tab: "szukaj", scenario: "szukaj-nowe-stacje")
        session.launch()
        session.searchFor("wiadomości")
        let info = session.element("wynik:tv/teleman/TVP-Info")
        session.scrollTo("wynik:tv/teleman/TVP-Info", "TVP Info")
        session.waitForLabel(info, "label == %@", "TVP Info, 96 wyników")
        // Przycisk leży tuż pod widocznym obszarem: na symulatorze x86_64 zwykłe przewinięcie
        // potrafi go minąć aż do samej góry listy, więc przewijanie jest wolne.
        session.scrollBackTo("showMoreButton", "Pokaż więcej", velocity: .slow).tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: session.element("showMoreButton"))
        XCTWaiter().wait(for: [gone], timeout: 10)
        let lines = session.transcriptLines("szukaj-nowe-stacje", containing: ["Dodano", "Kanał 01", "Kanał 20"])
        print("PROGRAMISTA-SZUKAJ po „Pokaż więcej”: \(lines)")
        XCTAssertTrue(lines.contains("- Dodano 24 wyniki. Razem: 124. Nowe stacje: 20."), "ogłoszenie z liczbą nowych stacji: \(lines)")
        XCTAssertTrue(lines.contains { $0.contains("Kanał 20, 1 wynik — przycisk") }, "ostatnia nowa stacja w transkrypcie (osiągalna dla VoiceOver)")
        // Nowe wiersze na końcu długiej listy: przewinięcie do ostatniego i otwarcie.
        let last = session.scrollTo("wynik:tv/teleman/Kanal-20", "Kanał 20 — ostatnia nowa stacja", maxSwipes: 20)
        XCTAssertTrue(last.isHittable, "Kanał 20 na ekranie po przewinięciu")
        session.waitForLabel(info, "label == %@", "TVP Info, 100 wyników")
        last.tap()
        XCTAssertTrue(session.element(Row.today).waitForExistence(timeout: 10), "dni nowej stacji")
    }
}
