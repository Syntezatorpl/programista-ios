import XCTest

/// Przejścia między ekranami: zakładki, powrót, wybór widoku, menu „Więcej”, otwieranie
/// programów, przypomnień i archiwum, wyszukiwanie i filtr stacji.
extension AppSession {
    /// Wstecz: pierwszy przycisk paska nawigacji (gest „szorowania” robi to samo w VoiceOver).
    func goBack() {
        let back = app.navigationBars.firstMatch.buttons.firstMatch
        if back.waitForExistence(timeout: 5) {
            back.tap()
        }
    }

    /// Przycisk zakładki po etykiecie VoiceOver, a gdy go nie ma — po pozycji na pasku
    /// (etykiety sprawdza osobno `ShellScreensTests.test01_tabBarLabels`).
    func selectTab(_ label: String, index: Int, file: StaticString = #filePath, line: UInt = #line) {
        let tab = app.tabBars.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        if tab.waitForExistence(timeout: 5) {
            tab.tap()
            return
        }
        print("PROGRAMISTA-UI-ZAKLADKA brak etykiety „\(label)”, wybór po pozycji \(index)")
        let byIndex = app.tabBars.buttons.element(boundBy: index)
        if wait(byIndex, "zakładka nr \(index + 1)", file: file, line: line) {
            byIndex.tap()
        }
    }

    // MARK: - Widok

    /// Nazwy widoków przeglądarki (pozycje menu „Widok”).
    static let viewModeTitles = ["wg kanałów", "wg dni", "wg kategorii"]

    /// Wybór widoku przeglądarki („wg kanałów”, „wg dni”, „wg kategorii”). Sprawdza skutek
    /// (menu zamknięte, wybór „Widok” pokazuje nową pozycję) i ponawia raz, zanim zgłosi błąd:
    /// dotknięcie pozycji menu bywa nieskuteczne (menu zostaje otwarte, wybór bez zmian).
    func chooseViewMode(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let option = button(title)
        for attempt in 1...2 {
            // Po nieudanej próbie menu bywa nadal otwarte — wtedy tylko ponowne dotknięcie pozycji.
            if !(option.exists && option.isHittable) {
                tap("viewModePicker", "wybór widoku", file: file, line: line)
            }
            guard wait(option, "pozycja widoku „\(title)”", file: file, line: line) else { return }
            option.tap()
            if viewModeShows(title, option: option) { return }
            print("PROGRAMISTA-UI-WIDOK próba \(attempt): po dotknięciu „\(title)” menu nadal otwarte albo wybór bez zmian (\(element("viewModePicker").label), \(element("viewModePicker").value as? String ?? "-"))")
        }
        XCTFail("Wybór widoku „\(title)” nie zadziałał w 2 próbach", file: file, line: line)
    }

    /// Menu „Widok” zamknięte i wybór pokazuje pozycję `title` (etykieta albo wartość). Jeśli
    /// wybór nie pokazuje żadnej nazwy widoku, wystarcza zamknięte menu.
    private func viewModeShows(_ title: String, option: XCUIElement, timeout: TimeInterval = 3) -> Bool {
        let picker = element("viewModePicker")
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let menuClosed = !option.exists || !option.isHittable
            if menuClosed {
                let shown = "\(picker.label) \(picker.value as? String ?? "")"
                if shown.contains(title) || !Self.viewModeTitles.contains(where: { shown.contains($0) }) {
                    return true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        } while Date() < deadline
        return false
    }

    // MARK: - Menu „Więcej”

    /// Menu „Więcej” → pozycja. Przy największym tekście menu jest dłuższe niż ekran, a dolnych
    /// pozycji („Zgłoś błąd lub sugestię”, „O programie”) nie ma, dopóki menu się nie przewinie.
    func openFromMenu(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        tap("moreMenu", "menu Więcej", file: file, line: line)
        let item = button(title)
        _ = item.waitForExistence(timeout: Self.scrollWait)
        var swipes = 0
        while !(item.exists && item.isHittable), swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        if wait(item, "pozycja „\(title)” (po \(swipes) przewinięciach menu)", file: file, line: line) {
            item.tap()
        }
    }

    /// Telewizja → menu „Więcej” → „Programy archiwalne” → lata. Przy największym tekście
    /// wiersz TVP 1 leży za ekranem (lista leniwa), więc test do niego przewija.
    func openArchive(file: StaticString = #filePath, line: UInt = #line) {
        scrollTo(Row.tvp1, "stacja TVP 1", file: file, line: line)
        openFromMenu("Programy archiwalne", file: file, line: line)
        wait(element("archiveHint"), "podpowiedź archiwum", file: file, line: line)
        scrollTo("rok:1996", "rok 1996", file: file, line: line)
    }

    /// Menu „Więcej” → „Przypomnienia”.
    func openReminders(file: StaticString = #filePath, line: UInt = #line) {
        openFromMenu("Przypomnienia", file: file, line: line)
        wait(element("notificationSettingsRow"), "wiersz „Ustawienia powiadomień”", file: file, line: line)
    }

    /// Telewizja → TVP 1 → dziś: lista programów.
    func openTvPrograms(file: StaticString = #filePath, line: UInt = #line) {
        tap(Row.tvp1, "stacja TVP 1", file: file, line: line)
        tap(Row.today, "dzień dzisiejszy TVP 1", file: file, line: line)
        wait(element(Row.wiadomosci), "program Wiadomości", file: file, line: line)
    }

    // MARK: - Wyszukiwanie i filtr stacji

    /// Wpisuje frazę w zakładce Szukaj i wyszukuje klawiszem Szukaj na klawiaturze (chowa też
    /// klawiaturę). `clearing` — ile znaków wcześniejszej frazy skasować.
    func searchFor(_ query: String, clearing: Int = 0, file: StaticString = #filePath, line: UInt = #line) {
        let field = element("searchField")
        guard wait(field, "pole frazy", file: file, line: line) else { return }
        field.tap()
        let delete = String(repeating: XCUIKeyboardKey.delete.rawValue, count: clearing)
        field.typeText(delete + query + XCUIKeyboardKey.return.rawValue)
    }

    /// Wiersz stanu wyników wyszukiwania. Na iPhonie SE leży poniżej pola frazy, przełączników
    /// typów i podpowiedzi — za ekranem, a lista tworzy wiersze leniwie. To tekst, a nie
    /// przycisk, więc wystarcza, że istnieje; wolne przesunięcia, żeby go nie przeskoczyć.
    func searchStatus(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        scrollTo(
            "searchStatus", "wiersz stanu", maxSwipes: 6, velocity: .slow, requireHittable: false,
            file: file, line: line
        )
    }

    /// Wiersz stanu, gdy lista wyników jest przewinięta poniżej niego.
    func searchStatusAbove(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        scrollBackTo("searchStatus", "wiersz stanu", velocity: .slow, requireHittable: false, file: file, line: line)
    }

    /// Pole „Filtr stacji” w pasku nawigacji: wpisuje tekst, a klawisz Return (Szukaj) chowa
    /// klawiaturę; filtr zostaje w polu.
    func filterStations(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = app.searchFields.firstMatch
        if wait(field, "pole filtru stacji", file: file, line: line) {
            field.tap()
            field.typeText(text + XCUIKeyboardKey.return.rawValue)
        }
    }
}
