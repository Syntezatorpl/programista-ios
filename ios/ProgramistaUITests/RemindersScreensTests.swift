import XCTest

/// Przypomnienia o emisji (`docs/ios/powiadomienia.md`) na atrapie: centrum powiadomień
/// w pamięci (`PROGRAMISTA_UI_POWIADOMIENIA`), „teraz” 2026-12-08 19:00 (`Row`). Każda opcja ma
/// test, że działa swoją drogą (`RowActionWays`: przy VoiceOver menu kontekstowe i akcje nazwane,
/// bez VoiceOver przesunięcie i menu kontekstowe), oraz akcje na elemencie wiersza
/// (`assertRowActions`; przy VoiceOver — dokładnie akcje nazwane w kolejności menu, bo samo menu
/// kontekstowe nie daje na iPhonie pozycji na pokrętle). Jeden test z prawdziwym oknem zgody
/// systemu.
final class RemindersScreensTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    private let wiadomosci = Row.wiadomosci
    private let wiadomosciLabel = "19:30, Wiadomości, magazyn informacyjny"
    private let withReminder = ", z przypomnieniem"

    // MARK: - Opcje na wierszu

    /// Jak przy VoiceOver: obie opcje jako akcje nazwane, każda dokładnie raz na elemencie
    /// wiersza, w kolejności menu; „Przypomnij 15 minut przed” akcją nazwaną (pokrętło
    /// „Czynności”) prosi o zgodę (pierwsze przypomnienie), ustawia przypomnienie, zmienia
    /// etykietę i plan; „Usuń przypomnienie” z menu kontekstowego — odwrotnie.
    @MainActor
    func test01_quickAddAndRemoveByVoiceOverActions() {
        let session = AppSession.reminders(notifications: "brak-decyzji", likeVoiceOver: true)
        session.launch()
        session.openTvPrograms()
        let row = session.element(wiadomosci)

        session.assertRowActions("telewizja jak z VoiceOver", row: wiadomosci,
                                 expected: ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])
        session.assertRowActions("program trwa", row: Row.kawa, expected: [])

        XCTAssertTrue(session.performCustomAction("Przypomnij 15 minut przed", on: "19:30, Wiadomości"))
        session.waitForLabel(row, "label == %@", wiadomosciLabel + withReminder)
        let plan = session.reminderPlan("po ustawieniu")
        XCTAssertEqual(plan.authorization, "authorized", "zgoda po prośbie przy pierwszym przypomnieniu")
        XCTAssertEqual(plan.notifications.count, 1)
        XCTAssertTrue(plan.notifications.first?.contains("2026-12-08 19:15 | Wiadomości | TVP 1, 19:30, rozpocznie się za 15 minut.") == true,
                      "plan: \(plan.notifications)")
        session.checkScreen("przypomnienia-tv-programy")

        session.assertRowActions("z przypomnieniem", row: wiadomosci,
                                 expected: ["Usuń przypomnienie", "Edytuj przypomnienie…"])
        // Menu kontekstowe nadal działa obok akcji nazwanych.
        XCTAssertTrue(session.performContextMenuAction("Usuń przypomnienie", on: wiadomosci, "Wiadomości (menu kontekstowe)"))
        session.waitForLabel(row, "label == %@", wiadomosciLabel)
        XCTAssertEqual(session.reminderPlan("po usunięciu").notifications.count, 0)
    }

    /// Bez VoiceOver: przesunięcie w bok z pierwszą opcją i menu kontekstowe z obiema;
    /// „Wybierz czas przypomnienia…” otwiera arkusz, „Anuluj” go zamyka.
    @MainActor
    func test02_swipeAndContextMenuWithoutVoiceOver() {
        let session = AppSession.reminders(notifications: "zgoda")
        session.launch()
        session.openTvPrograms()
        let row = session.element(wiadomosci)

        // Bez VoiceOver jedyna akcja elementu wiersza pochodzi z przycisku przesunięcia;
        // menu kontekstowe w symulatorze akcji nie daje.
        session.assertRowActions("telewizja bez VoiceOver", row: wiadomosci, expected: ["Przypomnij 15 minut przed"])

        XCTAssertTrue(session.performSwipeAction("Przypomnij 15 minut przed", on: wiadomosci, "Wiadomości (przesunięcie)"))
        session.waitForLabel(row, "label == %@", wiadomosciLabel + withReminder)

        // Menu kontekstowe z przypomnieniem: „Usuń przypomnienie” i „Edytuj przypomnienie…”.
        session.openContextMenu(on: row)
        let removeItem = session.button("Usuń przypomnienie")
        if session.wait(removeItem, "menu kontekstowe: Usuń przypomnienie", timeout: 8) {
            XCTAssertTrue(session.button("Edytuj przypomnienie…").exists, "menu kontekstowe: Edytuj przypomnienie…")
            removeItem.tap()
        }
        session.waitForLabel(row, "label == %@", wiadomosciLabel)

        // Menu kontekstowe bez przypomnienia: obie opcje; arkusz i „Anuluj”.
        session.openContextMenu(on: row)
        let chooseItem = session.button("Wybierz czas przypomnienia…")
        if session.wait(chooseItem, "menu kontekstowe: Wybierz czas przypomnienia…", timeout: 8) {
            XCTAssertTrue(session.button("Przypomnij 15 minut przed").exists, "menu kontekstowe: Przypomnij 15 minut przed")
            chooseItem.tap()
        }
        let header = session.element("reminderSheetHeader")
        session.wait(header, "arkusz „Przypomnienie”")
        session.tap("reminderCancel", "Anuluj")
        session.waitUntilGone(header, "arkusz po „Anuluj”")
        session.waitForLabel(row, "label == %@", wiadomosciLabel)
        XCTAssertEqual(session.reminderPlan("po anulowaniu").notifications.count, 0)

        // Program, który trwa: bez menu kontekstowego.
        session.openContextMenu(on: session.element(Row.kawa))
        XCTAssertFalse(session.button("Przypomnij 15 minut przed").waitForExistence(timeout: 3), "program trwa — bez opcji w menu")
    }

    // MARK: - Arkusz

    /// Suwak (wartość jako czas, jeden ruch — jedna pozycja), przełącznik, wybór odstępu,
    /// podsumowanie z godzinami, „Ustaw przypomnienie”; potem edycja z wartościami i „Anuluj”.
    @MainActor
    func test03_sheetControlsSetAndEdit() {
        let session = AppSession.reminders(notifications: "zgoda", likeVoiceOver: true)
        session.launch()
        session.openTvPrograms()
        XCTAssertTrue(session.performCustomAction("Wybierz czas przypomnienia…", on: "19:30, Wiadomości"))

        let header = session.element("reminderSheetHeader")
        session.wait(header, "arkusz „Przypomnienie”")
        session.waitForLabel(header, "label == %@", "Wiadomości, TVP 1, dziś 19:30")
        let slider = session.element("leadSlider")
        session.waitForValue(slider, "15 minut przed emisją")
        let summary = session.element("reminderSummary")
        session.waitForLabel(summary, "label == %@", "Przypomnienie o 19:15.")

        session.adjustLikeVoiceOver("leadSlider", up: false)
        session.waitForValue(slider, "10 minut przed emisją")
        session.waitForLabel(summary, "label == %@", "Przypomnienie o 19:20.")

        session.toggleSwitch("repeatToggle", "Przypominaj w odstępach co")
        let picker = session.element("intervalPicker")
        session.wait(picker, "wybór „Odstęp” po włączeniu przełącznika")
        session.waitForLabel(summary, "label == %@", "Przypomnienia o 19:20, 19:25 i 19:30.")
        print("PROGRAMISTA-ARKUSZ wybór odstępu: etykieta „\(picker.label)”, wartość „\(picker.value as? String ?? "-")”")
        picker.tap()
        let tenMinutes = session.button("10 minut")
        if session.wait(tenMinutes, "pozycja „10 minut” w wyborze odstępu") {
            tenMinutes.tap()
        }
        session.waitForLabel(summary, "label == %@", "Przypomnienia o 19:20 i 19:30.")
        session.checkScreen("przypomnienia-arkusz")

        session.scrollAndTap("reminderConfirm", "Ustaw przypomnienie")
        session.waitUntilGone(header, "arkusz po „Ustaw przypomnienie”")
        session.waitForLabel(session.element(wiadomosci), "label == %@", wiadomosciLabel + withReminder)
        let plan = session.reminderPlan("arkusz 10 minut co 10")
        XCTAssertEqual(plan.notifications.count, 2, "plan: \(plan.notifications)")
        let lines = session.transcriptLines("przypomnienia-arkusz-ogloszenia", containing: ["Ustawiono przypomnienie"])
        print("PROGRAMISTA-ARKUSZ ogłoszenie: \(lines)")

        // Edycja: arkusz z wartościami przypomnienia, „Zapisz” i „Usuń przypomnienie”; „Anuluj”.
        XCTAssertTrue(session.performCustomAction("Edytuj przypomnienie…", on: "19:30, Wiadomości"))
        session.wait(header, "arkusz edycji")
        session.waitForValue(slider, "10 minut przed emisją")
        session.waitForLabel(session.element("reminderConfirm"), "label == %@", "Zapisz")
        session.adjustLikeVoiceOver("leadSlider", up: true)
        session.waitForValue(slider, "15 minut przed emisją")
        session.scrollTo("reminderRemove", "„Usuń przypomnienie” w arkuszu edycji")
        session.scrollAndTap("reminderConfirm", "Zapisz")
        session.waitUntilGone(header, "arkusz po „Zapisz”")
        let edited = session.reminderPlan("po edycji 15 minut co 10")
        XCTAssertTrue(edited.notifications.first?.contains("2026-12-08 19:15") == true, "plan: \(edited.notifications)")
    }

    // MARK: - Szczegóły programu

    @MainActor
    func test04_detailsSectionButtonsAndUnavailable() {
        let session = AppSession.reminders(notifications: "zgoda")
        session.launch()
        session.openTvPrograms()
        session.tap(wiadomosci, "program Wiadomości")
        let state = session.element("reminderDetailsState")
        session.wait(state, "sekcja „Przypomnienie” w szczegółach")
        session.waitForLabel(state, "label == %@", "Bez przypomnienia.")
        session.waitForLabel(session.element("reminderOption-quickAdd"), "label == %@", "Przypomnij 15 minut przed")
        session.waitForLabel(session.element("reminderOption-chooseTime"), "label == %@", "Wybierz czas przypomnienia…")
        session.checkScreen("przypomnienia-szczegoly")

        session.scrollAndTap("reminderOption-quickAdd", "Przypomnij 15 minut przed")
        session.waitForLabel(state, "label == %@", "15 minut przed emisją, o 19:15.")
        session.waitForLabel(session.element("reminderOption-remove"), "label == %@", "Usuń przypomnienie")
        session.waitForLabel(session.element("reminderOption-change"), "label == %@", "Edytuj przypomnienie…")
        session.scrollAndTap("reminderOption-remove", "Usuń przypomnienie")
        session.waitForLabel(state, "label == %@", "Bez przypomnienia.")

        session.goBack()
        session.tap(Row.kawa, "program Kawa czy herbata?")
        session.wait(state, "sekcja „Przypomnienie” programu, który trwa")
        session.waitForLabel(state, "label == %@", "Przypomnienie niedostępne: program jest emitowany teraz.")
        XCTAssertFalse(session.element("reminderOption-quickAdd").exists, "program trwa — bez przycisków")
        // Układ jak `tv-szczegoly` (ten sam program, sekcja z innym stanem) — sam transkrypt.
        session.checkTranscript("przypomnienia-szczegoly-niedostepne")
    }

    // MARK: - Teraz w TV, widok kategorii, wyszukiwanie

    @MainActor
    func test05_nowTvUpcomingOnlyAndCategoryView() {
        let session = AppSession.reminders(notifications: "zgoda", likeVoiceOver: true)
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.tap("nowTvLink", "Teraz w TV")
        session.wait(session.element("teraz:naglowek-teraz"), "nagłówek Teraz")
        let film = session.element(withIdentifierPrefix: "teraz:", labelContaining: "Film na dobranoc")
        let current = session.element(withIdentifierPrefix: "teraz:", labelContaining: "Wiadomości")
        session.wait(film, "Film na dobranoc w sekcji Za chwilę")
        session.assertRowActions("teraz w tv — za chwilę", row: film.identifier,
                                 expected: ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])
        session.assertRowActions("teraz w tv — teraz", row: current.identifier, expected: [])
        XCTAssertTrue(session.performCustomAction("Przypomnij 15 minut przed", on: "od 20:05 do 21:40, TVP 2, Film na dobranoc"))
        session.waitForLabel(film, "label == %@", "od 20:05 do 21:40, TVP 2, Film na dobranoc" + withReminder)
        session.checkScreen("przypomnienia-teraz-w-tv")
        session.goBack()

        // Widok „wg kategorii”: Popularne → TVP 1 → dziś → „Wiadomości”.
        session.wait(session.element(Row.tvp1), "powrót do Telewizji")
        session.chooseViewMode("wg kategorii")
        session.tap("kategoria:popularne", "kategoria Popularne")
        session.tap(Row.tvp1, "TVP 1 w kategorii")
        session.tap(Row.today, "dzień dzisiejszy w kategorii")
        let row = session.element(wiadomosci)
        session.wait(row, "Wiadomości w kategorii")
        session.assertRowActions("kategoria Popularne", row: wiadomosci,
                                 expected: ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])
        XCTAssertTrue(session.performContextMenuAction("Przypomnij 15 minut przed", on: wiadomosci, "Wiadomości w kategorii (menu kontekstowe)"))
        session.waitForLabel(row, "label == %@", wiadomosciLabel + withReminder)
        XCTAssertEqual(session.reminderPlan("teraz w tv i kategoria").notifications.count, 2)
    }

    @MainActor
    func test06_searchResult() {
        let session = AppSession.reminders(tab: "szukaj", notifications: "zgoda", likeVoiceOver: true)
        session.launch()
        session.searchFor("wiadomości")
        session.scrollAndTap("wynik:tv/teleman/TVP-1", "TVP 1 (Telewizja)")
        session.tap(Row.today, "dzień z wynikami")
        let row = session.element(wiadomosci)
        session.wait(row, "wynik Wiadomości")
        session.assertRowActions("wyniki wyszukiwania", row: wiadomosci,
                                 expected: ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])
        XCTAssertTrue(session.performCustomAction("Przypomnij 15 minut przed", on: "19:30, Wiadomości"))
        session.waitForLabel(row, "label == %@", "19:30, Wiadomości, magazyn informacyjny, Telewizja" + withReminder)
        let plan = session.reminderPlan("wyszukiwanie")
        XCTAssertEqual(plan.notifications.count, 1)
        XCTAssertTrue(plan.notifications.first?.contains("19:30, rozpocznie się za 15 minut.") == true, "plan: \(plan.notifications)")
    }

    // MARK: - Ekran „Przypomnienia” i trasy z powiadomień

    @MainActor
    func test07_remindersListRoutesAndRemoval() {
        let session = AppSession.reminders(notifications: "zgoda", likeVoiceOver: true, sample: true)
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.openReminders()
        let wiadomosciRow = session.element("przypomnienie:19:30 Wiadomości")
        let pogodaRow = session.element("przypomnienie:20:05 Pogoda")
        session.wait(wiadomosciRow, "przypomnienie Wiadomości")
        session.waitForLabel(session.element("notificationSettingsRow"), "label == %@", "Ustawienia powiadomień")
        session.checkScreen("przypomnienia-lista")
        session.assertRowActions("lista przypomnień", row: "przypomnienie:19:30 Wiadomości",
                                 expected: ["Usuń przypomnienie", "Edytuj przypomnienie…"])

        // Stuknięcie powiadomienia: szczegóły programu z nagłówkiem i sekcją „Przypomnienie”.
        session.respondToNotification("pierwsze")
        let detailsHeader = session.element("detailsHeader")
        session.wait(detailsHeader, "szczegóły z powiadomienia")
        session.waitForLabel(detailsHeader, "label BEGINSWITH %@", "Wiadomości, TVP 1")
        session.waitForLabel(session.element("reminderDetailsState"), "label == %@", "15 minut przed emisją, o 19:15.")
        session.goBack()
        session.wait(wiadomosciRow, "lista po powrocie ze szczegółów")

        // Przypomnienie już usunięte: ekran „Przypomnienia” z ogłoszeniem.
        session.respondToNotification("usuniete")
        let announced = session.transcriptLines("przypomnienia-usuniete", containing: ["To przypomnienie zostało już usunięte."])
        XCTAssertFalse(announced.isEmpty, "ogłoszenie „To przypomnienie zostało już usunięte.”")
        session.goBack()
        session.wait(wiadomosciRow, "lista po powrocie")

        // „Nie przypominaj więcej” w powiadomieniu pierwszego przypomnienia.
        session.respondToNotification("pierwsze", action: "stop")
        session.waitUntilGone(wiadomosciRow, "Wiadomości po „Nie przypominaj więcej”")

        // Usunięcie akcją nazwaną wiersza (pokrętło „Czynności”) i „Usuń wszystkie” z potwierdzeniem.
        XCTAssertTrue(session.performCustomAction("Usuń przypomnienie", on: "20:05, Pogoda"))
        session.waitUntilGone(pogodaRow, "Pogoda po usunięciu")
        session.scrollAndTap("removeAllReminders", "Usuń wszystkie przypomnienia")
        let confirm = session.button("Usuń wszystkie")
        if session.wait(confirm, "potwierdzenie „Usuń wszystkie”") {
            confirm.tap()
        }
        session.wait(session.element("emptyText"), "pusta lista przypomnień")
        session.checkScreen("przypomnienia-pusta")
        XCTAssertEqual(session.reminderPlan("po usunięciu wszystkich").notifications.count, 0)
    }

    // MARK: - Ustawienia powiadomień

    @MainActor
    func test08_notificationSettingsStates() {
        // Zgoda: stan, suwak (jeden ruch — jedna pozycja), odstępy, podsumowanie, wartość wiersza.
        let session = AppSession.reminders(notifications: "zgoda")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.openReminders()
        session.tap("notificationSettingsRow", "Ustawienia powiadomień")
        let status = session.element("notificationStatus")
        session.wait(status, "stan zgody")
        session.waitForLabel(status, "label == %@", "Powiadomienia: włączone")
        XCTAssertFalse(session.element("notificationStatusAction").exists)
        let slider = session.element("leadSlider")
        session.waitForValue(slider, "15 minut przed emisją")
        session.checkScreen("przypomnienia-ustawienia")

        session.adjustLikeVoiceOver("leadSlider", up: true)
        // Migawka XCUITest tego ekranu (długa lista) trwa ponad 10 s — dłuższe czekanie.
        session.waitForValue(slider, "30 minut przed emisją", timeout: 25)
        let summary = session.scrollTo("timingSummary", "podsumowanie")
        session.waitForLabel(summary, "label == %@", "Jedno przypomnienie 30 minut przed emisją.")
        session.toggleSwitch("repeatToggle", "Przypominaj w odstępach co")
        session.wait(session.element("intervalPicker"), "wybór „Odstęp”")
        session.waitForLabel(summary, "label BEGINSWITH %@", "Pierwsze przypomnienie 30 minut przed emisją, potem co 5 minut")
        session.goBack()
        session.waitForLabel(session.element("notificationSettingsRow"), "value == %@", "30 minut przed emisją, co 5 minut")

        // Odmowa: stan i „Otwórz Ustawienia”.
        let denied = AppSession.reminders(notifications: "odmowa")
        denied.launch()
        denied.wait(denied.element(Row.tvp1), "stacja TVP 1 (odmowa)")
        denied.openReminders()
        denied.waitForLabel(denied.element("notificationSettingsRow"), "value == %@", "powiadomienia wyłączone")
        denied.tap("notificationSettingsRow", "Ustawienia powiadomień (odmowa)")
        let deniedStatus = denied.element("notificationStatus")
        denied.wait(deniedStatus, "stan zgody (odmowa)")
        denied.waitForLabel(deniedStatus, "label == %@", "Powiadomienia: wyłączone w Ustawieniach. Przypomnienia nie będą się pojawiać.")
        denied.waitForLabel(denied.element("notificationStatusAction"), "label == %@", "Otwórz Ustawienia")
        denied.checkScreen("przypomnienia-ustawienia-odmowa")

        // Brak decyzji: „Zezwól na powiadomienia” → włączone.
        let undecided = AppSession.reminders(notifications: "brak-decyzji")
        undecided.launch()
        undecided.wait(undecided.element(Row.tvp1), "stacja TVP 1 (brak decyzji)")
        undecided.openReminders()
        undecided.tap("notificationSettingsRow", "Ustawienia powiadomień (brak decyzji)")
        let undecidedStatus = undecided.element("notificationStatus")
        undecided.waitForLabel(undecidedStatus, "label == %@", "Powiadomienia: brak zgody")
        undecided.tap("notificationStatusAction", "Zezwól na powiadomienia")
        undecided.waitForLabel(undecidedStatus, "label == %@", "Powiadomienia: włączone")
    }

    /// Pierwsze przypomnienie przy odmowie zgody: okno „Powiadomienia są wyłączone” raz,
    /// przypomnienie zapisane; drugie — tylko ogłoszenie.
    @MainActor
    func test09_deniedAlertOnFirstReminder() {
        let session = AppSession.reminders(notifications: "brak-decyzji-odmowa", likeVoiceOver: true)
        session.launch()
        session.openTvPrograms()
        XCTAssertTrue(session.performCustomAction("Przypomnij 15 minut przed", on: "19:30, Wiadomości"))
        let alert = session.app.alerts["Powiadomienia są wyłączone"]
        if session.wait(alert, "okno „Powiadomienia są wyłączone”") {
            XCTAssertTrue(alert.buttons["Otwórz Ustawienia"].exists, "„Otwórz Ustawienia” w oknie")
            alert.buttons["Nie teraz"].tap()
        }
        session.waitForLabel(session.element(wiadomosci), "label == %@", wiadomosciLabel + withReminder)
        XCTAssertTrue(session.performContextMenuAction("Przypomnij 15 minut przed", on: Row.pogoda, "Pogoda (menu kontekstowe)"))
        session.waitForLabel(session.element(Row.pogoda), "label == %@", "20:05, Pogoda, magazyn informacyjny" + withReminder)
        XCTAssertFalse(session.app.alerts.firstMatch.waitForExistence(timeout: 2), "okno tylko za pierwszym razem")
        let lines = session.transcriptLines("przypomnienia-odmowa-ogloszenia", containing: ["Powiadomienia są wyłączone w Ustawieniach."])
        XCTAssertFalse(lines.isEmpty, "ogłoszenie przy drugim przypomnieniu")
        let plan = session.reminderPlan("po odmowie")
        XCTAssertEqual(plan.authorization, "denied")
        XCTAssertEqual(plan.notifications.count, 2, "przypomnienia zaplanowane mimo odmowy")
    }

    // MARK: - Największy tekst i tryb ciemny

    @MainActor
    func test10_largestTextAndDarkMode() {
        walk(AppSession.reminders(notifications: "zgoda", likeVoiceOver: true, sample: true, largestText: true), suffix: "ax5")
        walk(AppSession.reminders(notifications: "zgoda", likeVoiceOver: true, sample: true, dark: true), suffix: "ciemny")
    }

    @MainActor
    private func walk(_ session: AppSession, suffix: String) {
        session.launch()
        // Przy największym tekście wiersz TVP 1 bywa poniżej ekranu (lista leniwa) — wystarcza „Więcej”.
        session.wait(session.element("moreMenu"), "menu Więcej (\(suffix))")
        session.openReminders()
        session.screenshot("przypomnienia-lista-\(suffix)")
        session.audit("przypomnienia-lista-\(suffix)")
        session.scrollTo("przypomnienie:19:30 Wiadomości", "przypomnienie Wiadomości (\(suffix))")

        XCTAssertTrue(session.performContextMenuAction("Edytuj przypomnienie…", on: "przypomnienie:19:30 Wiadomości", "Wiadomości (\(suffix), menu kontekstowe)"))
        let header = session.element("reminderSheetHeader")
        session.wait(header, "arkusz (\(suffix))")
        session.screenshot("przypomnienia-arkusz-\(suffix)")
        session.audit("przypomnienia-arkusz-\(suffix)")
        let confirm = session.scrollTo("reminderConfirm", "„Zapisz” w arkuszu (\(suffix))", maxSwipes: 12)
        print("PROGRAMISTA-AX5 \(suffix) „Zapisz”: rama \(confirm.frame)")
        session.screenshot("przypomnienia-arkusz-dol-\(suffix)")
        session.tap("reminderCancel", "Anuluj (\(suffix))")
        session.waitUntilGone(header, "arkusz po „Anuluj” (\(suffix))")

        session.scrollBackTo("notificationSettingsRow", "Ustawienia powiadomień (\(suffix))")
        session.tap("notificationSettingsRow", "Ustawienia powiadomień (\(suffix))")
        session.wait(session.element("notificationStatus"), "stan zgody (\(suffix))")
        session.screenshot("przypomnienia-ustawienia-\(suffix)")
        session.audit("przypomnienia-ustawienia-\(suffix)")
        let slider = session.element("leadSlider")
        print("PROGRAMISTA-AX5 \(suffix) suwak: istnieje \(slider.exists), rama \(slider.exists ? "\(slider.frame)" : "-")")
        session.scrollTo("backgroundStatus", "stan sprawdzania w tle (\(suffix))", maxSwipes: 12)
        session.screenshot("przypomnienia-ustawienia-dol-\(suffix)")
        session.audit("przypomnienia-ustawienia-dol-\(suffix)")
    }

    // MARK: - Okno zgody systemu

    /// Prawdziwe centrum powiadomień (`system`): pierwsze przypomnienie wywołuje okno systemu
    /// (SpringBoard); po „Pozwól” stan „Powiadomienia: włączone”. Wymaga stanu „nie zapytano”
    /// (`XCUIProtectedResource` nie ma pozycji dla powiadomień): `macos-ci.sh` przed testami
    /// usuwa aplikację z symulatorów, co kasuje jej zgodę — te same symulatory służą wszystkim
    /// przebiegom. Chwile powiadomień atrapy (2026-12-08) są w przeszłości względem zegara
    /// symulatora — liczba oczekujących żądań trafia tylko do logu (prawdziwe żądania sprawdza
    /// `RemindersSystemTests`).
    @MainActor
    func test11_systemPermissionDialog() {
        let session = AppSession.reminders(notifications: "system", likeVoiceOver: true)
        session.launch()
        session.openTvPrograms()
        XCTAssertTrue(session.performContextMenuAction("Przypomnij 15 minut przed", on: wiadomosci, "Wiadomości (menu kontekstowe)"))
        XCTAssertTrue(session.allowSystemNotificationsAlert(), "okno zgody systemu")
        session.waitForLabel(session.element(wiadomosci), "label == %@", wiadomosciLabel + withReminder)
        let plan = session.reminderPlan("system po zgodzie")
        XCTAssertEqual(plan.authorization, "authorized")

        // Próba limitu i adaptera na prawdziwym centrum: 70 żądań — zostaje najwyżej 64;
        // żądanie z planu pakietu przez adapter z odczytem skrótu.
        let probe = session.send(["rodzaj": "proba-powiadomien"]) ?? "brak odpowiedzi"
        print("PROGRAMISTA-POWIADOMIENIA próba w aplikacji: \(probe)")
        let fields = Dictionary(uniqueKeysWithValues: probe.split(separator: " ").compactMap { part -> (String, String)? in
            let pair = part.split(separator: "=", maxSplits: 1)
            return pair.count == 2 ? (String(pair[0]), String(pair[1])) : nil
        })
        let pendingCount = Int(fields["oczekujace"] ?? "") ?? -1
        XCTAssertEqual(fields["nieudane"], "0", "dodanie 70 żądań")
        XCTAssertGreaterThan(pendingCount, 0, "oczekujące po zgodzie")
        XCTAssertLessThanOrEqual(pendingCount, 64, "system zachowuje najwyżej 64 oczekujące")
        // Na iOS 26.5 zostają numery 7–70: system odrzuca dodane jako pierwsze (i najwcześniej
        // przypadające), odwrotnie niż opis `UILocalNotification`. Plan pakietu nie przekracza
        // 61 (60 + strażnik), więc nadmiar nie powstaje; kolejność tylko w logu.
        print("PROGRAMISTA-POWIADOMIENIA limit: zostały numery \(fields["pierwszy"] ?? "?")–\(fields["ostatni"] ?? "?") z 70")
        XCTAssertEqual(fields["adapter"], "proba", "adapter: żądanie z planu i jego skrót w oczekujących")
        session.goBack()
        session.goBack()
        session.openReminders()
        session.tap("notificationSettingsRow", "Ustawienia powiadomień (system)")
        session.waitForLabel(session.element("notificationStatus"), "label == %@", "Powiadomienia: włączone")
    }

    // MARK: - Menu kontekstowe, arkusz i „Odstęp”

    /// Jak przy VoiceOver: menu kontekstowe w kolejności opcji, arkusz edycji otwarty z menu
    /// kontekstowego zamyka „Zapisz” i wiersz zostaje (fokus po zamknięciu arkusza sprawdzają
    /// testy pakietu — w symulatorze bez VoiceOver go nie widać); „Odstęp” w arkuszu jako
    /// `ChoiceMenu` — linia transkryptu „…, przycisk z menu” (jak „Widok”), wybór z menu.
    @MainActor
    func test12_contextMenuSheetAndIntervalMenu() {
        let session = AppSession.reminders(notifications: "zgoda", likeVoiceOver: true)
        session.launch()
        session.openTvPrograms()
        let row = session.element(wiadomosci)
        session.assertRowActions("przypomnienia jak z VoiceOver", row: wiadomosci,
                                 expected: ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])

        // Kolejność pozycji menu jak kolejność akcji nazwanych.
        session.openContextMenu(on: row)
        let quick = session.button("Przypomnij 15 minut przed")
        let choose = session.button("Wybierz czas przypomnienia…")
        if session.wait(quick, "menu kontekstowe: Przypomnij 15 minut przed", timeout: 8) {
            XCTAssertTrue(choose.exists, "menu kontekstowe: Wybierz czas przypomnienia…")
            XCTAssertLessThan(quick.frame.minY, choose.frame.minY, "„Przypomnij 15 minut przed” przed „Wybierz czas przypomnienia…”")
            quick.tap()
        }
        session.waitForLabel(row, "label == %@", wiadomosciLabel + withReminder)
        session.assertRowActions("przypomnienie ustawione jak z VoiceOver", row: wiadomosci,
                                 expected: ["Usuń przypomnienie", "Edytuj przypomnienie…"])

        // Menu z przypomnieniem: „Usuń przypomnienie”, „Edytuj przypomnienie…” → arkusz.
        session.openContextMenu(on: row)
        let remove = session.button("Usuń przypomnienie")
        let edit = session.button("Edytuj przypomnienie…")
        if session.wait(edit, "menu kontekstowe: Edytuj przypomnienie…", timeout: 8) {
            XCTAssertTrue(remove.exists)
            XCTAssertLessThan(remove.frame.minY, edit.frame.minY, "„Usuń przypomnienie” przed „Edytuj przypomnienie…”")
            edit.tap()
        }
        let header = session.element("reminderSheetHeader")
        guard session.wait(header, "arkusz edycji z menu kontekstowego") else { return }

        session.toggleSwitch("repeatToggle", "Przypominaj w odstępach co")
        let interval = session.element("intervalPicker")
        guard session.wait(interval, "„Odstęp”") else { return }
        let line = session.transcriptLines("arkusz-odstep", containing: ["Odstęp"])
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
        let announcement = session.transcriptLines("arkusz-po-zapisie", containing: ["Edytowano przypomnienie"])
        XCTAssertFalse(announcement.isEmpty, "ogłoszenie po „Zapisz”")

        XCTAssertTrue(session.performContextMenuAction("Usuń przypomnienie", on: wiadomosci, "Wiadomości (menu kontekstowe)"))
        session.waitForLabel(row, "label == %@", wiadomosciLabel)
        XCTAssertEqual(session.reminderPlan("arkusz po usunięciu").notifications.count, 0)
    }
}
