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
    func toggleSwitch(_ identifier: String, _ description: String, file: StaticString = #filePath, line: UInt = #line) {
        let toggle = app.switches.matching(identifier: identifier).firstMatch
        guard wait(toggle, description, file: file, line: line) else { return }
        let inner = toggle.switches.firstMatch
        if inner.exists {
            inner.tap()
        } else {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
    }
}
