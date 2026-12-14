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
    /// Transkrypty z bieżącego przebiegu (razem z logami przebiegu).
    static let transcriptOutput = repository.appendingPathComponent("ios/build/logs/transkrypty")
    /// Zrzuty ekranu: układ przy największym Dynamic Type i w trybie ciemnym.
    static let screenshots = repository.appendingPathComponent("ios/build/logs/zrzuty")
    /// Katalogi wymiany z aplikacją.
    static let channels = repository.appendingPathComponent("ios/build/kanal-testow")
}

/// Identyfikatory wierszy z przykładowych odpowiedzi atrapy, z których korzysta wiele testów.
/// Dzień przykładów to wtorek 2026-12-08, a „teraz” w atrapie to 19:00: „Kawa czy herbata?”
/// (06:00–19:30) jest emitowana, „Wiadomości” (19:30) i „Pogoda” (20:05) są przed emisją.
enum Row {
    static let tvp1 = "stacja:teleman/TVP-1"
    static let jedynka = "stacja:polskieradio/jedynka"
    static let today = "dzien:2026-12-08"
    static let kawa = "program:06:00|Kawa czy herbata?|0"
    static let wiadomosci = "program:19:30|Wiadomości|0"
    static let pogoda = "program:20:05|Pogoda|0"
    static let tvFavorite = "ulubiona:tv/teleman/TVP-1"
    static let radioFavorite = "ulubiona:radio/polskieradio/jedynka"
}

/// Jedno uruchomienie aplikacji w teście interfejsu. Domyślnie na atrapie z przykładowymi
/// odpowiedziami mostu (powtarzalne dane, bez sieci); `mock: false` — prawdziwy Python.
/// `likeVoiceOver` — wiersze zachowują się jak przy działającym VoiceOver (`RowActionWays`
/// w aplikacji): menu kontekstowe i akcje nazwane, bez przesunięcia w bok.
@MainActor
final class AppSession {
    let app = XCUIApplication()
    /// Wariant wyglądu: audyt trybu ciemnego sprawdza tylko kontrast, a audyt największego
    /// tekstu — wszystko poza kontrastem (`AccessibilityAudit.types`).
    let dark: Bool
    let largestText: Bool
    private let channel: URL
    private var nextRequest = 1

    /// Długość przytrzymania, które otwiera menu kontekstowe wiersza.
    static let pressDuration: TimeInterval = 1.2
    /// Najdłuższe czekanie na element przed pierwszym przewinięciem listy w dół (`scrollTo`)
    /// i w górę (`scrollBackTo`). Przy wierszu poniżej ekranu, którego lista leniwa jeszcze nie
    /// utworzyła, to czas stracony, ale krótsze czekanie zaczyna przewijać listę, która jeszcze
    /// się wczytuje (np. wyniki wyszukiwania przy dwóch symulatorach naraz), i audyt widzi wtedy
    /// inny fragment ekranu niż we wzorcowym przebiegu.
    static let scrollWait: TimeInterval = 5
    static let scrollBackWait: TimeInterval = 3

    init(
        mock: Bool = true,
        tab: String? = nil,
        scenario: String? = nil,
        dark: Bool = false,
        largestText: Bool = false,
        likeVoiceOver: Bool = false
    ) {
        self.dark = dark
        self.largestText = largestText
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
        if likeVoiceOver {
            environment["PROGRAMISTA_UI_JAK_VOICEOVER"] = "1"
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

    /// Element o identyfikatorze zaczynającym się od `prefix` i etykiecie zawierającej `text`
    /// (wiersze „Teraz w TV” mają w identyfikatorze stację z pakietu).
    func element(withIdentifierPrefix prefix: String, labelContaining text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", prefix, text))
            .firstMatch
    }

    // MARK: - Czekanie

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

    /// Czeka, aż etykieta (albo inna właściwość z `format`) elementu spełni warunek.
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

    // MARK: - Stuknięcia i przewijanie

    func tap(_ identifier: String, _ description: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(identifier)
        if wait(target, description, file: file, line: line) {
            target.tap()
        }
    }

    /// Przewija listę w dół, aż element będzie na ekranie. Lista SwiftUI tworzy wiersze
    /// leniwie: przy dużym tekście wiersz poniżej ekranu nie istnieje, dopóki się do niego nie
    /// przewinie. `velocity: .slow` — krótsze przewinięcia, które nie mijają niskiego elementu;
    /// `requireHittable: false` dla tekstu, którego XCUITest nie uznaje za „do stuknięcia”
    /// nawet na ekranie (wystarcza, że istnieje).
    @discardableResult
    func scrollTo(
        _ identifier: String, _ description: String, maxSwipes: Int = 10,
        velocity: XCUIGestureVelocity = .default, requireHittable: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        scrollTo(
            element(identifier), description, maxSwipes: maxSwipes, velocity: velocity,
            requireHittable: requireHittable, file: file, line: line
        )
    }

    @discardableResult
    func scrollTo(
        _ target: XCUIElement, _ description: String, maxSwipes: Int = 10,
        velocity: XCUIGestureVelocity = .default, requireHittable: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        _ = target.waitForExistence(timeout: Self.scrollWait)
        var swipes = 0
        while !Self.isReady(target, requireHittable: requireHittable), swipes < maxSwipes {
            app.swipeUp(velocity: velocity)
            swipes += 1
        }
        wait(target, "\(description) (po \(swipes) przewinięciach)", timeout: 3, file: file, line: line)
        return target
    }

    /// Przewija listę w górę, aż element będzie widoczny (gdy leży nad bieżącym miejscem
    /// listy, np. przycisk nad listą po powrocie z ekranu przy największym tekście). Bez
    /// przewijania, gdy już jest widoczny: przeciągnięcie w dół na samej górze listy odświeża.
    /// `velocity: .slow`: na symulatorze x86_64 zwykłe przeciągnięcie potrafi przewinąć listę
    /// o więcej niż ekran i minąć niski przycisk aż do samej góry listy.
    @discardableResult
    func scrollBackTo(
        _ identifier: String, _ description: String, maxSwipes: Int = 10,
        velocity: XCUIGestureVelocity = .default, requireHittable: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let target = element(identifier)
        _ = target.waitForExistence(timeout: Self.scrollBackWait)
        var swipes = 0
        while !Self.isReady(target, requireHittable: requireHittable), swipes < maxSwipes {
            app.swipeDown(velocity: velocity)
            swipes += 1
        }
        wait(target, "\(description) (po \(swipes) przewinięciach w górę)", timeout: 3, file: file, line: line)
        return target
    }

    private static func isReady(_ target: XCUIElement, requireHittable: Bool) -> Bool {
        target.exists && (!requireHittable || target.isHittable)
    }

    /// Przewija do elementu i stuka w niego.
    func scrollAndTap(_ identifier: String, _ description: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = scrollTo(identifier, description, file: file, line: line)
        if target.exists {
            target.tap()
        }
    }

    /// Przesuwa treść ekranu w górę o `points` przeciągnięciem bez rozpędu (przewinięcie
    /// o dokładną odległość, np. żeby wielowierszowy nagłówek był cały nad paskiem zakładek).
    func dragContentUp(by points: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -points)))
    }

    // MARK: - Wymiana z aplikacją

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
}
