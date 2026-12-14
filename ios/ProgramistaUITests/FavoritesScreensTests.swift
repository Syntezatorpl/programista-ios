import XCTest

/// Zakładka Ulubione na atrapie (krok 8): sekcje Radio i Telewizja (od kroku 17 wiersze
/// bez prefiksu „Radio: ” / „TV: ”), wejście w ulubioną przez dni i programy do szczegółów,
/// usuwanie (przesunięcie w bok — dla VoiceOver akcja niestandardowa, menu kontekstowe,
/// tryb edycji, w którym aktywacja wiersza usuwa stację), ogłoszenie po usunięciu, pusta
/// lista, widok „wg dni”. Dla każdego ekranu: transkrypt dostępności i audyt; lista także
/// przy największym Dynamic Type i w trybie ciemnym.
///
/// Atrapa: lista ulubionych to przykład `list_sources--favorites` (Radio: Polskie Radio
/// Jedynka, TV: TVP 1). Usunięcie zmienia listę na ekranie, ale ponowne wczytanie listy
/// znów dałoby przykład, więc testy nie odświeżają listy po usunięciu. Przykładów
/// `days_for_source` i `sources_for_day` dla ulubionych nie ma — atrapa odpowiada
/// przykładami Telewizji.
///
/// Krok 17: bez przycisku „Usuń z ulubionych: …” nad listą i bez klawisza Delete
/// (punkt 52 testu na telefonie; PLAN.md, sekcja 5).
///
/// Testy usuwają menu kontekstowym, akcją nazwaną (jak przy VoiceOver) i w trybie edycji.
final class FavoritesScreensTests: XCTestCase {
    static let radio = "ulubiona:radio/polskieradio/jedynka"
    static let tv = "ulubiona:tv/teleman/TVP-1"

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_listDaysProgramsAndBack() {
        let session = AppSession(tab: "ulubione")
        session.launch()
        session.wait(session.element(Self.radio), "Polskie Radio Jedynka")
        session.wait(session.element(Self.tv), "TVP 1")
        session.waitForLabel(session.element(Self.tv), "label == %@", "TVP 1")
        session.checkScreen("ulubione-lista")

        session.tap(Self.tv, "TV: TVP 1")
        session.wait(session.element("dzien:2026-12-08"), "dzień dzisiejszy TV: TVP 1")
        session.checkScreen("ulubione-stacja-dni")

        session.tap("dzien:2026-12-08", "dzień dzisiejszy")
        session.wait(session.element("program:06:00|Kawa czy herbata?|0"), "pierwszy program")
        session.checkScreen("ulubione-programy")

        session.tap("program:06:00|Kawa czy herbata?|0", "pierwszy program")
        session.wait(session.element("detailsHeader"), "nagłówek szczegółów")
        session.wait(session.element("detailsText"), "opis programu")

        // Powrót do listy: bez przycisku nad listą (krok 17), wiersze jak przed wejściem.
        session.goBack()
        session.goBack()
        session.goBack()
        session.wait(session.element(Self.tv), "TVP 1 po powrocie")
        XCTAssertFalse(session.element("removeFavoriteButton").exists, "bez przycisku „Usuń z ulubionych: …” nad listą")
        session.checkScreen("ulubione-po-powrocie")
    }

    @MainActor
    func test02_removeByContextMenuToEmptyList() {
        let session = AppSession(tab: "ulubione")
        session.launch()
        let radio = session.element(Self.radio)
        session.wait(radio, "Polskie Radio Jedynka")

        // Menu kontekstowe (krok 19: w Ulubionych bez przesunięcia w bok).
        session.performContextMenuAction("Usuń z ulubionych", on: Self.radio, "Polskie Radio Jedynka")
        session.waitUntilGone(radio, "Polskie Radio Jedynka po usunięciu")
        session.wait(session.element(Self.tv), "TVP 1 zostaje")
        session.checkScreen("ulubione-po-usunieciu")

        // Menu kontekstowe (stuknięcie dwukrotne i przytrzymanie).
        let tv = session.element(Self.tv)
        tv.press(forDuration: 1.5)
        let menuButton = session.button("Usuń z ulubionych")
        if session.wait(menuButton, "pozycja menu kontekstowego „Usuń z ulubionych”") {
            menuButton.tap()
        }
        session.waitUntilGone(tv, "TVP 1 po usunięciu z menu kontekstowego")
        session.wait(session.element("emptyText"), "komunikat pustej listy")
        session.wait(session.element("emptyHint"), "podpowiedź pustej listy")
        session.checkScreen("ulubione-pusta")
    }

