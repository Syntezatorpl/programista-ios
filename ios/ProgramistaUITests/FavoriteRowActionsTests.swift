import XCTest

/// Ulubione z czynności na wierszach. Przy działającym VoiceOver menu kontekstowe i jawne akcje
/// nazwane (pokrętło „Czynności”), bez VoiceOver — menu kontekstowe i przesunięcie w bok
/// (`RowActionWays`). Samo menu kontekstowe nie daje na iPhonie żadnej pozycji na pokrętle, więc
/// pozycje dają akcje nazwane. Testy sprawdzają, że jak przy VoiceOver element wiersza ma
/// dokładnie akcje nazwane w kolejności menu (nic nie dokłada drugiej pozycji — ani przesunięcie,
/// ani systemowe „Usuń” z `onDelete`), akcja nazwana działa, a menu kontekstowe nadal się
/// otwiera i jego pozycja działa. Czy VoiceOver na iPhonie nie dokłada do tego pozycji z menu
/// kontekstowego, symulator nie pokaże — to sprawdza odsłuch na telefonie.
final class FavoriteRowActionsTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_televisionAndRadioRowsLikeVoiceOver() {
        checkStationRow(tab: "telewizja", row: Row.tvp1, label: "TVP 1")
        checkStationRow(tab: "radio", row: Row.jedynka, label: "Polskie Radio Jedynka")
    }

    @MainActor
    private func checkStationRow(tab: String, row rowID: String, label: String) {
        let session = AppSession(tab: tab, likeVoiceOver: true)
        session.launch()
        let row = session.element(rowID)
        guard session.wait(row, "wiersz \(label) (\(tab), jak z VoiceOver)") else { return }
        session.assertRowActions("\(tab) jak z VoiceOver", row: rowID, expected: ["Dodaj do ulubionych"])
        // Akcja nazwana (pokrętło „Czynności”) dodaje, menu kontekstowe usuwa.
        XCTAssertTrue(session.performCustomAction("Dodaj do ulubionych", on: label))
        session.waitForLabel(row, "label == %@", "\(label), ulubiona")
        session.assertRowActions("\(tab) ulubiona jak z VoiceOver", row: rowID, expected: ["Usuń z ulubionych"])
        XCTAssertTrue(session.performContextMenuAction("Usuń z ulubionych", on: rowID, "\(label), ulubiona (menu kontekstowe)"))
        session.waitForLabel(row, "label == %@", label)
        // Przy VoiceOver bez przesunięcia w bok.
        row.swipeLeft()
        XCTAssertFalse(session.button("Dodaj do ulubionych").waitForExistence(timeout: 2), "\(tab): bez przesunięcia przy VoiceOver")
    }

    @MainActor
    func test02_favoritesTabLikeVoiceOverAndWithout() {
        // Jak przy VoiceOver: menu kontekstowe i akcja nazwana, bez systemowego „Usuń” z `onDelete`.
        let session = AppSession(tab: "telewizja", likeVoiceOver: true)
        session.launch()
        guard session.wait(session.element(Row.tvp1), "stacja TVP 1") else { return }
        session.performContextMenuAction("Dodaj do ulubionych", on: Row.tvp1, "TVP 1")
        session.waitForLabel(session.element(Row.tvp1), "label == %@", "TVP 1, ulubiona")
        session.selectTab("Ulubione", index: 3)
        guard session.wait(session.element(Row.tvFavorite), "TVP 1 w Ulubionych") else { return }
        // Poza trybem edycji jedna akcja — „Usuń z ulubionych”.
        session.assertRowActions("ulubione jak z VoiceOver", row: Row.tvFavorite, expected: ["Usuń z ulubionych"])
        XCTAssertTrue(session.performContextMenuAction("Usuń z ulubionych", on: Row.tvFavorite, "TVP 1 (menu kontekstowe)"))
        session.waitUntilGone(session.element(Row.tvFavorite), "TVP 1 po usunięciu")
        let lines = session.transcriptLines("ulubione-po-usunieciu-z-menu", containing: ["Usunięto z ulubionych"])
        print("PROGRAMISTA-ULUBIONE ogłoszenie: \(lines)")
        XCTAssertTrue(lines.contains("- Usunięto z ulubionych: TVP 1"), "ogłoszenie bez przedrostka „TV: ” (\(lines))")

        // Bez VoiceOver: przesunięcie w bok i menu kontekstowe; tryb edycji nadal usuwa.
        let plain = AppSession(tab: "telewizja")
        plain.launch()
        guard plain.wait(plain.element(Row.tvp1), "stacja TVP 1 (bez VoiceOver)") else { return }
        XCTAssertTrue(plain.performSwipeAction("Dodaj do ulubionych", on: Row.tvp1, "TVP 1 (przesunięcie)"))
        plain.waitForLabel(plain.element(Row.tvp1), "label == %@", "TVP 1, ulubiona")
        plain.selectTab("Ulubione", index: 3)
        guard plain.wait(plain.element(Row.tvFavorite), "TVP 1 w Ulubionych (bez VoiceOver)") else { return }
        XCTAssertTrue(plain.performSwipeAction("Usuń z ulubionych", on: Row.tvFavorite, "TVP 1 (przesunięcie w Ulubionych)"))
        plain.waitUntilGone(plain.element(Row.tvFavorite), "TVP 1 po usunięciu przesunięciem")
    }

    /// Jak przy VoiceOver tryb edycji nie ma systemowego usuwania (`onDelete`): element wiersza
    /// ma dokładnie jedną akcję — „Usuń z ulubionych”; etykieta „Usuń, TVP 1” zostaje (podaje ją
    /// wiersz), aktywacja wiersza i akcja nazwana usuwają stację. Bez VoiceOver tryb edycji
    /// sprawdza `FavoritesScreensTests.test03_removeByContextMenuAndInEditMode`.
    @MainActor
    func test03_editModeLikeVoiceOver() {
        let session = AppSession(tab: "ulubione", likeVoiceOver: true)
        session.launch()
        let radio = session.element(Row.radioFavorite)
        let tv = session.element(Row.tvFavorite)
        session.wait(tv, "TVP 1")

        session.tap("editButton", "przycisk Edytuj")
        session.waitForLabel(tv, "label == %@", "Usuń, TVP 1")
        session.waitForLabel(radio, "label == %@", "Usuń, Polskie Radio Jedynka")
        session.checkScreen("ulubione-edycja-voiceover")
        session.assertRowActions("tryb edycji (jak z VoiceOver)", row: Row.tvFavorite, expected: ["Usuń z ulubionych"])

        // Akcja nazwana w trybie edycji.
        if session.performCustomAction("Usuń z ulubionych", on: "Usuń, Polskie Radio Jedynka") {
            session.waitUntilGone(radio, "Polskie Radio Jedynka po akcji nazwanej w trybie edycji")
        }
        // Aktywacja wiersza w trybie edycji usuwa stację, zamiast otwierać jej dni.
        tv.tap()
        XCTAssertFalse(
            session.element(Row.today).waitForExistence(timeout: 2),
            "aktywacja wiersza w trybie edycji nie otwiera dni stacji"
        )
        session.waitUntilGone(tv, "TVP 1 po aktywacji w trybie edycji")
        session.wait(session.element("emptyText"), "pusta lista po trybie edycji")
    }

    /// Jak przy VoiceOver poza trybem edycji: akcja nazwana „Usuń z ulubionych” (pokrętło
    /// „Czynności”) usuwa stację z listy.
    @MainActor
    func test04_removeByNamedActionLikeVoiceOver() {
        let session = AppSession(tab: "ulubione", likeVoiceOver: true)
        session.launch()
        let tv = session.element(Row.tvFavorite)
        guard session.wait(tv, "TVP 1") else { return }
        XCTAssertTrue(session.performCustomAction("Usuń z ulubionych", on: "TVP 1"), "akcja nazwana „Usuń z ulubionych”")
        session.waitUntilGone(tv, "TVP 1 po akcji nazwanej")
        session.wait(session.element(Row.radioFavorite), "Polskie Radio Jedynka zostaje na liście")
    }
}
