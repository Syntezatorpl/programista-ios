import XCTest

/// Czynności na wierszach: przesunięcie w bok, menu kontekstowe, akcje nazwane (pokrętło
/// „Czynności” VoiceOver) i porównanie akcji elementu wiersza z oczekiwanymi.
extension AppSession {
    /// Akcje elementu wiersza z odczytu w aplikacji (to dostaje VoiceOver, z akcjami
    /// dziedziczonymi z komórki listy).
    struct RowActionCounts {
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

    /// Akcje elementu wiersza (zlecenie `akcje-wiersza`): odpowiedź aplikacji do logu
    /// z prefiksem `PROGRAMISTA-AKCJE` i liczby do sprawdzeń.
    private func rowActions(_ title: String, row identifier: String, action: String) -> RowActionCounts? {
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
        guard let runtime = element.last else { return nil }
        return RowActionCounts(runtime: runtime, allOnElement: everything, allNames: names)
    }

    /// Akcje elementu wiersza — dokładnie te nazwy, w tej kolejności (każda akcja raz; nic nie
    /// dokłada drugiej pozycji). Jak przy VoiceOver są to akcje nazwane w kolejności menu
    /// kontekstowego; bez VoiceOver — akcja przycisku przesunięcia w bok. Pusta lista: wiersz
    /// bez żadnej akcji (np. program, który trwa).
    func assertRowActions(
        _ title: String, row identifier: String, expected: [String],
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let counts = rowActions(title, row: identifier, action: expected.first ?? "-")
        print("PROGRAMISTA-AKCJE-WYNIK \(title): \(counts?.allNames ?? []) (oczekiwane \(expected))")
        XCTAssertEqual(counts?.allOnElement, expected.count, "\(title): liczba akcji na elemencie wiersza", file: file, line: line)
        XCTAssertEqual(counts?.allNames ?? [], expected, "\(title): akcje elementu wiersza i ich kolejność", file: file, line: line)
        XCTAssertEqual(counts?.runtime, expected.isEmpty ? 0 : 1, "\(title): „\(expected.first ?? "-")” na elemencie wiersza", file: file, line: line)
    }

    /// Akcja przycisku przesunięcia w bok (bez VoiceOver).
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

    /// Otwiera menu kontekstowe wiersza przytrzymaniem (z VoiceOver — stuknięcie dwukrotne
    /// z przytrzymaniem).
    func openContextMenu(on row: XCUIElement) {
        row.press(forDuration: Self.pressDuration)
    }

    /// Akcja z menu kontekstowego wiersza.
    @discardableResult
    func performContextMenuAction(
        _ action: String, on identifier: String, _ description: String,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let row = element(identifier)
        guard wait(row, description, file: file, line: line) else { return false }
        openContextMenu(on: row)
        let button = self.button(action)
        guard wait(button, "pozycja menu kontekstowego „\(action)” — \(description)", timeout: 8, file: file, line: line) else {
            return false
        }
        button.tap()
        return true
    }

    /// Wykonuje akcję nazwaną VoiceOver (pokrętło „Czynności”) na elemencie o etykiecie
    /// (dokładnej albo jej początku).
    @discardableResult
    func performCustomAction(
        _ action: String, on element: String,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        guard let result = send(["rodzaj": "akcja", "element": element, "akcja": action]) else {
            XCTFail("Brak odpowiedzi aplikacji na akcję „\(action)”", file: file, line: line)
            return false
        }
        print("PROGRAMISTA-UI-AKCJA \(result)")
        if !result.hasPrefix("WYKONANO") {
            XCTFail(result, file: file, line: line)
            return false
        }
        return true
    }
}
