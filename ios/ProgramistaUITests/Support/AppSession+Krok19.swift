import XCTest

/// Pomocnicze kroki testów interfejsu kroku 19 (akcje ulubionych na wierszu, „Widok” jako menu).
extension AppSession {
    /// Liczby akcji o nazwie z diagnostyki aplikacji: na elemencie wiersza (to dostaje VoiceOver,
    /// z akcjami dziedziczonymi z komórki listy) i łącznie z przodkami (akcja dziedziczona liczy
    /// się wtedy przy każdym przodku, który ją ma).
    struct RowActionCounts {
        /// Publiczne `accessibilityCustomActions` na elemencie.
        let declared: Int
        /// Niepubliczne `_accessibilityCustomActions` na elemencie (z nich korzysta VoiceOver).
        let runtime: Int
        /// Niepubliczne `_accessibilityCustomActions` na elemencie i przodkach.
        let runtimeWithAncestors: Int
        /// Krok 20: wszystkie akcje elementu (dowolna nazwa); -1 — brak w odpowiedzi.
        var allOnElement = -1
        /// Krok 21: nazwy wszystkich akcji elementu w kolejności listy (tak je podaje pokrętło).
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

    /// Diagnostyka akcji wiersza (`akcje-wiersza`) do logu przebiegu: całość bez prefiksu
    /// (pełny log testów), a linie z akcją o tej nazwie, środowisko i sumy z prefiksem
    /// `PROGRAMISTA-AKCJE` (podsumowanie przebiegu).
    @discardableResult
    func printRowActions(_ title: String, row identifier: String, action: String) -> RowActionCounts? {
        guard let text = send(["rodzaj": "akcje-wiersza", "element": identifier, "akcja": action]) else {
            print("PROGRAMISTA-AKCJE \(title) brak odpowiedzi aplikacji")
            return nil
        }
        print("== akcje wiersza \(title)\n\(text.prefix(40_000))")
        var element: [Int] = []
        var all: [Int] = []
        var everything = -1
        var names: [String] = []
        for line in text.split(separator: "\n") {
            let important = line.hasPrefix("środowisko") || line.hasPrefix("element:") || line.hasPrefix("SUMA")
                || line.hasPrefix("ELEMENT") || line.hasPrefix("WSZYSTKIE-NA-ELEMENCIE")
                || line.contains("z tą nazwą: 1") || line.contains("z tą nazwą: 2") || line.contains("z tą nazwą: 3")
                || line.contains("„\(action)”")
            if important {
                print("PROGRAMISTA-AKCJE \(title) \(line.prefix(560))")
            }
            let numbers = line.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            if line.hasPrefix("SUMA") {
                all = numbers
            } else if line.hasPrefix("ELEMENT") {
                element = numbers
            } else if line.hasPrefix("WSZYSTKIE-NA-ELEMENCIE") {
                everything = numbers.first ?? -1
                names = Self.actionNames(fromAllLine: line)
            }
        }
        guard element.count >= 2, all.count >= 2 else { return nil }
        var counts = RowActionCounts(declared: element[element.count - 2], runtime: element[element.count - 1], runtimeWithAncestors: all[all.count - 1])
        counts.allOnElement = everything
        counts.allNames = names
        return counts
    }

    /// Krok 21: akcje elementu wiersza jak przy VoiceOver — dokładnie te nazwy, w tej kolejności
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
