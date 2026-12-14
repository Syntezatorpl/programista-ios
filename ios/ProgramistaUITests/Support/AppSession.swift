import XCTest

/// Ścieżki na komputerze z symulatorem (test i aplikacja na symulatorze widzą pliki
/// komputera). Katalog repozytorium wynika z położenia tego pliku przy kompilacji.
enum Paths {
    /// …/ios/ProgramistaUITests/Support/AppSession.swift → katalog repozytorium.
    static let repository: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    /// Wzorce transkryptów w repozytorium (jeden plik na ekran).
    static let transcripts = repository.appendingPathComponent("ios/ProgramistaUITests/Transkrypty")
    /// Transkrypty z bieżącego przebiegu (artefakt CI razem z logami).
    static let transcriptOutput = repository.appendingPathComponent("ios/build/logs/transkrypty")
    /// Zrzuty ekranu (artefakt CI): układ przy największym Dynamic Type i w trybie ciemnym.
    static let screenshots = repository.appendingPathComponent("ios/build/logs/zrzuty")
    /// Katalogi wymiany z aplikacją.
    static let channels = repository.appendingPathComponent("ios/build/kanal-testow")
}

/// Tryb transkryptów: `nagraj` zapisuje wzorce w repozytorium (pierwszy przebieg
/// i świadoma zmiana interfejsu), domyślnie `porownaj` — różnica z wzorcem to błąd
/// testu. W przebiegu na Macu: opcja `--nagraj` skryptu `ios/ci/lokalnie.sh`
/// (zmienna `TEST_RUNNER_PROGRAMISTA_TRANSKRYPTY`).
enum TranscriptMode {
    static var isRecording: Bool {
        ProcessInfo.processInfo.environment["PROGRAMISTA_TRANSKRYPTY"] == "nagraj"
    }
}

/// Wersja aplikacji w transkrypcie „O programie” (krok 11): każde nowe wydanie zmienia
/// numer wersji i kompilacji, a wzorzec ma być stały — inaczej każda zmiana wersji
/// wymagałaby nagrania wzorca (dziennik, „Odłożone do kroku 11”). Zapis „wersja WERSJA,
/// kompilacja KOMPILACJA” zastępuje liczby w transkrypcie z przebiegu i we wzorcu.
enum TranscriptVersion {
    static func normalized(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"Aplikacja: wersja [0-9][0-9A-Za-z.\-]*(, kompilacja [0-9A-Za-z.\-]+)?"#,
            with: "Aplikacja: wersja WERSJA, kompilacja KOMPILACJA",
            options: .regularExpression
        )
    }
}

/// Jedno uruchomienie aplikacji w teście interfejsu. Domyślnie na atrapie z przykładowymi
/// odpowiedziami mostu (powtarzalne dane, bez sieci); `mock: false` — prawdziwy Python.
@MainActor
final class AppSession {
    let app = XCUIApplication()
    private let channel: URL
    private var nextRequest = 1

    init(
        mock: Bool = true,
        tab: String? = nil,
        scenario: String? = nil,
        dark: Bool = false,
        largestText: Bool = false
    ) {
        channel = Paths.channels.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: channel, withIntermediateDirectories: true)
        var environment: [String: String] = [
            "PROGRAMISTA_UI_KANAL": channel.path,
            // Serwer wyszukiwania autora nie jest używany w testach.
            "PROGRAMISTA_HUB_BASE_URL": "http://127.0.0.1:9/programista-zablokowany-w-testach",
        ]
        if mock {
            environment["PROGRAMISTA_UI_ATRAPA"] = "1"
        }
        if let tab {
            environment["PROGRAMISTA_UI_ZAKLADKA"] = tab
        }
        if let scenario {
            environment["PROGRAMISTA_UI_SCENARIUSZ"] = scenario
        }
        if dark {
            environment["PROGRAMISTA_UI_WYGLAD"] = "ciemny"
        }
        var arguments = ["-AppleLanguages", "(pl)", "-AppleLocale", "pl_PL"]
        if largestText {
            environment["PROGRAMISTA_UI_TEKST"] = "najwiekszy"
            arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment = environment
        app.launchArguments = arguments
    }

    func launch() {
        app.launch()
    }

    // MARK: - Elementy

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func labeled(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    @discardableResult
    func wait(
        _ element: XCUIElement, _ description: String, timeout: TimeInterval = 15,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let found = element.waitForExistence(timeout: timeout)
        if !found {
            XCTFail("Nie ma elementu: \(description)", file: file, line: line)
            print("PROGRAMISTA-UI-BRAK \(description)")
            print(app.debugDescription)
        }
        return found
    }

    /// Czeka, aż etykieta elementu spełni warunek.
    @discardableResult
    func waitForLabel(
        _ element: XCUIElement, _ format: String, _ argument: String, timeout: TimeInterval = 15,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let predicate = NSPredicate(format: format, argument)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout)
        if result != .completed {
            XCTFail("Etykieta nie spełnia „\(format)” z „\(argument)”: \(element.exists ? element.label : "brak elementu")", file: file, line: line)
            return false
        }
        return true
    }

