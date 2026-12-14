import XCTest

/// Przypomnienia o emisji: sesja z centrum powiadomień atrapy, plan powiadomień, reakcje
/// na powiadomienia i okno zgody systemu.
extension AppSession {
    /// Sesja przypomnień: centrum powiadomień atrapy w danym stanie zgody
    /// (`PROGRAMISTA_UI_POWIADOMIENIA`: `zgoda`, `odmowa`, `brak-decyzji`, `brak-decyzji-odmowa`,
    /// `system`), opcjonalnie zachowanie jak przy VoiceOver i przykładowe przypomnienia
    /// (`PROGRAMISTA_UI_PRZYPOMNIENIA=przyklad`).
    static func reminders(
        tab: String = "telewizja", notifications: String = "zgoda", likeVoiceOver: Bool = false,
        sample: Bool = false, dark: Bool = false, largestText: Bool = false
    ) -> AppSession {
        let session = AppSession(tab: tab, dark: dark, largestText: largestText, likeVoiceOver: likeVoiceOver)
        session.app.launchEnvironment["PROGRAMISTA_UI_POWIADOMIENIA"] = notifications
        if sample {
            session.app.launchEnvironment["PROGRAMISTA_UI_PRZYPOMNIENIA"] = "przyklad"
        }
        return session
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
