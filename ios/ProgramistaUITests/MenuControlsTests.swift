import XCTest

/// Kontrolki z menu SwiftUI bez publicznej cechy przycisku: „Widok” (`ViewModeMenu`),
/// „Więcej” i wybory `ChoiceMenu` („Odstęp”, „Kategoria”) — linie transkryptu, cel dotyku co
/// najmniej 44 pt, otwarcie menu stuknięciem i aktywacją jak VoiceOver, wybrana pozycja
/// oznaczona jako wybrana, wybór zmienia widok albo wartość. Przy największym tekście rozmiar
/// „Widok” sprawdza `AccessibilitySettingsTests`.
final class MenuControlsTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    @MainActor
    func test01_viewMenu() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        guard session.wait(session.element(Row.tvp1), "stacja TVP 1") else { return }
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
        let changed = session.element(Row.today).waitForExistence(timeout: 5)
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
        let back = session.element(Row.tvp1).waitForExistence(timeout: 5)
        print("PROGRAMISTA-WIDOK aktywacja: \(route); menu \(activated ? "otwarte" : "NIE otwarte"), wybrana oznaczona \(selectedAfter), widok \(back ? "zmieniony" : "NIE zmieniony")")
        XCTAssertTrue(activated && back, "aktywacja jak VoiceOver nie otworzyła menu albo nie zmieniła widoku")
        XCTAssertTrue(selectedAfter, "po zmianie widoku wybrana pozycja menu nie jest oznaczona")
    }

    /// „Więcej”: linie transkryptu, stuknięcie otwiera menu i „Programy archiwalne”, a dla
    /// informacji — aktywacja jak VoiceOver (stuknięcie dwukrotne).
    @MainActor
    func test02_moreMenu() {
        let session = AppSession(tab: "telewizja")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        let lines = session.transcriptLines("wiecej-menu", containing: ["Więcej", "Odśwież"])
        print("PROGRAMISTA-WIECEJ transkrypt:\n" + lines.joined(separator: "\n"))

        session.tap("moreMenu", "Więcej")
        let archive = session.button("Programy archiwalne")
        let moreOpened = archive.waitForExistence(timeout: 5)
        if moreOpened { archive.tap() }
        let archiveShown = session.element("archiveHint").waitForExistence(timeout: 8)
        print("PROGRAMISTA-WIECEJ stukniecie: menu \(moreOpened ? "otwarte" : "NIE otwarte"), ekran \(archiveShown ? "otwarty" : "NIE otwarty")")
        XCTAssertTrue(moreOpened && archiveShown, "stuknięcie „Więcej” nie otworzyło menu albo ekranu")
        if archiveShown {
            session.goBack()
            session.wait(session.element(Row.tvp1), "powrót do Telewizji")
        }

        let moreRoute = session.activateLikeVoiceOver("moreMenu")
        let about = session.button("O programie")
        let moreActivated = about.waitForExistence(timeout: 5)
        if moreActivated { about.tap() }
        let aboutShown = session.element("screenHeading").waitForExistence(timeout: 8)
        print("PROGRAMISTA-WIECEJ aktywacja: \(moreRoute); menu \(moreActivated ? "otwarte" : "NIE otwarte"), ekran \(aboutShown ? "otwarty" : "NIE otwarty")")
    }

    /// „Odstęp” w ustawieniach powiadomień i „Kategoria” w formularzu zgłoszenia jako
    /// `ChoiceMenu`: linia transkryptu „…, przycisk z menu” (jak „Widok”), menu otwiera się
    /// stuknięciem, wybór zmienia wartość.
    @MainActor
    func test03_choiceMenusInSettingsAndFeedback() {
        let session = AppSession.reminders(notifications: "zgoda")
        session.launch()
        session.wait(session.element(Row.tvp1), "stacja TVP 1")
        session.openReminders()
        session.tap("notificationSettingsRow", "Ustawienia powiadomień")
        session.wait(session.element("notificationStatus"), "stan zgody")
        session.toggleSwitch("repeatToggle", "Przypominaj w odstępach co")
        let interval = session.scrollTo("intervalPicker", "„Odstęp” w ustawieniach")
        let line = session.transcriptLines("ustawienia-odstep", containing: ["Odstęp"])
        print("PROGRAMISTA-ODSTEP ustawienia: \(line)")
        XCTAssertTrue(line.contains { $0.contains("Odstęp, 5 minut — przycisk z menu") }, "„Odstęp” w ustawieniach: \(line)")
        interval.tap()
        let fifteen = session.button("15 minut")
        if session.wait(fifteen, "pozycja „15 minut” w ustawieniach") {
            fifteen.tap()
        }
        session.waitForLabel(interval, "label == %@", "Odstęp, 15 minut")
        session.waitForLabel(session.scrollTo("timingSummary", "podsumowanie"), "label CONTAINS %@", "co 15 minut")

        let feedback = AppSession(tab: "telewizja")
        feedback.launch()
        feedback.openFromMenu("Zgłoś błąd lub sugestię")
        let kind = feedback.element("feedbackKind")
        guard feedback.wait(kind, "„Kategoria”") else { return }
        feedback.waitForLabel(kind, "label == %@", "Kategoria, Błąd")
        kind.tap()
        let suggestion = feedback.button("Sugestia")
        if feedback.wait(suggestion, "pozycja „Sugestia”") {
            suggestion.tap()
        }
        feedback.waitForLabel(kind, "label == %@", "Kategoria, Sugestia")
    }

    /// Linia transkryptu otwartego menu z pozycją oznaczoną jako wybrana („wg kanałów — przycisk,
    /// wybrany”), a żadna inna pozycja nie jest wybrana.
    private static func marksSelected(_ title: String, in lines: [String]) -> Bool {
        let selected = lines.filter { $0.contains("wybrany") }
        return selected.count == 1 && selected[0].contains(title)
    }
}