    @MainActor
    func test03_removeByContextMenuAndInEditMode() {
        let session = AppSession(tab: "ulubione")
        session.launch()
        let radio = session.element(Self.radio)
        session.wait(radio, "Polskie Radio Jedynka")

        // Menu kontekstowe (krok 19: w Ulubionych bez przesunięcia w bok).
        session.performContextMenuAction("Usuń z ulubionych", on: Self.radio, "Polskie Radio Jedynka")
        session.waitUntilGone(radio, "Radio: Polskie Radio Jedynka po usunięciu z menu kontekstowego")

        // Tryb edycji: system łączy swój przycisk usuwania z wierszem w jeden element
        // („Usuń, TVP 1”). Krok 17 (punkt 54 testu na telefonie): aktywacja wiersza usuwa
        // stację, zamiast otwierać jej dni.
        session.tap("editButton", "przycisk Edytuj")
        let tv = session.element(Self.tv)
        session.wait(tv, "TVP 1 w trybie edycji")
        session.checkScreen("ulubione-edycja")
        print("PROGRAMISTA-UI-EDYCJA wiersz w trybie edycji: „\(tv.label)”")
        // Krok 27: dla porównania z test07 — bez VoiceOver tryb edycji ma systemowe „Usuń”.
        session.printRowActions("tryb edycji (bez VoiceOver)", row: Self.tv, action: "Usuń")
        tv.tap()
        XCTAssertFalse(
            session.element("dzien:2026-12-08").waitForExistence(timeout: 2),
            "aktywacja wiersza w trybie edycji nie otwiera dni stacji"
        )
        if !session.waitUntilGone(tv, "TVP 1 po aktywacji w trybie edycji") {
            print("PROGRAMISTA-UI-EDYCJA przyciski: \(session.app.buttons.allElementsBoundByIndex.map(\.label))")
        }
        session.wait(session.element("emptyText"), "pusta lista po trybie edycji")
    }

    /// Krok 27 (zgłoszenie właściciela z telefonu, 2026-12-11: w trybie edycji na pokrętle
    /// „Usuń z ulubionych”, „Aktywuj domyślną” i zbędne „Usuń”). Jak przy VoiceOver tryb edycji
    /// nie ma systemowego usuwania (`onDelete`): element wiersza ma dokładnie jedną akcję —
    /// „Usuń z ulubionych”; etykieta „Usuń, TVP 1” zostaje (podaje ją wiersz), aktywacja wiersza
    /// i akcja nazwana usuwają stację. Bez VoiceOver tryb edycji bez zmian (test03).
    @MainActor
    func test07_editModeLikeVoiceOver() {
        let session = AppSession(tab: "ulubione")
        session.app.launchEnvironment["PROGRAMISTA_UI_JAK_VOICEOVER"] = "1"
        session.launch()
        let radio = session.element(Self.radio)
        let tv = session.element(Self.tv)
        session.wait(tv, "TVP 1")

        session.tap("editButton", "przycisk Edytuj")
        session.waitForLabel(tv, "label == %@", "Usuń, TVP 1")
        session.waitForLabel(radio, "label == %@", "Usuń, Polskie Radio Jedynka")
        session.checkScreen("ulubione-edycja-voiceover")
        session.assertRowActions("tryb edycji (jak z VoiceOver)", row: Self.tv, expected: ["Usuń z ulubionych"])

        // Akcja nazwana w trybie edycji.
        if session.performCustomAction("Usuń z ulubionych", on: "Usuń, Polskie Radio Jedynka") {
            session.waitUntilGone(radio, "Polskie Radio Jedynka po akcji nazwanej w trybie edycji")
        }
        // Aktywacja wiersza w trybie edycji usuwa stację (krok 17), zamiast otwierać jej dni.
        tv.tap()
        XCTAssertFalse(
            session.element("dzien:2026-12-08").waitForExistence(timeout: 2),
            "aktywacja wiersza w trybie edycji nie otwiera dni stacji"
        )
        session.waitUntilGone(tv, "TVP 1 po aktywacji w trybie edycji")
        session.wait(session.element("emptyText"), "pusta lista po trybie edycji")
    }

    /// Jak przy VoiceOver poza trybem edycji: akcja nazwana „Usuń z ulubionych” (pokrętło
    /// „Czynności”) usuwa stację z listy.
    @MainActor
    func test08_removeByNamedActionLikeVoiceOver() {
        let session = AppSession(tab: "ulubione")
        session.app.launchEnvironment["PROGRAMISTA_UI_JAK_VOICEOVER"] = "1"
        session.launch()
        let tv = session.element(Self.tv)
        guard session.wait(tv, "TVP 1") else { return }
        XCTAssertTrue(session.performCustomAction("Usuń z ulubionych", on: "TVP 1"), "akcja nazwana „Usuń z ulubionych”")
        session.waitUntilGone(tv, "TVP 1 po akcji nazwanej")
        session.wait(session.element(Self.radio), "Polskie Radio Jedynka zostaje na liście")
    }

    @MainActor
    func test04_byDayView() {
        let session = AppSession(tab: "ulubione")
        session.launch()
        session.wait(session.element(Self.radio), "lista ulubionych")
        session.chooseViewMode("wg dni")
        session.wait(session.element("dzien:2026-12-08"), "dzień dzisiejszy")
        session.checkScreen("ulubione-wg-dni")

        session.tap("dzien:2026-12-08", "dzień dzisiejszy")
        // Atrapa: stacje dnia z przykładu Telewizji (bez prefiksów i wpisów ulubionych).
        session.wait(session.element("stacja:teleman/TVP-1"), "stacje dnia")
        session.checkScreen("ulubione-dzien-stacje")
        session.tap("stacja:teleman/TVP-1", "TVP 1 w dniu")
        session.wait(session.element("program:06:00|Kawa czy herbata?|0"), "programy z widoku wg dni")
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
        session.scrollTo(Self.tv, "TVP 1")
        session.screenshot("ulubione-lista-\(suffix)")
        session.audit("ulubione-lista-\(suffix)")
        // Krok 17: bez ekranu z przyciskiem „Usuń z ulubionych: …” (przycisk usunięty).
    }
}
