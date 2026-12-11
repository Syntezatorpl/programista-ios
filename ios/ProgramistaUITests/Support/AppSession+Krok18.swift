import XCTest

/// Pomocnicze kroki testów interfejsu kroku 18 (kanały sportowe, kontrolki z menu).
extension AppSession {
    /// Przełącznik „Pokaż tylko programy na żywo” (przy kanale i w kategorii Sport).
    var liveToggle: XCUIElement {
        app.switches.matching(identifier: "liveOnlyToggle").firstMatch
    }

    /// Sprawdza, że na ekranie nie ma przełącznika na żywo (kanał niesportowy, kategoria inna
    /// niż Sport). Do 6 s: na wolniejszej maszynie jedno sprawdzenie istnienia trwa około 2 s
    /// (przebieg 20), a krótsze oczekiwanie kończy się przed pierwszym wynikiem.
    func expectNoLiveToggle(_ description: String, file: StaticString = #filePath, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: liveToggle)
        let result = XCTWaiter().wait(for: [gone], timeout: 6)
        XCTAssertEqual(result, .completed, "Przełącznik na żywo nie powinien być na ekranie: \(description)", file: file, line: line)
    }

    /// Surowe dane dostępności kontrolek (klasa, bity cech, elementy w środku) do logu przebiegu.
    func printControlDiagnostics(_ title: String, _ identifiers: [String]) {
        let text = send(["rodzaj": "kontrolki", "element": identifiers.joined(separator: ",")]) ?? "brak odpowiedzi"
        print("PROGRAMISTA-KONTROLKI \(title)\n\(text.prefix(12_000))")
        for identifier in identifiers {
            let control = element(identifier)
            guard control.exists else {
                print("PROGRAMISTA-KONTROLKA-XCUI \(title) \(identifier): brak")
                continue
            }
            print("PROGRAMISTA-KONTROLKA-XCUI \(title) \(identifier): typ \(control.elementType.rawValue), etykieta „\(control.label)”, wartość „\(control.value as? String ?? "-")”, rama \(control.frame), trafialny \(control.isHittable)")
            print(control.debugDescription.prefix(2_000))
        }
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

    /// Wpisuje frazę w zakładce Szukaj i wyszukuje klawiszem Szukaj na klawiaturze.
    func searchFor(_ query: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = element("searchField")
        guard wait(field, "pole frazy", file: file, line: line) else { return }
        field.tap()
        field.typeText(query + XCUIKeyboardKey.return.rawValue)
    }
}
