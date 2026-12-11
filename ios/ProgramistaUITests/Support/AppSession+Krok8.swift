import XCTest

/// Pomocnicze kroki testów interfejsu kroku 8 (Ulubione, Teraz w TV, kategorie).
/// Osobny plik, bo `AppSession.swift` jest wspólny dla kroków 8–10.
extension AppSession {
    /// Krok 17: akcja ulubionych na wierszu („Dodaj do ulubionych”, „Usuń z ulubionych”)
    /// przyciskiem przesunięcia w bok. Wiersz nie ma już jawnej akcji VoiceOver o tej samej
    /// nazwie (na iPhonie VoiceOver pokazywał ją dwa razy); VoiceOver wystawia przycisk
    /// przesunięcia jako akcję sam, ale tylko na urządzeniu — w teście droga to gest.
    @discardableResult
    func performSwipeAction(
        _ action: String, on identifier: String, _ description: String,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let row = element(identifier)
        guard wait(row, description, file: file, line: line) else { return false }
        row.swipeLeft()
        let button = self.button(action)
        guard wait(button, "przycisk przesunięcia „\(action)” — \(description)", file: file, line: line) else {
            return false
        }
        button.tap()
        return true
    }

    /// Czeka, aż element zniknie (np. wiersz po usunięciu z ulubionych).
    @discardableResult
    func waitUntilGone(
        _ element: XCUIElement, _ description: String, timeout: TimeInterval = 10,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        let result = XCTWaiter().wait(for: [gone], timeout: timeout)
        if result != .completed {
            XCTFail("Element nadal jest na ekranie: \(description)", file: file, line: line)
            return false
        }
        return true
    }

    /// Czeka, aż wartość elementu (np. przełącznika: „0”, „1”) będzie równa podanej.
    @discardableResult
    func waitForValue(
        _ element: XCUIElement, _ value: String, timeout: TimeInterval = 10,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let predicate = NSPredicate(format: "value == %@", value)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout)
        if result != .completed {
            let current = element.exists ? String(describing: element.value) : "brak elementu"
            XCTFail("Wartość elementu nie jest „\(value)”: \(current)", file: file, line: line)
            return false
        }
        return true
    }

    /// Przełącza natywny przełącznik SwiftUI o identyfikatorze. Element przełącznika w liście
    /// zajmuje cały wiersz, a stuknięcie w napis go nie przełącza — stąd stuknięcie
    /// w wewnętrzny przełącznik, a bez niego w prawą krawędź wiersza.
    ///
    /// Krok 27: po stuknięciu pomocnik czeka, aż wartość się zmieni („0” ↔ „1”). W pełnym
    /// przebiegu 48740879768 stuknięcie w przełącznik „Pokaż tylko programy na żywo”
    /// (`Tap Switch (First Match)`) dwa razy nie zmieniło wartości, choć ten sam kod aplikacji
    /// przeszedł w przebiegu 48690973501, a właściciel sprawdził przełącznik na iPhonie
    /// (z VoiceOver i bez) — niestabilność testu, nie błąd aplikacji. Aplikacja zmienia wartość
    /// od razu po stuknięciu (pobieranie transmisji idzie potem), więc brak zmiany po
    /// `retryAfter` sekundach oznacza stuknięcie, które nie dotarło: pomocnik stuka drugi raz,
    /// we współrzędne środka przełącznika, i zapisuje to w logu (`PROGRAMISTA-UI-PRZELACZNIK`).
    /// Wynik sprawdza wywołujący (`waitForValue`), więc nieudane ponowienie nadal oblewa test.
    func toggleSwitch(
        _ identifier: String, _ description: String, retryAfter: TimeInterval = 3,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let toggle = app.switches.matching(identifier: identifier).firstMatch
        guard wait(toggle, description, file: file, line: line) else { return }
        let before = toggle.value as? String
        let inner = toggle.switches.firstMatch
        if inner.exists {
            inner.tap()
        } else {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        guard let before else {
            print("PROGRAMISTA-UI-PRZELACZNIK \(description): brak wartości przed stuknięciem, bez sprawdzenia zmiany")
            return
        }
        if valueChanges(of: toggle, from: before, timeout: retryAfter) { return }

        let target = inner.exists ? inner : toggle
        let offset = inner.exists ? CGVector(dx: 0.5, dy: 0.5) : CGVector(dx: 0.92, dy: 0.5)
        print("PROGRAMISTA-UI-PRZELACZNIK \(description): po stuknięciu wartość nadal „\(before)” po \(Int(retryAfter)) s — ponowienie stuknięciem we współrzędne \(inner.exists ? "środka przełącznika" : "prawej krawędzi wiersza") (rama \(target.frame))")
        target.coordinate(withNormalizedOffset: offset).tap()
        let changed = valueChanges(of: toggle, from: before, timeout: retryAfter)
        let now = toggle.exists ? (toggle.value as? String ?? "-") : "brak elementu"
        print("PROGRAMISTA-UI-PRZELACZNIK \(description): po ponowieniu \(changed ? "zmieniona" : "bez zmiany"), wartość „\(now)”")
    }

    /// Czeka bez oblewania testu, aż wartość elementu będzie inna niż `value`.
    private func valueChanges(of element: XCUIElement, from value: String, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "value != %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
