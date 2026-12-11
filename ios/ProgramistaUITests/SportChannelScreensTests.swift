import XCTest

/// Krok 18, część A: przełącznik „Pokaż tylko programy na żywo” przy kanałach sportowych
/// (nazwa ze słowem „sport”) — na ekranie dni kanału i na liście programów, z głównej listy
/// Telewizji, z listy zawężonej „Filtrem stacji” i z wyników wyszukiwania. Atrapa: lista
/// transmisji `live_sport.json` (TVP Sport: 2026-12-08 18:00 i 2026-12-09 20:45, Polsat Sport:
/// 2026-12-08 17:30), wyniki „mistrzów” — `search--sport.json` (TVP Sport: dziś 10:00, jutro
/// 20:45 — transmisja — i 23:00). Dla każdego nowego stanu transkrypt i audyt.
///
/// Część B: punkt 11 testu na telefonie („przycisk, przycisk” na „Widok” i „Więcej”) —
/// surowe dane dostępności obu kontrolek w konfiguracji aplikacji, otwarcie menu stuknięciem
/// i wybór pozycji, aktywacja jak VoiceOver. Warianty (`MenuControlVariant`) można włączyć
/// zmiennymi środowiska `PROGRAMISTA_UI_WARIANT_WIDOK` i `PROGRAMISTA_UI_WARIANT_WIECEJ`.
final class SportChannelScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    // MARK: - Część A

    @MainActor
    func test01_sportChannelFromMainList() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")

        // Kanał bez „sport” w nazwie: bez przełącznika.
        session.tap("stacja:teleman/TVP-1", "TVP 1")
        session.wait(session.element("dzien:2026-12-08"), "dni TVP 1")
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
        session.checkScreen("tv-sport-dni-na-zywo")

        session.tap("dzien:2026-12-09", "jutro")
        let match = session.element("program:20:45|Piłka nożna: Liga Mistrzów|0")
        session.wait(match, "transmisja na żywo")
        if session.wait(session.liveToggle, "przełącznik na liście programów") {
            session.waitForValue(session.liveToggle, "1")
        }
        session.checkScreen("tv-sport-programy-na-zywo")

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
        let field = session.app.searchFields.firstMatch
        if session.wait(field, "pole filtru stacji") {
            field.tap()
            field.typeText("sport" + XCUIKeyboardKey.return.rawValue)
        }
        session.waitUntilGone(session.element("stacja:teleman/TVP-1"), "TVP 1 po filtrze „sport”")
        session.tap("stacja:teleman/Polsat-Sport", "Polsat Sport z listy po filtrze")
        session.wait(session.element("dzien:2026-12-10"), "dni Polsat Sport")
        session.wait(session.liveToggle, "przełącznik przy Polsat Sport")

        // Dzień bez transmisji: przełącznik na liście programów, pusty wynik z komunikatem.
        session.tap("dzien:2026-12-10", "dzień bez transmisji")
        session.wait(session.element("program:06:00|Kawa czy herbata?|0"), "zwykła ramówka dnia")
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
        session.wait(session.element("dzien:2026-12-08"), "dzień z transmisją Polsat Sport")
    }

    @MainActor
    func test03_sportStationInSearchResults() {
        let session = AppSession(tab: "szukaj")
        session.launch()
        session.searchFor("mistrzów")

        // Stacja bez „sport” w nazwie: bez przełącznika.
        session.scrollAndTap("wynik:tv/teleman/Polsat", "Polsat w wynikach")
        session.wait(session.element("dzien:2026-12-09"), "dzień z wynikami Polsatu")
        session.expectNoLiveToggle("dni wyników Polsatu")
        session.goBack()

        session.scrollAndTap("wynik:tv/teleman/TVP-Sport", "TVP Sport w wynikach")
        session.wait(session.element("dzien:2026-12-08"), "dni z wynikami TVP Sport")
        session.wait(session.liveToggle, "przełącznik przy TVP Sport w wynikach")
        session.checkScreen("szukaj-sport-dni")

        session.toggleSwitch("liveOnlyToggle", "przełącznik przy TVP Sport w wynikach")
        session.waitForValue(session.liveToggle, "1")
        session.waitUntilGone(session.element("dzien:2026-12-08"), "dzień bez transmisji wśród wyników")
        session.wait(session.element("dzien:2026-12-09"), "dzień z transmisją wśród wyników")
        session.checkScreen("szukaj-sport-dni-na-zywo")

        session.tap("dzien:2026-12-09", "dzień z transmisją")
        session.wait(session.element("program:20:45|Piłka nożna: Liga Mistrzów|0"), "wynik na żywo")
        session.waitUntilGone(session.element("program:23:00|Magazyn Ligi Mistrzów|0"), "wynik, który nie jest transmisją")
        session.checkScreen("szukaj-sport-programy-na-zywo")
    }

    /// Krok 19: reguła według kategorii Sport (decyzja właściciela z 2026-12-10). Atrapa
    /// `kategoria-sport`: w kategorii Sport jest także „Polsat” — stacja bez „sport” w nazwie
    /// (w miejscu CANAL+ Extra 1–4 i Extreme Channel); ma przełącznik. TVP 1 spoza kategorii — nie.
    @MainActor
    func test04_sportCategoryStationWithoutSportInName() {
        let session = AppSession(tab: "telewizja", scenario: "kategoria-sport")
        session.launch()
        session.wait(session.element("stacja:teleman/Polsat"), "stacja Polsat")

        session.tap("stacja:teleman/Polsat", "Polsat (kategoria Sport)")
        session.wait(session.element("dzien:2026-12-08"), "dni Polsatu")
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
        session.tap("stacja:teleman/TVP-1", "TVP 1 (spoza kategorii Sport)")
        session.wait(session.element("dzien:2026-12-08"), "dni TVP 1")
        session.expectNoLiveToggle("dni TVP 1 przy regule kategorii")
    }

    // MARK: - Część B: „przycisk, przycisk”

    /// Kontrolki z menu w konfiguracji aplikacji (`MenuControlKind.applied`: „Więcej” bez
    /// publicznej cechy przycisku, „Widok” bez zmian). Warianty porównał przebieg 17
    /// (dziennik, „Krok 18”): „bez-cechy-przycisku” przeszedł, „polaczony” odpadł.
    @MainActor
    func test10_menuControls() {
        checkMenuControls(variant: nil)
    }

    /// Wariant na obu kontrolkach (`nil` — konfiguracja aplikacji): diagnostyka, linie
    /// transkryptu, otwarcie menu stuknięciem i wybór pozycji (warunek wariantu), a dla
    /// informacji — aktywacja jak VoiceOver (stuknięcie dwukrotne).
    @MainActor
    private func checkMenuControls(variant name: String?) {
        let session = AppSession(tab: "telewizja")
        if let name {
            session.app.launchEnvironment["PROGRAMISTA_UI_WARIANT_WIDOK"] = name
            session.app.launchEnvironment["PROGRAMISTA_UI_WARIANT_WIECEJ"] = name
        }
        let variant = name ?? "aplikacji"
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        session.printControlDiagnostics("wariant \(variant)", ["viewModePicker", "moreMenu", "refreshButton"])
        let transcript = session.readTranscript("kontrolki-\(variant)") ?? ""
        let lines = transcript.split(separator: "\n").filter { $0.contains("Widok") || $0.contains("Więcej") || $0.contains("Odśwież") }
        print("PROGRAMISTA-WARIANT \(variant) transkrypt:\n" + lines.joined(separator: "\n"))

        // „Widok”: stuknięcie otwiera menu, „wg dni” zmienia widok.
        session.tap("viewModePicker", "Widok (\(variant))")
        let byDay = session.button("wg dni")
        let viewOpened = byDay.waitForExistence(timeout: 5)
        if viewOpened { byDay.tap() }
        let viewChanged = session.element("dzien:2026-12-08").waitForExistence(timeout: 5)
        print("PROGRAMISTA-WARIANT \(variant) widok-stukniecie: menu \(viewOpened ? "otwarte" : "NIE otwarte"), widok \(viewChanged ? "zmieniony" : "NIE zmieniony")")
        XCTAssertTrue(viewOpened && viewChanged, "Wariant „\(variant)”: stuknięcie „Widok” nie otworzyło menu albo nie zmieniło widoku")

        // „Widok” jak VoiceOver (informacyjnie): menu i powrót do „wg kanałów”.
        let route = session.activateLikeVoiceOver("viewModePicker")
        let byChannel = session.button("wg kanałów")
        let viewActivated = byChannel.waitForExistence(timeout: 5)
        if viewActivated { byChannel.tap() }
        let back = session.element("stacja:teleman/TVP-1").waitForExistence(timeout: 5)
        print("PROGRAMISTA-WARIANT \(variant) widok-aktywacja: \(route); menu \(viewActivated ? "otwarte" : "NIE otwarte"), widok \(back ? "zmieniony" : "NIE zmieniony")")
        if !back {
            session.chooseViewMode("wg kanałów")
        }

        // „Więcej”: stuknięcie otwiera menu, „Programy archiwalne” otwiera ekran.
        session.tap("moreMenu", "Więcej (\(variant))")
        let archive = session.button("Programy archiwalne")
        let moreOpened = archive.waitForExistence(timeout: 5)
        if moreOpened { archive.tap() }
        let archiveShown = session.element("archiveHint").waitForExistence(timeout: 8)
        print("PROGRAMISTA-WARIANT \(variant) wiecej-stukniecie: menu \(moreOpened ? "otwarte" : "NIE otwarte"), ekran \(archiveShown ? "otwarty" : "NIE otwarty")")
        XCTAssertTrue(moreOpened && archiveShown, "Wariant „\(variant)”: stuknięcie „Więcej” nie otworzyło menu albo ekranu")
        if archiveShown {
            session.goBack()
            session.wait(session.element("stacja:teleman/TVP-1"), "powrót do Telewizji")
        }

        // „Więcej” jak VoiceOver (informacyjnie).
        let moreRoute = session.activateLikeVoiceOver("moreMenu")
        let about = session.button("O programie")
        let moreActivated = about.waitForExistence(timeout: 5)
        if moreActivated { about.tap() }
        let aboutShown = session.element("screenHeading").waitForExistence(timeout: 8)
        print("PROGRAMISTA-WARIANT \(variant) wiecej-aktywacja: \(moreRoute); menu \(moreActivated ? "otwarte" : "NIE otwarte"), ekran \(aboutShown ? "otwarty" : "NIE otwarty")")
    }
}
