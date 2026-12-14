import XCTest

/// Tryb transkryptów: `nagraj` zapisuje wzorce w repozytorium (pierwszy przebieg
/// i świadoma zmiana interfejsu), domyślnie `porownaj` — różnica z wzorcem to błąd
/// testu. W przebiegu na Macu: opcja `--nagraj` skryptu `ios/ci/lokalnie.sh`
/// (zmienna `TEST_RUNNER_PROGRAMISTA_TRANSKRYPTY`).
enum TranscriptMode {
    static var isRecording: Bool {
        ProcessInfo.processInfo.environment["PROGRAMISTA_TRANSKRYPTY"] == "nagraj"
    }
}

/// Wersja aplikacji w transkrypcie „O programie”: każde wydanie zmienia numer wersji
/// i kompilacji, a wzorzec ma być stały. Zapis „wersja WERSJA, kompilacja KOMPILACJA”
/// zastępuje liczby w transkrypcie z przebiegu i we wzorcu.
enum TranscriptVersion {
    static func normalized(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"Aplikacja: wersja [0-9][0-9A-Za-z.\-]*(, kompilacja [0-9A-Za-z.\-]+)?"#,
            with: "Aplikacja: wersja WERSJA, kompilacja KOMPILACJA",
            options: .regularExpression
        )
    }
}

/// Sprawdzenia ekranu: transkrypt dostępności, audyt, zrzut.
extension AppSession {
    /// Transkrypt dostępności bieżącego ekranu z aplikacji (`nil` po przekroczeniu czasu).
    func readTranscript(_ screen: String) -> String? {
        send(["rodzaj": "transkrypt", "ekran": screen])
    }

    /// Linie transkryptu bieżącego ekranu zawierające tekst. `screen` to tylko etykieta
    /// odczytu w logu aplikacji — taki odczyt nie ma wzorca.
    func transcriptLines(_ screen: String, containing texts: [String]) -> [String] {
        let transcript = readTranscript(screen) ?? ""
        return transcript.split(separator: "\n").map(String.init).filter { line in
            texts.contains { line.contains($0) }
        }
    }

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
            XCTFail("Brak wzorca transkryptu „\(screen)” (Transkrypty/\(screen).txt). Nagraj go: lokalnie.sh --nagraj.", file: file, line: line)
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

    /// `performAccessibilityAudit` bieżącego ekranu z wyjątkami z `AuditExceptions`. Rodzaje
    /// uwag zależą od wariantu sesji (`AccessibilityAudit.types`).
    func audit(_ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        AccessibilityAudit.run(
            app: app, screen: screen, types: AccessibilityAudit.types(dark: dark, largestText: largestText),
            file: file, line: line
        )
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

    /// Transkrypt i audyt ekranu naraz — dla każdego układu ekranu. Stan, który różni się od
    /// innego, już audytowanego ekranu tylko treścią, ma sam transkrypt (`checkTranscript`).
    func checkScreen(_ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        checkTranscript(screen, file: file, line: line)
        audit(screen, file: file, line: line)
    }
}
