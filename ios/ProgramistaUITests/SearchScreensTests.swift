import XCTest

/// Zakładka Szukaj na atrapie (krok 9): wyniki online wg kanałów i wg dni, wszystkie
/// poziomy nawigacji, „Pokaż więcej”, brak sieci (wyniki z pobranych danych), błędy
/// z „Spróbuj ponownie”. Serwer wyszukiwania autora nie jest używany — tylko przykładowe
/// odpowiedzi mostu. Dla każdego ekranu: transkrypt dostępności i audyt.
///
/// Na iPhonie SE wiersze wyników leżą poniżej pola frazy, typów i wiersza stanu, a lista
/// tworzy wiersze leniwie — dlatego test przewija do nich (`scrollTo`, `scrollBack`).
final class SearchScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        // Krok 20 (przebiegi 29 i 30): audyt ekranu wyników w widoku „wg dni” zawieszał się do
        // limitu 10 minut na test — przy tym teście krótszy limit, żeby zawieszenie nie zjadło
        // przebiegu (XCTest zaokrągla w górę do pełnej minuty).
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
        search(session, "wiadomości")
        session.waitForLabel(
            statusRow(session), "label == %@",
            "Znaleziono 100 wyników online. Dostępna jest następna strona."
        )
        session.scrollTo("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja) w wynikach")
        session.checkScreen("szukaj-wyniki")

        session.scrollAndTap("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja)")
        session.wait(session.element("dzien:2026-12-08"), "dzień z wynikami")
        session.checkScreen("szukaj-stacja-dni")

        session.tap("dzien:2026-12-08", "dzień z wynikami")
        let result = session.element("program:19:30|Wiadomości|0")
        session.wait(result, "wynik Wiadomości")
        session.waitForLabel(result, "label == %@", "19:30, Wiadomości, magazyn informacyjny, Telewizja")
        session.checkScreen("szukaj-programy")

        session.tap("program:19:30|Wiadomości|0", "wynik Wiadomości")
        let text = session.element("detailsText")
        session.wait(text, "opis wyniku")
        session.waitForLabel(text, "label == %@", "Najważniejsze wydarzenia dnia w kraju i na świecie.")
        session.checkScreen("szukaj-szczegoly")
    }

    @MainActor
    func test02_byDayAndShowMore() {
        let session = AppSession(tab: "szukaj")
        session.launch()
        search(session, "wiadomości")
        session.waitForLabel(
            statusRow(session), "label == %@",
            "Znaleziono 100 wyników online. Dostępna jest następna strona."
        )
        session.scrollTo("viewModePicker", "wybór widoku wyników")
        session.chooseViewMode("wg dni")
        session.scrollTo("dzien:1995-03-01", "dzień z archiwum")
        session.checkScreen("szukaj-wg-dni")

        session.scrollAndTap("dzien:2026-12-08", "dzień dzisiejszy")
        session.wait(session.element("wynik:tv/teleman/TVP-Info"), "TVP Info w dniu")
        session.checkScreen("szukaj-dzien-stacje")
        session.goBack()

        let more = scrollBack(session, to: "showMoreButton", "Pokaż więcej")
        if more.exists {
            more.tap()
        }
        let status = scrollBack(session, to: "searchStatus", "wiersz stanu", requireHittable: false)
        session.waitForLabel(status, "label == %@", "Znaleziono 104 wyniki online.")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: session.element("showMoreButton"))
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed, "bez kolejnej strony przycisk znika")
        session.checkScreen("szukaj-wiecej")
    }

    /// PLAN.md, krok 9: zachowanie przy braku sieci. Most bez serwera wyszukiwania szuka
    /// w lokalnym indeksie obejrzanych ramówek i mówi, skąd są wyniki i dlaczego.
    @MainActor
    func test03_offlineSearchUsesDownloadedData() {
        let session = AppSession(tab: "szukaj", scenario: "szukaj-bez-sieci")
        session.launch()
        search(session, "teleranek")
        session.waitForLabel(
            statusRow(session), "label == %@",
            "Brak wyników (w pobranych danych). Nie udało się połączyć z serwerem wyszukiwania."
        )
        session.checkScreen("szukaj-bez-sieci-brak-wynikow")

        // Pole frazy jest nad wierszem stanu: po przewinięciu w dół trzeba do niego wrócić.
        scrollBack(session, to: "searchField", "pole frazy")
        search(session, "wiadomości", clearing: "teleranek".count)
        session.waitForLabel(
            statusRow(session), "label == %@",
            "Znaleziono 2 wyniki w pobranych danych. Nie udało się połączyć z serwerem wyszukiwania."
        )
        XCTAssertFalse(session.element("showMoreButton").exists, "bez sieci nie ma następnej strony")
        session.scrollTo("wynik:tv/teleman/TVP-1", "wyniki z pobranych danych")
        session.checkScreen("szukaj-bez-sieci")

        session.scrollAndTap("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja)")
        session.tap("dzien:2026-12-08", "dzień z wynikami")
        session.tap("program:19:30|Wiadomości|0", "wynik Wiadomości")
        let text = session.element("detailsText")
        session.wait(text, "szczegóły bez serwera")
        session.waitForLabel(text, "label == %@", "magazyn informacyjny")
    }

    @MainActor
    func test04_errorsOfferRetry() {
        let session = AppSession(tab: "szukaj", scenario: "szukaj-bledy")
        session.launch()
        search(session, "wiadomości")
        session.waitForLabel(
            statusRow(session), "label == %@",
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
        let status = scrollBack(session, to: "searchStatus", "wiersz stanu", requireHittable: false)
        session.waitForLabel(status, "label == %@", "Błąd wyszukiwania: Nie udało się połączyć z serwerem wyszukiwania.")
        session.scrollTo("wynik:tv/teleman/TVP-1", "wyniki zostają po błędzie")
        session.checkScreen("szukaj-wiecej-blad")

        let retry = scrollBack(session, to: "showMoreButton", "Spróbuj ponownie (Pokaż więcej)")
        if retry.exists {
            retry.tap()
        }
        session.waitForLabel(scrollBack(session, to: "searchStatus", "wiersz stanu", requireHittable: false), "label == %@", "Znaleziono 104 wyniki online.")
    }

    @MainActor
    func test05_resultsLargestTextAndDarkMode() {
        for (largestText, dark, suffix) in [(true, false, "ax5"), (false, true, "ciemny")] {
            let session = AppSession(tab: "szukaj", dark: dark, largestText: largestText)
            session.launch()
            search(session, "wiadomości")
            session.scrollTo("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja) w wynikach", maxSwipes: 20)
            session.screenshot("szukaj-wyniki-\(suffix)")
            session.audit("szukaj-wyniki-\(suffix)")
            session.app.terminate()
        }
    }

    // MARK: - Pomocnicze

    /// Wiersz stanu wyników. Na iPhonie SE leży poniżej pola frazy, przełączników typów
    /// i podpowiedzi — za ekranem, a lista tworzy wiersze leniwie, więc bez przewinięcia
    /// XCUITest go nie widzi (pierwszy przebieg na macOS: „brak elementu”). To tekst, a nie
    /// przycisk: XCUITest nie uznaje go za „do stuknięcia” (`isHittable`) nawet na ekranie,
    /// więc wystarcza, że istnieje (drugi przebieg: `scrollTo` przewinął go poza ekran).
    /// Wolne przesunięcia, żeby nie przeskoczyć wiersza.
    @MainActor
    private func statusRow(_ session: AppSession) -> XCUIElement {
        let target = session.element("searchStatus")
        _ = target.waitForExistence(timeout: 5)
        var swipes = 0
        while !target.exists, swipes < 6 {
            session.app.swipeUp(velocity: .slow)
            swipes += 1
        }
        session.wait(target, "wiersz stanu (po \(swipes) przewinięciach)", timeout: 3)
        return target
    }

    /// Wpisuje frazę i wyszukuje klawiszem Szukaj na klawiaturze (chowa też klawiaturę).
    /// `clearing` — ile znaków wcześniejszej frazy skasować.
    @MainActor
    private func search(_ session: AppSession, _ query: String, clearing: Int = 0) {
        let field = session.element("searchField")
        guard session.wait(field, "pole frazy") else { return }
        field.tap()
        let delete = String(repeating: XCUIKeyboardKey.delete.rawValue, count: clearing)
        field.typeText(delete + query + XCUIKeyboardKey.return.rawValue)
    }

    /// Przewija listę w górę, aż element będzie widoczny (gdy leży nad bieżącym miejscem
    /// listy). Bez przewijania, gdy już jest widoczny — przeciągnięcie w dół na samej
    /// górze listy odświeżyłoby wyniki. `requireHittable: false` dla tekstu (wiersz stanu):
    /// wystarcza, że istnieje.
    @MainActor
    @discardableResult
    private func scrollBack(
        _ session: AppSession, to identifier: String, _ description: String, requireHittable: Bool = true
    ) -> XCUIElement {
        let target = session.element(identifier)
        _ = target.waitForExistence(timeout: 2)
        var swipes = 0
        while (!target.exists || (requireHittable && !target.isHittable)), swipes < 10 {
            session.app.swipeDown(velocity: .slow)
            swipes += 1
        }
        session.wait(target, "\(description) (po \(swipes) przewinięciach w górę)", timeout: 3)
        return target
    }
}
