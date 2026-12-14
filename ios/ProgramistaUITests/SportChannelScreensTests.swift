import XCTest

/// Przełącznik „Pokaż tylko programy na żywo” przy kanałach sportowych (stacje z kategorii
/// Sport, reguła w `LiveSportChannels`) — na ekranie dni kanału i na liście programów,
/// z głównej listy Telewizji, z listy zawężonej „Filtrem stacji” i z wyników wyszukiwania.
/// Atrapa: lista transmisji `live_sport.json` (TVP Sport: 2026-12-08 18:00 i 2026-12-09 20:45,
/// Polsat Sport: 2026-12-08 17:30), wyniki „mistrzów” — `search--sport.json` (TVP Sport: dziś
/// 10:00, jutro 20:45 — transmisja — i 23:00). Dla każdego nowego układu transkrypt i audyt;
/// stany „na żywo” mają ten sam układ co przed włączeniem przełącznika, więc sam transkrypt.
final class SportChannelScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_sportChannelFromMainList() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")

        // Kanał spoza kategorii Sport: bez przełącznika.
        session.tap(Row.tvp1, "TVP 1")
        session.wait(session.element(Row.today), "dni TVP 1")
        session.expectNoLiveToggle("dni TVP 1")
        session.goBack()

        session.scrollAndTap("stacja:teleman/TVP-Sport", "TVP Sport")
        session.wait(session.element("dzien:2026-12-10"), "dni TVP Sport")
        if session.wait(session.liveToggle, "przełącznik przy TVP Sport") {
            session.waitForValue(session.liveToggle, "0")
        }
        session.checkScreen("tv-sport-dni")

        // Włączenie: tylko dni z transmisjami na żywo (ogłoszenie z liczbą transmisji kanału).
        session.toggleSwitch("liveOnlyToggle", "przełącznik przy TVP Sport")
        session.waitForValue(session.liveToggle, "1")
        session.waitUntilGone(session.element("dzien:2026-12-10"), "dzień bez transmisji")
        session.wait(session.element("dzien:2026-12-09"), "dzień z transmisją")
        session.checkTranscript("tv-sport-dni-na-zywo")

        session.tap("dzien:2026-12-09", "jutro")
        let match = session.element("program:20:45|Piłka nożna: Liga Mistrzów|0")
        session.wait(match, "transmisja na żywo")
        if session.wait(session.liveToggle, "przełącznik na liście programów") {
            session.waitForValue(session.liveToggle, "1")
        }
        session.checkTranscript("tv-sport-programy-na-zywo")

        // Opis transmisji jak w kategorii Sport (`category_details`).
        session.tap("program:20:45|Piłka nożna: Liga Mistrzów|0", "transmisja na żywo")
        let text = session.element("detailsText")
        session.wait(text, "opis transmisji")
        session.waitForLabel(text, "label CONTAINS %@", "Transmisja meczu.")

        // Wyłączenie na ekranie dni: znów wszystkie dni.
        session.goBack()
        session.goBack()
        session.toggleSwitch("liveOnlyToggle", "przełącznik przy TVP Sport")
        session.waitForValue(session.liveToggle, "0")
        session.wait(session.element("dzien:2026-12-10"), "wszystkie dni po wyłączeniu")
    }

    @MainActor
    func test02_filteredListAndEmptyDay() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.filterStations("sport")
        session.waitUntilGone(session.element(Row.tvp1), "TVP 1 po filtrze „sport”")
        session.tap("stacja:teleman/Polsat-Sport", "Polsat Sport z listy po filtrze")
        session.wait(session.element("dzien:2026-12-10"), "dni Polsat Sport")
        session.wait(session.liveToggle, "przełącznik przy Polsat Sport")

        // Dzień bez transmisji: przełącznik na liście programów, pusty wynik z komunikatem.
        session.tap("dzien:2026-12-10", "dzień bez transmisji")
        session.wait(session.element(Row.kawa), "zwykła ramówka dnia")
        session.toggleSwitch("liveOnlyToggle", "przełącznik na liście programów")
        session.waitForValue(session.liveToggle, "1")
        let empty = session.element("emptyText")
        if session.wait(empty, "komunikat pustej listy") {
            session.waitForLabel(empty, "label == %@", "Brak transmisji na żywo dla wybranego kanału i dnia.")
        }
        session.checkScreen("tv-sport-programy-pusty")

        // Wspólny filtr: ekran dni pod spodem pokazuje już tylko dni z transmisjami.
        session.goBack()
        session.waitUntilGone(session.element("dzien:2026-12-10"), "dzień bez transmisji po powrocie")
        session.wait(session.element(Row.today), "dzień z transmisją Polsat Sport")
    }

    @MainActor
    func test03_sportStationInSearchResults() {
        let session = AppSession(tab: "szukaj")
        session.launch()
        session.searchFor("mistrzów")

        // Stacja spoza kategorii Sport: bez przełącznika.
        session.scrollAndTap("wynik:tv/teleman/Polsat", "Polsat w wynikach")
        session.wait(session.element("dzien:2026-12-09"), "dzień z wynikami Polsatu")
        session.expectNoLiveToggle("dni wyników Polsatu")
        session.goBack()

        session.scrollAndTap("wynik:tv/teleman/TVP-Sport", "TVP Sport w wynikach")
        session.wait(session.element(Row.today), "dni z wynikami TVP Sport")
        session.wait(session.liveToggle, "przełącznik przy TVP Sport w wynikach")
        session.checkScreen("szukaj-sport-dni")

        session.toggleSwitch("liveOnlyToggle", "przełącznik przy TVP Sport w wynikach")
        session.waitForValue(session.liveToggle, "1")
        session.waitUntilGone(session.element(Row.today), "dzień bez transmisji wśród wyników")
        session.wait(session.element("dzien:2026-12-09"), "dzień z transmisją wśród wyników")
        session.checkTranscript("szukaj-sport-dni-na-zywo")

        session.tap("dzien:2026-12-09", "dzień z transmisją")
        session.wait(session.element("program:20:45|Piłka nożna: Liga Mistrzów|0"), "wynik na żywo")
        session.waitUntilGone(session.element("program:23:00|Magazyn Ligi Mistrzów|0"), "wynik, który nie jest transmisją")
        session.checkTranscript("szukaj-sport-programy-na-zywo")
    }

    /// Reguła według kategorii Sport. Atrapa `kategoria-sport`: w kategorii Sport jest także
    /// „Polsat” — stacja bez „sport” w nazwie (w miejscu CANAL+ Extra 1–4 i Extreme Channel);
    /// ma przełącznik. TVP 1 spoza kategorii — nie.
    @MainActor
    func test04_sportCategoryStationWithoutSportInName() {
        let session = AppSession(tab: "telewizja", scenario: "kategoria-sport")
        session.launch()
        session.wait(session.element("stacja:teleman/Polsat"), "stacja Polsat")

        session.tap("stacja:teleman/Polsat", "Polsat (kategoria Sport)")
        session.wait(session.element(Row.today), "dni Polsatu")
        if session.wait(session.liveToggle, "przełącznik przy stacji z kategorii Sport bez „sport” w nazwie") {
            session.waitForValue(session.liveToggle, "0")
            // Włączenie: Polsat nie ma transmisji na liście (`live_sport.json`) — komunikat.
            session.toggleSwitch("liveOnlyToggle", "przełącznik przy Polsacie")
            session.waitForValue(session.liveToggle, "1")
            let empty = session.element("emptyText")
            if session.wait(empty, "komunikat pustej listy") {
                session.waitForLabel(empty, "label == %@", "Brak transmisji na żywo dla wybranego kanału.")
            }
            session.toggleSwitch("liveOnlyToggle", "przełącznik przy Polsacie")
            session.waitForValue(session.liveToggle, "0")
        }
        session.goBack()

        // Kanał spoza kategorii: bez przełącznika.
        session.tap(Row.tvp1, "TVP 1 (spoza kategorii Sport)")
        session.wait(session.element(Row.today), "dni TVP 1")
        session.expectNoLiveToggle("dni TVP 1 przy regule kategorii")
    }
}