    func tap(_ identifier: String, _ description: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(identifier)
        if wait(target, description, file: file, line: line) {
            target.tap()
        }
    }

    /// Lista SwiftUI tworzy wiersze leniwie: przy dużym tekście wiersz poniżej ekranu nie
    /// istnieje, dopóki się do niego nie przewinie (ustalenie z kroku 6).
    @discardableResult
    func scrollTo(
        _ identifier: String, _ description: String, maxSwipes: Int = 10,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let target = element(identifier)
        _ = target.waitForExistence(timeout: 5)
        var swipes = 0
        while (!target.exists || !target.isHittable), swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
        wait(target, "\(description) (po \(swipes) przewinięciach)", timeout: 3, file: file, line: line)
        return target
    }

    /// Przewija listę w górę, aż element będzie widoczny (gdy leży nad bieżącym miejscem
    /// listy, np. przycisk nad listą po powrocie z ekranu przy największym tekście). Bez
    /// przewijania, gdy już jest widoczny: przeciągnięcie w dół na samej górze listy odświeża.
    /// `velocity: .slow` (krok 28, przebieg na Macu): krótsze przewinięcie, które nie przeskakuje niskiego
    /// elementu — na symulatorze x86_64 zwykłe przeciągnięcie potrafi przewinąć listę o więcej
    /// niż ekran i minąć przycisk aż do samej góry listy.
    @discardableResult
    func scrollBackTo(
        _ identifier: String, _ description: String, maxSwipes: Int = 10,
        velocity: XCUIGestureVelocity = .default,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let target = element(identifier)
        _ = target.waitForExistence(timeout: 3)
        var swipes = 0
        while (!target.exists || !target.isHittable), swipes < maxSwipes {
            app.swipeDown(velocity: velocity)
            swipes += 1
        }
        wait(target, "\(description) (po \(swipes) przewinięciach w górę)", timeout: 3, file: file, line: line)
        return target
    }

    /// Przewija do elementu i stuka w niego.
    func scrollAndTap(_ identifier: String, _ description: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = scrollTo(identifier, description, file: file, line: line)
        if target.exists {
            target.tap()
        }
    }

    /// Diagnostyka pasków (klasy i etykiety elementów) do logu przebiegu.
    func printDiagnostics(_ title: String) {
        let text = send(["rodzaj": "diagnostyka"]) ?? "brak odpowiedzi"
        print("PROGRAMISTA-DIAGNOSTYKA \(title)\n\(text.prefix(6_000))")
    }

    /// Wstecz: pierwszy przycisk paska nawigacji (gest „szorowania” robi to samo w VoiceOver).
    func goBack() {
        let back = app.navigationBars.firstMatch.buttons.firstMatch
        if back.waitForExistence(timeout: 5) {
            back.tap()
        }
    }

    /// Przycisk zakładki po etykiecie VoiceOver, a gdy go nie ma — po pozycji na pasku
    /// (etykiety sprawdza osobno `SkeletonScreensTests.test01_placeholderTabs`).
    func selectTab(_ label: String, index: Int, file: StaticString = #filePath, line: UInt = #line) {
        let tab = app.tabBars.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        if tab.waitForExistence(timeout: 5) {
            tab.tap()
            return
        }
        print("PROGRAMISTA-UI-ZAKLADKA brak etykiety „\(label)”, wybór po pozycji \(index)")
        let byIndex = app.tabBars.buttons.element(boundBy: index)
        if wait(byIndex, "zakładka nr \(index + 1)", file: file, line: line) {
            byIndex.tap()
        }
    }

    /// Nazwy widoków przeglądarki (pozycje menu „Widok”).
    static let viewModeTitles = ["wg kanałów", "wg dni", "wg kategorii"]

    /// Wybór widoku przeglądarki („wg kanałów”, „wg dni”, „wg kategorii”). Sprawdza skutek
    /// (menu zamknięte, wybór „Widok” pokazuje nową pozycję) i ponawia raz, zanim zgłosi błąd:
    /// na maszynach Codemagic dotknięcie pozycji menu raz nie zadziałało (menu zostało otwarte,
    /// wybór bez zmian; krok 15).
    func chooseViewMode(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let option = button(title)
        for attempt in 1...2 {
            // Po nieudanej próbie menu bywa nadal otwarte — wtedy tylko ponowne dotknięcie pozycji.
            if !(option.exists && option.isHittable) {
                tap("viewModePicker", "wybór widoku", file: file, line: line)
            }
            guard wait(option, "pozycja widoku „\(title)”", file: file, line: line) else { return }
            option.tap()
            if viewModeShows(title, option: option) { return }
            print("PROGRAMISTA-UI-WIDOK próba \(attempt): po dotknięciu „\(title)” menu nadal otwarte albo wybór bez zmian (\(element("viewModePicker").label), \(element("viewModePicker").value as? String ?? "-"))")
        }
        XCTFail("Wybór widoku „\(title)” nie zadziałał w 2 próbach", file: file, line: line)
    }

