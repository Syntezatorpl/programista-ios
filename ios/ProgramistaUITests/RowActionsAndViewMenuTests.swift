import XCTest

/// „Widok” jako `Menu` SwiftUI (`ViewModeMenu`) bez publicznej cechy przycisku: linia
/// transkryptu, cel dotyku co najmniej 44 pt, otwarcie menu stuknięciem i aktywacją jak
/// VoiceOver, wybrana pozycja oznaczona jako wybrana, wybór zmienia widok. Przy największym
/// tekście rozmiar „Widok” sprawdza `AccessibilitySettingsTests`.
final class RowActionsAndViewMenuTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test02_viewMenu() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        guard session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1") else { return }
        let lines = session.transcriptLines("widok-menu", containing: ["Widok", "Więcej"])
        print("PROGRAMISTA-WIDOK transkrypt: \(lines.joined(separator: " | "))")

        let picker = session.element("viewModePicker")
        let frame = picker.frame
        print("PROGRAMISTA-WIDOK rama \(frame), trafialny \(picker.isHittable), etykieta „\(picker.label)”, wartość „\(picker.value as? String ?? "-")”")
        XCTAssertGreaterThanOrEqual(frame.height, 44, "cel dotyku „Widok” niższy niż 44 pt")

        // Stuknięcie: menu, wybrana pozycja oznaczona, „wg dni” zmienia widok.
        session.tap("viewModePicker", "Widok")
        let byDay = session.button("wg dni")
        let byChannel = session.button("wg kanałów")
        let opened = byDay.waitForExistence(timeout: 5)
        var selectedMarked = false
        if opened {
            let menuLines = session.transcriptLines("widok-menu-otwarte", containing: ["wg "])
            print("PROGRAMISTA-WIDOK otwarte menu: \(menuLines.joined(separator: " | ")); XCUITest: wg kanałów wybrane \(byChannel.isSelected), wg dni wybrane \(byDay.isSelected)")
            selectedMarked = Self.marksSelected("wg kanałów", in: menuLines) || (byChannel.isSelected && !byDay.isSelected)
            byDay.tap()
        }
        let changed = session.element("dzien:2026-12-08").waitForExistence(timeout: 5)
        let labelChanged = picker.label.contains("wg dni")
        print("PROGRAMISTA-WIDOK stukniecie: menu \(opened ? "otwarte" : "NIE otwarte"), wybrana oznaczona \(selectedMarked), widok \(changed ? "zmieniony" : "NIE zmieniony"), etykieta „\(picker.label)”")
        XCTAssertTrue(opened && changed && labelChanged, "stuknięcie „Widok” nie otworzyło menu albo nie zmieniło widoku")
        XCTAssertTrue(selectedMarked, "wybrana pozycja menu nie jest oznaczona jako wybrana")

        // Aktywacja jak VoiceOver (stuknięcie dwukrotne): menu, „wg dni” wybrane, powrót.
        let route = session.activateLikeVoiceOver("viewModePicker")
        let activated = byChannel.waitForExistence(timeout: 5)
        var selectedAfter = false
        if activated {
            let menuLines = session.transcriptLines("widok-menu-aktywacja", containing: ["wg "])
            print("PROGRAMISTA-WIDOK menu po aktywacji: \(menuLines.joined(separator: " | "))")
            selectedAfter = Self.marksSelected("wg dni", in: menuLines) || (byDay.isSelected && !byChannel.isSelected)
            byChannel.tap()
        }
        let back = session.element("stacja:teleman/TVP-1").waitForExistence(timeout: 5)
        print("PROGRAMISTA-WIDOK aktywacja: \(route); menu \(activated ? "otwarte" : "NIE otwarte"), wybrana oznaczona \(selectedAfter), widok \(back ? "zmieniony" : "NIE zmieniony")")
        XCTAssertTrue(activated && back, "aktywacja jak VoiceOver nie otworzyła menu albo nie zmieniła widoku")
        XCTAssertTrue(selectedAfter, "po zmianie widoku wybrana pozycja menu nie jest oznaczona")
    }

    /// Linia transkryptu otwartego menu z pozycją oznaczoną jako wybrana („wg kanałów — przycisk,
    /// wybrany”), a żadna inna pozycja nie jest wybrana.
    private static func marksSelected(_ title: String, in lines: [String]) -> Bool {
        let selected = lines.filter { $0.contains("wybrany") }
        return selected.count == 1 && selected[0].contains(title)
    }
}
