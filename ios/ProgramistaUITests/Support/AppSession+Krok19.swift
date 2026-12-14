import XCTest

/// Pomocnicze kroki testów interfejsu: czynności na wierszach, linie transkryptu.
extension AppSession {
    /// Akcje elementu wiersza z odczytu w aplikacji (to dostaje VoiceOver, z akcjami
    /// dziedziczonymi z komórki listy).
    struct RowActionCounts {
        /// Publiczne `accessibilityCustomActions` o danej nazwie.
        let declared: Int
        /// Niepubliczne `_accessibilityCustomActions` o danej nazwie (z nich korzysta VoiceOver).
        let runtime: Int
        /// Wszystkie akcje elementu (dowolna nazwa); -1 — brak w odpowiedzi.
        var allOnElement = -1
        /// Nazwy wszystkich akcji elementu w kolejności listy (tak je podaje pokrętło).
        var allNames: [String] = []
    }

    /// Nazwy z linii `WSZYSTKIE-NA-ELEMENCIE: 2 ["Pierwsza", "Druga"]` (opis tablicy Swift).
    nonisolated static func actionNames(fromAllLine line: Substring) -> [String] {
        guard let open = line.firstIndex(of: "["), let close = line.lastIndex(of: "]"), open < close else { return [] }
        let inside = line[line.index(after: open)..<close]
        guard !inside.isEmpty else { return [] }
        return inside.components(separatedBy: "\", \"").map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
    }

    /// Akcje elementu wiersza (`akcje-wiersza`): odpowiedź aplikacji do logu z prefiksem
    /// `PROGRAMISTA-AKCJE` (podsumowanie przebiegu) i liczby do sprawdzeń.
    @discardableResult
    func printRowActions(_ title: String, row identifier: String, action: String) -> RowActionCounts? {
        guard let text = send(["rodzaj": "akcje-wiersza", "element": identifier, "akcja": action]) else {
            print("PROGRAMISTA-AKCJE \(title) brak odpowiedzi aplikacji")
            return nil
        }
        var element: [Int] = []
        var everything = -1
        var names: [String] = []
        for line in text.split(separator: "\n") {
            print("PROGRAMISTA-AKCJE \(title) \(line.prefix(560))")
            let numbers = line.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            if line.hasPrefix("ELEMENT") {
                element = numbers
            } else if line.hasPrefix("WSZYSTKIE-NA-ELEMENCIE") {
                everything = numbers.first ?? -1
                names = Self.actionNames(fromAllLine: line)
            }
        }
        guard element.count >= 2 else { return nil }
        var counts = RowActionCounts(declared: element[element.count - 2], runtime: element[element.count - 1])
        counts.allOnElement = everything
        counts.allNames = names
        return counts
    }

    /// Akcje elementu wiersza jak przy VoiceOver — dokładnie te nazwy, w tej kolejności
    /// (każda akcja raz; nic nie dokłada drugiej pozycji). Zwraca liczby do dalszych sprawdzeń.
    @discardableResult
    func assertRowActions(
        _ title: String, row identifier: String, expected: [String],
        file: StaticString = #filePath, line: UInt = #line
    ) -> RowActionCounts? {
        let counts = printRowActions(title, row: identifier, action: expected.first ?? "-")
        print("PROGRAMISTA-AKCJE-WYNIK \(title): \(counts?.allNames ?? []) (oczekiwane \(expected))")
        XCTAssertEqual(counts?.allOnElement, expected.count, "\(title): liczba akcji na elemencie wiersza", file: file, line: line)
        XCTAssertEqual(counts?.allNames ?? [], expected, "\(title): akcje elementu wiersza i ich kolejność", file: file, line: line)
        if !expected.isEmpty {
            XCTAssertEqual(counts?.runtime, 1, "\(title): „\(expected[0])” dokładnie raz", file: file, line: line)
        }
        return counts
    }

    /// Akcja z menu kontekstowego wiersza (przytrzymanie; z VoiceOver — stuknięcie dwukrotne
    /// z przytrzymaniem).
    @discardableResult
    func performContextMenuAction(
        _ action: String, on identifier: String, _ description: String,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let row = element(identifier)
        guard wait(row, description, file: file, line: line) else { return false }
        row.press(forDuration: 1.2)
        let button = self.button(action)
        guard wait(button, "pozycja menu kontekstowego „\(action)” — \(description)", timeout: 8, file: file, line: line) else {
            return false
        }
        button.tap()
        return true
    }

    /// Linie transkryptu bieżącego ekranu zawierające tekst (do logu).
    func transcriptLines(_ screen: String, containing texts: [String]) -> [String] {
        let transcript = readTranscript(screen) ?? ""
        return transcript.split(separator: "\n").map(String.init).filter { line in
            texts.contains { line.contains($0) }
        }
    }
}