    /// Menu „Widok” zamknięte i wybór pokazuje pozycję `title` (etykieta albo wartość). Jeśli
    /// wybór nie pokazuje żadnej nazwy widoku, wystarcza zamknięte menu.
    private func viewModeShows(_ title: String, option: XCUIElement, timeout: TimeInterval = 3) -> Bool {
        let picker = element("viewModePicker")
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let menuClosed = !option.exists || !option.isHittable
            if menuClosed {
                let shown = "\(picker.label) \(picker.value as? String ?? "")"
                if shown.contains(title) || !Self.viewModeTitles.contains(where: { shown.contains($0) }) {
                    return true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        } while Date() < deadline
        return false
    }

    // MARK: - Wymiana z aplikacją

    /// Transkrypt dostępności bieżącego ekranu z aplikacji (`nil` po przekroczeniu czasu).
    func readTranscript(_ screen: String) -> String? {
        send(["rodzaj": "transkrypt", "ekran": screen])
    }

    /// Wykonuje akcję niestandardową VoiceOver na elemencie o etykiecie (dokładnej albo jej początku).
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

    /// Zlecenie dla aplikacji i jej odpowiedź (`nil` po przekroczeniu czasu).
    func send(_ fields: [String: String], timeout: TimeInterval = 45) -> String? {
        let id = nextRequest
        nextRequest += 1
        var payload: [String: Any] = ["id": id]
        for (key, value) in fields {
            payload[key] = value
        }
        let resultURL = channel.appendingPathComponent("wynik-\(id).txt")
        do {
            let data = try JSONSerialization.data(withJSONObject: payload)
            try data.write(to: channel.appendingPathComponent("zadanie-\(id).json"), options: .atomic)
        } catch {
            print("PROGRAMISTA-UI-KANAL nie udało się zapisać zlecenia: \(error)")
            return nil
        }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let data = try? Data(contentsOf: resultURL) {
                return String(decoding: data, as: UTF8.self)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        print("PROGRAMISTA-UI-KANAL brak odpowiedzi na zlecenie \(id) (\(fields))")
        return nil
    }

    // MARK: - Transkrypty, audyt, zrzuty

    /// Zapisuje transkrypt ekranu i porównuje go ze wzorcem w repozytorium
    /// (`ios/ProgramistaUITests/Transkrypty/<ekran>.txt`).
    func checkTranscript(_ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let text = readTranscript(screen).map(TranscriptVersion.normalized) else {
            XCTFail("Brak transkryptu „\(screen)” z aplikacji", file: file, line: line)
            print("PROGRAMISTA-TRANSKRYPT-AWARYJNY \(screen)")
            print(app.debugDescription)
            return
        }
        try? FileManager.default.createDirectory(at: Paths.transcriptOutput, withIntermediateDirectories: true)
        try? text.write(to: Paths.transcriptOutput.appendingPathComponent("\(screen).txt"), atomically: true, encoding: .utf8)
        let reference = Paths.transcripts.appendingPathComponent("\(screen).txt")
        if TranscriptMode.isRecording {
            try? FileManager.default.createDirectory(at: Paths.transcripts, withIntermediateDirectories: true)
            try? text.write(to: reference, atomically: true, encoding: .utf8)
            print("PROGRAMISTA-TRANSKRYPT \(screen): nagrany")
            return
        }
        guard let expected = try? String(contentsOf: reference, encoding: .utf8) else {
            XCTFail("Brak wzorca transkryptu „\(screen)” (Transkrypty/\(screen).txt). Nagraj go: transkrypty=nagraj.", file: file, line: line)
            print("PROGRAMISTA-TRANSKRYPT \(screen): brak wzorca")
            return
        }
        let difference = TranscriptDifference.lines(expected: expected, actual: text)
        if difference.isEmpty {
            print("PROGRAMISTA-TRANSKRYPT \(screen): zgodny")
        } else {
            print("PROGRAMISTA-TRANSKRYPT \(screen): RÓŻNICA\n" + difference.joined(separator: "\n"))
            XCTFail("Transkrypt „\(screen)” różni się od wzorca:\n" + difference.joined(separator: "\n"), file: file, line: line)
        }
    }

    /// `performAccessibilityAudit` bieżącego ekranu z wyjątkami z `AuditExceptions`.
    func audit(_ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        AccessibilityAudit.run(app: app, screen: screen, file: file, line: line)
    }

    func screenshot(_ name: String) {
        try? FileManager.default.createDirectory(at: Paths.screenshots, withIntermediateDirectories: true)
        let shot = XCUIScreen.main.screenshot()
        try? shot.pngRepresentation.write(to: Paths.screenshots.appendingPathComponent("\(name).png"))
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        XCTContext.runActivity(named: "Zrzut \(name)") { activity in
            activity.add(attachment)
        }
    }

    /// Transkrypt i audyt ekranu naraz — standard dla każdego ekranu.
    func checkScreen(_ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        checkTranscript(screen, file: file, line: line)
        audit(screen, file: file, line: line)
    }
}
