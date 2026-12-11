import XCTest

/// Krok 19 — poprawki po drugim teście na iPhonie (2026-12-10, iOS 27).
///
/// Część B (punkty 14–17, 49, 50–57): na pokrętle „Czynności” akcja ulubionych jest dwa razy.
/// Dla każdego wariantu dróg akcji (`FavoriteActionsVariant`, zmienna
/// `PROGRAMISTA_UI_WARIANT_AKCJE`) — diagnostyka w procesie aplikacji: akcje niestandardowe
/// wiersza i jego przodków (publiczne i niepubliczne `_accessibilityCustomActions`, z których
/// korzysta VoiceOver), interakcje widoków, wczytane pakiety dostępności; potem sprawdzenie,
/// że droga bez VoiceOver (przesunięcie albo menu kontekstowe) nadal działa.
///
/// Część C (punkt 11): „Widok” jako `Menu` SwiftUI (`ViewModeMenu`) w dwóch wariantach cech
/// (`MenuControlVariant`): bez zmian i bez publicznej cechy przycisku. Każdy: surowe dane
/// kontrolki, linia transkryptu, otwarcie menu stuknięciem i aktywacją jak VoiceOver, wybrana
/// pozycja oznaczona jako wybrana, wybór zmienia widok, cel dotyku co najmniej 44 pt; przy
/// największym tekście — audyt, zrzut i mieszczenie się na 375 pt.
final class RowActionsAndViewMenuTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    // MARK: - Część B

    @MainActor
    func test01_favoriteActionVariants() {
        let variants: [(name: String, voiceOver: Bool)] = [
            ("przesuniecie-i-menu", false),
            ("przesuniecie", false),
            ("menu", false),
            ("menu-i-akcja", false),
            ("akcja", false),
            ("akcja-przy-voiceover", true),
            ("akcja-przy-voiceover", false),
            // Krok 20 (do porównań) i krok 21 (wariant aplikacji).
            ("menu-przy-voiceover", true),
            ("menu-i-akcja-przy-voiceover", true),
            ("menu-i-akcja-przy-voiceover", false),
        ]
        for variant in variants {
            checkFavoriteActions(variant: variant.name, likeVoiceOver: variant.voiceOver)
        }
    }

    @MainActor
    private func checkFavoriteActions(variant: String, likeVoiceOver: Bool) {
        let title = variant + (likeVoiceOver ? " (jak z VoiceOver)" : "")
        let session = AppSession(tab: "telewizja")
        session.app.launchEnvironment["PROGRAMISTA_UI_WARIANT_AKCJE"] = variant
        if likeVoiceOver {
            session.app.launchEnvironment["PROGRAMISTA_UI_JAK_VOICEOVER"] = "1"
        }
        session.launch()
        let rowID = "stacja:teleman/TVP-1"
        let row = session.element(rowID)
        guard session.wait(row, "stacja TVP 1 (\(title))") else { return }
        let counts = session.printRowActions(title, row: rowID, action: "Dodaj do ulubionych")
        let transcript = session.transcriptLines("akcje-\(variant)", containing: ["TVP 1"])
        print("PROGRAMISTA-AKCJE \(title) transkrypt: \(transcript.joined(separator: " | "))")

        // Warianty „…-przy-voiceover” bez VoiceOver: przesunięcie i menu kontekstowe.
        let withVoiceOverSwitch = variant.hasSuffix("-przy-voiceover")
        let named = variant == "akcja" || variant == "menu-i-akcja"
            || (likeVoiceOver && (variant == "akcja-przy-voiceover" || variant == "menu-i-akcja-przy-voiceover"))
        let swipe = variant == "przesuniecie-i-menu" || variant == "przesuniecie" || (withVoiceOverSwitch && !likeVoiceOver)
        let menu = variant == "przesuniecie-i-menu" || variant == "menu" || variant == "menu-i-akcja"
            || (withVoiceOverSwitch && !likeVoiceOver)
            || (likeVoiceOver && (variant == "menu-przy-voiceover" || variant == "menu-i-akcja-przy-voiceover"))

        // Dodanie pierwszą drogą bez VoiceOver (a bez niej — akcją VoiceOver).
        var added = false
        if swipe {
            added = session.performSwipeAction("Dodaj do ulubionych", on: rowID, "przesunięcie (\(title))")
        } else if menu {
            added = session.performContextMenuAction("Dodaj do ulubionych", on: rowID, "menu kontekstowe (\(title))")
        } else if named {
            added = session.performCustomAction("Dodaj do ulubionych", on: "TVP 1")
        }
        let favorite = added && session.waitForLabel(row, "label == %@", "TVP 1, ulubiona")

        // Usunięcie drugą drogą: menu kontekstowe, akcja VoiceOver albo znów przesunięcie.
        var removed = false
        if favorite {
            if menu && swipe {
                removed = session.performContextMenuAction("Usuń z ulubionych", on: rowID, "menu kontekstowe (\(title))")
            } else if named {
                removed = session.performCustomAction("Usuń z ulubionych", on: "TVP 1")
            } else if swipe {
                removed = session.performSwipeAction("Usuń z ulubionych", on: rowID, "przesunięcie (\(title))")
            } else if menu {
                removed = session.performContextMenuAction("Usuń z ulubionych", on: rowID, "menu kontekstowe (\(title))")
            }
            removed = removed && session.waitForLabel(row, "label == %@", "TVP 1")
        }
        let summary = counts.map {
            "na elemencie: publiczne \($0.declared), _accessibilityCustomActions \($0.runtime); z przodkami \($0.runtimeWithAncestors)"
        } ?? "brak liczb"
        print("PROGRAMISTA-AKCJE-WYNIK \(title): \(summary); dodanie \(favorite ? "działa" : "NIE działa"), usunięcie \(removed ? "działa" : "NIE działa")")
        XCTAssertTrue(favorite && removed, "Wariant „\(title)”: dodanie albo usunięcie z ulubionych nie zadziałało")
    }

    /// Konfiguracja aplikacji — krok 21, jeden wariant `menu-i-akcja-przy-voiceover` na wszystkich
    /// zakładkach: jak przy VoiceOver element wiersza ma dokładnie jedną akcję — nazwaną (samo menu
    /// kontekstowe nie daje na iPhonie pozycji na pokrętle, czwarty odsłuch), akcja nazwana działa
    /// i menu kontekstowe działa; bez VoiceOver — przesunięcie (jedna akcja na elemencie,
    /// dziedziczona z komórki listy) i menu kontekstowe.
    @MainActor
    func test04_appliedFavoriteActionsPerTab() {
        // Telewizja bez VoiceOver: przesunięcie i menu kontekstowe.
        checkApplied(tab: "telewizja", row: "stacja:teleman/TVP-1", label: "TVP 1", likeVoiceOver: false,
                     add: .swipe, remove: .contextMenu)
        // Jak przy VoiceOver — akcja nazwana i menu kontekstowe, na każdej zakładce.
        checkApplied(tab: "telewizja", row: "stacja:teleman/TVP-1", label: "TVP 1", likeVoiceOver: true,
                     add: .named, remove: .contextMenu)
        checkApplied(tab: "radio", row: "stacja:polskieradio/jedynka", label: "Polskie Radio Jedynka", likeVoiceOver: true,
                     add: .contextMenu, remove: .named)
        checkApplied(tab: "ulubione", row: "ulubiona:tv/teleman/TVP-1", label: "TVP 1", likeVoiceOver: true,
                     add: nil, remove: .named)
    }

    private enum Way: String {
        case swipe = "przesunięcie"
        case contextMenu = "menu kontekstowe"
        case named = "akcja VoiceOver"
    }

    @MainActor
    private func checkApplied(tab: String, row rowID: String, label: String, likeVoiceOver: Bool, add: Way?, remove: Way) {
        let title = "\(tab)\(likeVoiceOver ? " (jak z VoiceOver)" : "")"
        let session = AppSession(tab: tab)
        if likeVoiceOver {
            session.app.launchEnvironment["PROGRAMISTA_UI_JAK_VOICEOVER"] = "1"
        }
        session.launch()
        let row = session.element(rowID)
        guard session.wait(row, "wiersz \(label) (\(title))") else { return }
        let firstAction = add == nil ? "Usuń z ulubionych" : "Dodaj do ulubionych"
        let counts = likeVoiceOver
            ? session.assertRowActions("zastosowany \(title)", row: rowID, expected: [firstAction])
            : session.printRowActions("zastosowany \(title)", row: rowID, action: firstAction)
        if let add {
            XCTAssertTrue(performFavorite(add, "Dodaj do ulubionych", row: rowID, label: label, session) && session.waitForLabel(row, "label == %@", "\(label), ulubiona"),
                          "\(title): dodanie (\(add.rawValue)) nie zadziałało")
        }
        if add == nil {
            // Ulubione: wiersz znika po usunięciu.
            XCTAssertTrue(performFavorite(remove, "Usuń z ulubionych", row: rowID, label: label, session) && session.waitUntilGone(row, "\(label) po usunięciu"),
                          "\(title): usunięcie (\(remove.rawValue)) nie zadziałało")
        } else {
            XCTAssertTrue(performFavorite(remove, "Usuń z ulubionych", row: rowID, label: label, session) && session.waitForLabel(row, "label == %@", label),
                          "\(title): usunięcie (\(remove.rawValue)) nie zadziałało")
        }
        // Krok 21: jedna akcja — bez VoiceOver z przesunięcia (dziedziczona z komórki listy), przy
        // VoiceOver akcja nazwana (jej nazwy i liczbę sprawdza `assertRowActions` wyżej).
        print("PROGRAMISTA-AKCJE-WYNIK zastosowany \(title): na elemencie \(counts?.runtime ?? -1) (oczekiwane 1), publiczne \(counts?.declared ?? -1), wszystkie \(counts?.allOnElement ?? -1)")
        XCTAssertEqual(counts?.runtime, 1, "\(title): liczba akcji „\(firstAction)” na elemencie wiersza (symulator)")
    }

    @MainActor
    private func performFavorite(_ way: Way, _ action: String, row: String, label: String, _ session: AppSession) -> Bool {
        switch way {
        case .swipe: return session.performSwipeAction(action, on: row, "\(label) (\(way.rawValue))")
        case .contextMenu: return session.performContextMenuAction(action, on: row, "\(label) (\(way.rawValue))")
        case .named: return session.performCustomAction(action, on: label)
        }
    }

    // MARK: - Część C

    @MainActor
    func test02_viewMenuVariants() {
        for variant in ["standardowy", "bez-cechy-przycisku"] {
            checkViewMenu(variant: variant)
        }
    }

    @MainActor
    private func checkViewMenu(variant: String) {
        let session = AppSession(tab: "telewizja")
        session.app.launchEnvironment["PROGRAMISTA_UI_WIDOK_FORMA"] = "menu"
        session.app.launchEnvironment["PROGRAMISTA_UI_WARIANT_WIDOK"] = variant
        session.launch()
        guard session.wait(session.element("stacja:teleman/TVP-1"), "stacja TVP 1 (widok \(variant))") else { return }
        session.printControlDiagnostics("widok-menu \(variant)", ["viewModePicker", "moreMenu"])
        let lines = session.transcriptLines("widok-menu-\(variant)", containing: ["Widok", "Więcej"])
        print("PROGRAMISTA-WIDOK \(variant) transkrypt: \(lines.joined(separator: " | "))")

        let picker = session.element("viewModePicker")
        let frame = picker.frame
        print("PROGRAMISTA-WIDOK \(variant) rama \(frame), trafialny \(picker.isHittable), etykieta „\(picker.label)”, wartość „\(picker.value as? String ?? "-")”")
        XCTAssertGreaterThanOrEqual(frame.height, 44, "Wariant „\(variant)”: cel dotyku „Widok” niższy niż 44 pt")

        // Stuknięcie: menu, wybrana pozycja oznaczona, „wg dni” zmienia widok.
        session.tap("viewModePicker", "Widok (\(variant))")
        let byDay = session.button("wg dni")
        let byChannel = session.button("wg kanałów")
        let opened = byDay.waitForExistence(timeout: 5)
        var selectedMarked = false
        if opened {
            let menuLines = session.transcriptLines("widok-menu-otwarte-\(variant)", containing: ["wg "])
            print("PROGRAMISTA-WIDOK \(variant) otwarte menu: \(menuLines.joined(separator: " | ")); XCUITest: wg kanałów wybrane \(byChannel.isSelected), wg dni wybrane \(byDay.isSelected)")
            selectedMarked = Self.marksSelected("wg kanałów", in: menuLines) || (byChannel.isSelected && !byDay.isSelected)
            byDay.tap()
        }
        let changed = session.element("dzien:2026-12-08").waitForExistence(timeout: 5)
        let labelChanged = picker.label.contains("wg dni")
        print("PROGRAMISTA-WIDOK \(variant) stukniecie: menu \(opened ? "otwarte" : "NIE otwarte"), wybrana oznaczona \(selectedMarked), widok \(changed ? "zmieniony" : "NIE zmieniony"), etykieta „\(picker.label)”")
        XCTAssertTrue(opened && changed && labelChanged, "Wariant „\(variant)”: stuknięcie „Widok” nie otworzyło menu albo nie zmieniło widoku")
        XCTAssertTrue(selectedMarked, "Wariant „\(variant)”: wybrana pozycja menu nie jest oznaczona jako wybrana")

        // Aktywacja jak VoiceOver (stuknięcie dwukrotne): menu, „wg dni” wybrane, powrót.
        let route = session.activateLikeVoiceOver("viewModePicker")
        let activated = byChannel.waitForExistence(timeout: 5)
        var selectedAfter = false
        if activated {
            let menuLines = session.transcriptLines("widok-menu-aktywacja-\(variant)", containing: ["wg "])
            print("PROGRAMISTA-WIDOK \(variant) menu po aktywacji: \(menuLines.joined(separator: " | "))")
            selectedAfter = Self.marksSelected("wg dni", in: menuLines) || (byDay.isSelected && !byChannel.isSelected)
            byChannel.tap()
        }
        let back = session.element("stacja:teleman/TVP-1").waitForExistence(timeout: 5)
        print("PROGRAMISTA-WIDOK \(variant) aktywacja: \(route); menu \(activated ? "otwarte" : "NIE otwarte"), wybrana oznaczona \(selectedAfter), widok \(back ? "zmieniony" : "NIE zmieniony")")
        XCTAssertTrue(activated && back, "Wariant „\(variant)”: aktywacja jak VoiceOver nie otworzyła menu albo nie zmieniła widoku")
        XCTAssertTrue(selectedAfter, "Wariant „\(variant)”: po zmianie widoku wybrana pozycja menu nie jest oznaczona")
    }

    /// Linia transkryptu otwartego menu z pozycją oznaczoną jako wybrana („wg kanałów — przycisk,
    /// wybrany”), a żadna inna pozycja nie jest wybrana.
    private static func marksSelected(_ title: String, in lines: [String]) -> Bool {
        let selected = lines.filter { $0.contains("wybrany") }
        return selected.count == 1 && selected[0].contains(title)
    }

    /// Konfiguracja aplikacji przy największym tekście (AX5) na 375 pt: audyt (m.in. obcięty
    /// tekst), zrzut, rama w szerokości ekranu, menu działa.
    @MainActor
    func test03_viewMenuLargestText() {
        let session = AppSession(tab: "telewizja", largestText: true)
        session.launch()
        let picker = session.element("viewModePicker")
        guard session.wait(picker, "wybór widoku przy AX5") else { return }
        session.screenshot("widok-menu-ax5")
        let frame = picker.frame
        let screen = session.app.frame
        print("PROGRAMISTA-WIDOK ax5 rama \(frame), ekran \(screen.size), etykieta „\(picker.label)”")
        XCTAssertGreaterThanOrEqual(frame.height, 44)
        XCTAssertGreaterThanOrEqual(frame.minX, 0)
        XCTAssertLessThanOrEqual(frame.maxX, screen.maxX + 0.5, "„Widok” wychodzi poza szerokość ekranu")
        session.audit("tv-wg-kanalow-ax5")
        session.chooseViewMode("wg dni")
        // Przebieg 21: po zmianie widoku lista przy AX5 bywa przewinięta (pierwszy dzień nad
        // ekranem), więc wystarczy dowolny wiersz dnia.
        let anyDay = session.app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "dzien:")).firstMatch
        session.wait(anyDay, "wiersz dnia przy AX5")
        XCTAssertTrue(picker.label.contains("wg dni"), "„Widok” przy AX5 po wyborze: „\(picker.label)”")
    }
}
