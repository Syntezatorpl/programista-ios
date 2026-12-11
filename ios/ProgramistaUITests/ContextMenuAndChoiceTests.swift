import XCTest

/// Krok 20 — poprawki po trzecim teście na iPhonie (2026-12-10, iOS 27); część A zmieniona
/// w kroku 21.
///
/// Część A (krok 21, wariant `menu-i-akcja-przy-voiceover`): przy działającym VoiceOver menu
/// kontekstowe i jawne akcje nazwane (pokrętło „Czynności”), bez VoiceOver — menu kontekstowe
/// i przesunięcie w bok. Czwarty odsłuch (`ios-cm-31`): samo menu kontekstowe nie daje na iPhonie
/// żadnej pozycji na pokrętle, więc pozycje dają akcje nazwane. Test sprawdza, że jak przy
/// VoiceOver element wiersza ma dokładnie akcje nazwane w kolejności menu (nic nie dokłada drugiej
/// pozycji — ani przesunięcie, ani systemowe „Usuń” z `onDelete`), akcja nazwana działa, a menu
/// kontekstowe nadal się otwiera i jego pozycja działa: ulubione (Telewizja, Radio, Ulubione)
/// i przypomnienie. Czy VoiceOver na iPhonie nie dokłada do tego pozycji z menu kontekstowego,
/// symulator nie pokaże — to sprawdza odsłuch.
///
/// Część C: „Odstęp” (arkusz, „Ustawienia powiadomień”) i „Kategoria” (formularz zgłoszenia)
/// jako `ChoiceMenu` — linia transkryptu „…, przycisk z menu” (jak „Widok”), menu otwiera się
/// stuknięciem, wybór zmienia wartość.
///
/// Część B (fokus po zamknięciu arkusza) — w symulatorze bez VoiceOver nie da się jej sprawdzić;
/// logika ma testy pakietu (`OverlayFocusTests`), a tu tylko droga: arkusz otwarty z menu
/// kontekstowego zamyka się „Anuluj” i „Zapisz”, wiersz zostaje.
final class ContextMenuAndChoiceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    // MARK: - A: ulubione

    @MainActor
    func test01_favoritesContextMenuLikeVoiceOver() {
        checkFavorites(tab: "telewizja", row: "stacja:teleman/TVP-1", label: "TVP 1")
        checkFavorites(tab: "radio", row: "stacja:polskieradio/jedynka", label: "Polskie Radio Jedynka")
    }

    @MainActor
    private func checkFavorites(tab: String, row rowID: String, label: String) {
        let session = AppSession(tab: tab)
        session.app.launchEnvironment["PROGRAMISTA_UI_JAK_VOICEOVER"] = "1"
        session.launch()
        let row = session.element(rowID)
        guard session.wait(row, "wiersz \(label) (\(tab), jak z VoiceOver)") else { return }
        // Krok 21: na elemencie dokładnie akcja nazwana (bez przesunięcia).
        session.assertRowActions("krok 21 \(tab) jak z VoiceOver", row: rowID, expected: ["Dodaj do ulubionych"])
        // Akcja nazwana (pokrętło „Czynności”) dodaje, menu kontekstowe usuwa.
        XCTAssertTrue(session.performCustomAction("Dodaj do ulubionych", on: label))
        session.waitForLabel(row, "label == %@", "\(label), ulubiona")
        session.assertRowActions("krok 21 \(tab) ulubiona jak z VoiceOver", row: rowID, expected: ["Usuń z ulubionych"])
        XCTAssertTrue(session.performContextMenuAction("Usuń z ulubionych", on: rowID, "\(label), ulubiona (menu kontekstowe)"))
        session.waitForLabel(row, "label == %@", label)
        // Swipe niedostępny przy VoiceOver.
        row.swipeLeft()
        XCTAssertFalse(session.button("Dodaj do ulubionych").waitForExistence(timeout: 2), "\(tab): bez przesunięcia przy VoiceOver")
    }

    @MainActor
    func test02_favoritesTabLikeVoiceOverAndWithout() {
        // Jak przy VoiceOver: menu kontekstowe i akcja nazwana, bez systemowego „Usuń” z `onDelete`.
        let session = AppSession(tab: "telewizja")
        session.app.launchEnvironment["PROGRAMISTA_UI_JAK_VOICEOVER"] = "1"
        session.launch()
        guard session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1") else { return }
        session.performContextMenuAction("Dodaj do ulubionych", on: "stacja:teleman/TVP-1", "TVP 1")
        session.waitForLabel(session.element("stacja:teleman/TVP-1"), "label == %@", "TVP 1, ulubiona")
        session.selectTab("Ulubione", index: 3)
        let favorite = "ulubiona:tv/teleman/TVP-1"
        guard session.wait(session.element(favorite), "TVP 1 w Ulubionych") else { return }
        // Krok 21: jedna akcja — „Usuń z ulubionych”; bez „Usuń” z onDelete (poza trybem edycji).
        session.assertRowActions("krok 21 ulubione jak z VoiceOver", row: favorite, expected: ["Usuń z ulubionych"])
        XCTAssertTrue(session.performContextMenuAction("Usuń z ulubionych", on: favorite, "TVP 1 (menu kontekstowe)"))
        session.waitUntilGone(session.element(favorite), "TVP 1 po usunięciu")
        let lines = session.transcriptLines("krok20-ulubione-po-usunieciu", containing: ["Usunięto z ulubionych"])
        print("PROGRAMISTA-ULUBIONE ogłoszenie: \(lines)")
        XCTAssertTrue(lines.contains("- Usunięto z ulubionych: TVP 1"), "część D: ogłoszenie bez przedrostka „TV: ” (\(lines))")

        // Bez VoiceOver: przesunięcie w bok i menu kontekstowe; tryb edycji nadal usuwa.
        let plain = AppSession(tab: "telewizja")
        plain.launch()
        guard plain.wait(plain.element("stacja:teleman/TVP-1"), "stacja TVP 1 (bez VoiceOver)") else { return }
        XCTAssertTrue(plain.performSwipeAction("Dodaj do ulubionych", on: "stacja:teleman/TVP-1", "TVP 1 (przesunięcie)"))
        plain.waitForLabel(plain.element("stacja:teleman/TVP-1"), "label == %@", "TVP 1, ulubiona")
        plain.selectTab("Ulubione", index: 3)
        guard plain.wait(plain.element(favorite), "TVP 1 w Ulubionych (bez VoiceOver)") else { return }
        XCTAssertTrue(plain.performSwipeAction("Usuń z ulubionych", on: favorite, "TVP 1 (przesunięcie w Ulubionych)"))
        plain.waitUntilGone(plain.element(favorite), "TVP 1 po usunięciu przesunięciem")
    }

    // MARK: - A i B: przypomnienia z menu kontekstowego

    @MainActor
    func test03_reminderContextMenuSheetAndIntervalMenu() {
        let session = AppSession.reminders(notifications: "zgoda", likeVoiceOver: true)
        session.launch()
        session.openTvPrograms()
        let rowID = AppSession.wiadomosciRow
        let row = session.element(rowID)
        // Krok 21: obie opcje jako akcje nazwane, w kolejności menu.
        session.assertRowActions("krok 21 przypomnienia jak z VoiceOver", row: rowID,
                                 expected: ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])

        // Kolejność pozycji menu jak dotąd.
        row.press(forDuration: 1.2)
        let quick = session.button("Przypomnij 15 minut przed")
        let choose = session.button("Wybierz czas przypomnienia…")
        if session.wait(quick, "menu kontekstowe: Przypomnij 15 minut przed", timeout: 8) {
            XCTAssertTrue(choose.exists, "menu kontekstowe: Wybierz czas przypomnienia…")
            XCTAssertLessThan(quick.frame.minY, choose.frame.minY, "„Przypomnij 15 minut przed” przed „Wybierz czas przypomnienia…”")
            quick.tap()
        }
        session.waitForLabel(row, "label == %@", "19:30, Wiadomości, magazyn informacyjny, z przypomnieniem")
        session.assertRowActions("krok 21 przypomnienie ustawione jak z VoiceOver", row: rowID,
                                 expected: ["Usuń przypomnienie", "Edytuj przypomnienie…"])

        // Menu z przypomnieniem: „Usuń przypomnienie”, „Edytuj przypomnienie…” → arkusz.
        row.press(forDuration: 1.2)
        let remove = session.button("Usuń przypomnienie")
        let edit = session.button("Edytuj przypomnienie…")
        if session.wait(edit, "menu kontekstowe: Edytuj przypomnienie…", timeout: 8) {
            XCTAssertTrue(remove.exists)
            XCTAssertLessThan(remove.frame.minY, edit.frame.minY, "„Usuń przypomnienie” przed „Edytuj przypomnienie…”")
            edit.tap()
        }
        let header = session.element("reminderSheetHeader")
        guard session.wait(header, "arkusz edycji z menu kontekstowego") else { return }

        // C: „Odstęp” jako menu — linia transkryptu, otwarcie, wybór.
        session.toggleSwitch("repeatToggle", "Przypominaj w odstępach co")
        let interval = session.element("intervalPicker")
        guard session.wait(interval, "„Odstęp”") else { return }
        let line = session.transcriptLines("krok20-arkusz-odstep", containing: ["Odstęp"])
        print("PROGRAMISTA-ODSTEP arkusz: \(line)")
        XCTAssertTrue(line.contains { $0.contains("Odstęp, 5 minut — przycisk z menu") }, "„Odstęp” jak „Widok”: \(line)")
        interval.tap()
        let tenMinutes = session.button("10 minut")
        if session.wait(tenMinutes, "pozycja „10 minut”") {
            tenMinutes.tap()
        }
        session.waitForLabel(interval, "label == %@", "Odstęp, 10 minut")
        session.waitForLabel(session.element("reminderSummary"), "label BEGINSWITH %@", "Przypomnienia o 19:15")
        session.scrollAndTap("reminderConfirm", "Zapisz")
        session.waitUntilGone(header, "arkusz po „Zapisz”")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "wiersz programu po zamknięciu arkusza")
        let announcement = session.transcriptLines("krok20-po-zapisie", containing: ["Edytowano przypomnienie"])
        XCTAssertFalse(announcement.isEmpty, "ogłoszenie po „Zapisz”")

        // Usunięcie z menu kontekstowego.
        XCTAssertTrue(session.performContextMenuAction("Usuń przypomnienie", on: rowID, "Wiadomości (menu kontekstowe)"))
        session.waitForLabel(row, "label == %@", "19:30, Wiadomości, magazyn informacyjny")
        XCTAssertEqual(session.reminderPlan("krok 20 po usunięciu").notifications.count, 0)
    }

    // MARK: - C: „Odstęp” w ustawieniach i „Kategoria” w formularzu

    @MainActor
    func test04_choiceMenusInSettingsAndFeedback() {
        let session = AppSession.reminders(notifications: "zgoda")
        session.launch()
        session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1")
        session.openReminders()
        session.tap("notificationSettingsRow", "Ustawienia powiadomień")
        session.wait(session.element("notificationStatus"), "stan zgody")
        session.toggleSwitch("repeatToggle", "Przypominaj w odstępach co")
        let interval = session.scrollTo("intervalPicker", "„Odstęp” w ustawieniach")
        let line = session.transcriptLines("krok20-ustawienia-odstep", containing: ["Odstęp"])
        print("PROGRAMISTA-ODSTEP ustawienia: \(line)")
        XCTAssertTrue(line.contains { $0.contains("Odstęp, 5 minut — przycisk z menu") }, "„Odstęp” w ustawieniach: \(line)")
        interval.tap()
        let fifteen = session.button("15 minut")
        if session.wait(fifteen, "pozycja „15 minut” w ustawieniach") {
            fifteen.tap()
        }
        session.waitForLabel(interval, "label == %@", "Odstęp, 15 minut")
        session.waitForLabel(session.scrollTo("timingSummary", "podsumowanie"), "label CONTAINS %@", "co 15 minut")

        let feedback = AppSession(tab: "telewizja")
        feedback.launch()
        feedback.tap("moreMenu", "menu Więcej")
        let item = feedback.button("Zgłoś błąd lub sugestię")
        if feedback.wait(item, "pozycja „Zgłoś błąd lub sugestię”") {
            item.tap()
        }
        let kind = feedback.element("feedbackKind")
        guard feedback.wait(kind, "„Kategoria”") else { return }
        feedback.waitForLabel(kind, "label == %@", "Kategoria, Błąd")
        kind.tap()
        let suggestion = feedback.button("Sugestia")
        if feedback.wait(suggestion, "pozycja „Sugestia”") {
            suggestion.tap()
        }
        feedback.waitForLabel(kind, "label == %@", "Kategoria, Sugestia")
    }
}
