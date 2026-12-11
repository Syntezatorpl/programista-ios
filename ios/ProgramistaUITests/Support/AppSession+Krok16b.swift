import XCTest

/// Pomocnicze kroki testów interfejsu przypomnień (krok 16b).
extension AppSession {
    /// Wiersze programów TVP 1 z dnia przykładów (2026-12-08); w atrapie „teraz” to 19:00.
    nonisolated static let kawaRow = "program:06:00|Kawa czy herbata?|0"
    nonisolated static let wiadomosciRow = "program:19:30|Wiadomości|0"
    nonisolated static let pogodaRow = "program:20:05|Pogoda|0"

    /// Sesja przypomnień: centrum powiadomień atrapy w danym stanie zgody
    /// (`PROGRAMISTA_UI_POWIADOMIENIA`: `zgoda`, `odmowa`, `brak-decyzji`, `brak-decyzji-odmowa`,
    /// `system`), opcjonalnie zachowanie jak przy VoiceOver (krok 21: menu kontekstowe i opcje
    /// jako akcje nazwane, bez przesunięcia)
    /// i przykładowe przypomnienia (`PROGRAMISTA_UI_PRZYPOMNIENIA=przyklad`).
    static func reminders(
        tab: String = "telewizja", notifications: String = "zgoda", likeVoiceOver: Bool = false,
        sample: Bool = false, dark: Bool = false, largestText: Bool = false
    ) -> AppSession {
        let session = AppSession(tab: tab, dark: dark, largestText: largestText)
        session.app.launchEnvironment["PROGRAMISTA_UI_POWIADOMIENIA"] = notifications
        if likeVoiceOver {
            session.app.launchEnvironment["PROGRAMISTA_UI_JAK_VOICEOVER"] = "1"
        }
        if sample {
            session.app.launchEnvironment["PROGRAMISTA_UI_PRZYPOMNIENIA"] = "przyklad"
        }
        return session
    }

    /// Telewizja → TVP 1 → dziś: lista programów.
    func openTvPrograms(file: StaticString = #filePath, line: UInt = #line) {
        tap("stacja:teleman/TVP-1", "stacja TVP 1", file: file, line: line)
        tap("dzien:2026-12-08", "dzień dzisiejszy TVP 1", file: file, line: line)
        wait(element(Self.wiadomosciRow), "program Wiadomości", file: file, line: line)
    }

    /// Menu „Więcej” → „Przypomnienia”.
    func openReminders(file: StaticString = #filePath, line: UInt = #line) {
        tap("moreMenu", "menu Więcej", file: file, line: line)
        let item = button("Przypomnienia")
        if wait(item, "pozycja „Przypomnienia” w menu Więcej", file: file, line: line) {
            item.tap()
        }
        wait(element("notificationSettingsRow"), "wiersz „Ustawienia powiadomień”", file: file, line: line)
    }

    /// Plan powiadomień z aplikacji (zlecenie `plan-powiadomien`): linie powiadomień, stan zgody.
    struct ReminderPlan {
        let notifications: [String]
        let authorization: String
    }

    func reminderPlan(_ title: String) -> ReminderPlan {
        let text = send(["rodzaj": "plan-powiadomien"]) ?? ""
        print("PROGRAMISTA-PLAN \(title)\n\(text)")
        let lines = text.split(separator: "\n").map(String.init)
        let authorization = lines.first { $0.hasPrefix("zgoda: ") }.map { String($0.dropFirst(7)) } ?? "brak"
        let notifications = lines.filter { !$0.hasPrefix("zgoda: ") && !$0.hasPrefix("liczba: ") }
        return ReminderPlan(notifications: notifications, authorization: authorization)
    }

    /// Reakcja na powiadomienie jak `didReceive` (zlecenie `powiadomienie`): `pierwsze`,
    /// `usuniete`, `straznik` albo identyfikator; akcja `otworz` albo `stop`.
    @discardableResult
    func respondToNotification(
        _ element: String, action: String = "otworz", file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        guard let result = send(["rodzaj": "powiadomienie", "element": element, "akcja": action]) else {
            XCTFail("Brak odpowiedzi aplikacji na powiadomienie „\(element)”", file: file, line: line)
            return false
        }
        print("PROGRAMISTA-POWIADOMIENIE \(result)")
        if !result.hasPrefix("WYKONANO") {
            XCTFail(result, file: file, line: line)
            return false
        }
        return true
    }

    /// Ruch jednym palcem w górę (`up`) albo w dół na elemencie, jak VoiceOver (zlecenie
    /// `dostosuj` — `accessibilityIncrement` w aplikacji; XCUITest na iOS nie ma `increment()`).
    func adjustLikeVoiceOver(_ identifier: String, up: Bool, file: StaticString = #filePath, line: UInt = #line) {
        guard let result = send(["rodzaj": "dostosuj", "element": identifier, "akcja": up ? "plus" : "minus"]) else {
            XCTFail("Brak odpowiedzi aplikacji na dostosowanie „\(identifier)”", file: file, line: line)
            return
        }
        print("PROGRAMISTA-DOSTOSUJ \(result)")
        if !result.hasPrefix("WYKONANO") {
            XCTFail(result, file: file, line: line)
        }
    }

    /// Element o identyfikatorze zaczynającym się od `prefix` i etykiecie zawierającej `text`
    /// (wiersze „Teraz w TV” mają w identyfikatorze stację z pakietu).
    func element(withIdentifierPrefix prefix: String, labelContaining text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", prefix, text))
            .firstMatch
    }

    /// Okno systemu (SpringBoard) z prośbą o zgodę na powiadomienia: „Pozwól” — po nazwie
    /// angielskiej albo polskiej, a gdy żadnej nie ma — drugi przycisk okna. Nazwy do logu.
    @discardableResult
    func allowSystemNotificationsAlert(timeout: TimeInterval = 15) -> Bool {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: timeout) else {
            print("PROGRAMISTA-ZGODA brak okna systemu po \(Int(timeout)) s")
            return false
        }
        let names = alert.buttons.allElementsBoundByIndex.map(\.label)
        print("PROGRAMISTA-ZGODA okno „\(alert.label)”, przyciski: \(names)")
        for name in ["Allow", "Pozwól", "Zezwól", "Zezwalaj"] where alert.buttons[name].exists {
            alert.buttons[name].tap()
            return true
        }
        let second = alert.buttons.element(boundBy: 1)
        guard second.exists else { return false }
        second.tap()
        return true
    }
}
