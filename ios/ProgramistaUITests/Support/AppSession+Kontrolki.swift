import XCTest

/// Kontrolki: przełączniki, przełącznik „Pokaż tylko programy na żywo”, aktywacja
/// i dostosowanie elementu jak w VoiceOver.
extension AppSession {
    /// Przełącza natywny przełącznik SwiftUI o identyfikatorze. Element przełącznika w liście
    /// zajmuje cały wiersz, a stuknięcie w napis go nie przełącza — stąd stuknięcie
    /// w wewnętrzny przełącznik, a bez niego w prawą krawędź wiersza.
    ///
    /// Stuknięcie w przełącznik nie zawsze dociera do aplikacji (niestabilność XCUITest, nie
    /// błąd aplikacji): aplikacja zmienia wartość od razu po stuknięciu, więc brak zmiany po
    /// `retryAfter` sekundach oznacza stuknięcie, które nie dotarło. Wtedy pomocnik stuka drugi
    /// raz, we współrzędne środka przełącznika, i zapisuje to w logu (`PROGRAMISTA-UI-PRZELACZNIK`).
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

    /// Przełącznik „Pokaż tylko programy na żywo” (przy kanale i w kategorii Sport).
    var liveToggle: XCUIElement {
        app.switches.matching(identifier: "liveOnlyToggle").firstMatch
    }

    /// Sprawdza, że na ekranie nie ma przełącznika na żywo (kanał niesportowy, kategoria inna
    /// niż Sport). Do 6 s: na wolniejszej maszynie jedno sprawdzenie istnienia trwa około 2 s,
    /// a krótsze oczekiwanie kończy się przed pierwszym wynikiem.
    func expectNoLiveToggle(_ description: String, file: StaticString = #filePath, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: liveToggle)
        let result = XCTWaiter().wait(for: [gone], timeout: 6)
        XCTAssertEqual(result, .completed, "Przełącznik na żywo nie powinien być na ekranie: \(description)", file: file, line: line)
    }

    /// Aktywuje element jak VoiceOver przy stuknięciu dwukrotnym: `accessibilityActivate()`
    /// w aplikacji, a gdy element jej nie obsługuje (`false`) — dotknięcie punktu aktywacji
    /// (tak robi VoiceOver). Zwraca opis użytej drogi do logu.
    @discardableResult
    func activateLikeVoiceOver(_ identifier: String) -> String {
        guard let result = send(["rodzaj": "aktywuj", "element": identifier]) else {
            return "brak odpowiedzi"
        }
        guard result.hasPrefix("WYKONANO"), result.contains("aktywacja=false"),
              let pointText = result.components(separatedBy: "punkt=").last
        else {
            return result
        }
        let numbers = pointText.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard numbers.count == 2 else { return result }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: numbers[0], dy: numbers[1])).tap()
        return result + " → dotknięcie punktu aktywacji"
    }

    /// Ruch jednym palcem w górę (`up`) albo w dół na elemencie, jak VoiceOver (zlecenie
    /// `dostosuj` — `accessibilityIncrement` w aplikacji; XCUITest na iOS nie ma `increment()`).
    func adjustLikeVoiceOver(_ identifier: String, up: Bool, file: StaticString = #filePath, line: UInt = #line) {
        guard let result = send(["rodzaj": "dostosuj", "element": identifier, "akcja": up ? "plus" : "minus"]) else {
            XCTFail("Brak odpowiedzi aplikacji na dostosowanie „\(identifier)”", file: file, line: line)
            return
        }
        print("PROGRAMISTA-DOSTOSUJ \(result)")
        if !result.hasPrefix("WYKONANO") {
            XCTFail(result, file: file, line: line)
        }
    }
}
