import BackgroundTasks
import Foundation
import ProgramistaKit
import UIKit
import UserNotifications
import XCTest
@testable import Programista

/// Krok 16b: część systemowa przypomnień na symulatorze (`docs/ios/powiadomienia.md`, 11.2):
/// wyzwalacz kalendarzowy w strefie `Europe/Warsaw` przy innej strefie procesu, próba limitu
/// oczekujących powiadomień, kategorie i treść żądań adaptera, klucze `Info.plist` sprawdzania
/// w tle, adapter `BGTaskScheduler` i zgodność reguły wbudowanej czasu polskiego z bazą stref
/// systemu. Wyniki pomiarów idą do logu (`PROGRAMISTA-POWIADOMIENIA …`).
final class RemindersSystemTests: XCTestCase {
    private let center = UNUserNotificationCenter.current()

    /// Chwila z zapisu ISO 8601 (UTC).
    private func utc(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    // MARK: wyzwalacz (6.3)

    /// `nextTriggerDate()` wyzwalacza zbudowanego dla Warszawy jest tą samą bezwzględną chwilą,
    /// gdy proces działa w innej strefie (zima i lato). Gdyby system pominął strefę ze składników
    /// daty, adapter musiałby przejść na `UNTimeIntervalNotificationTrigger` (projekt, 6.3).
    func test01_calendarTriggerKeepsWarsawInstantInOtherZones() {
        let originalTZ = ProcessInfo.processInfo.environment["TZ"]
        let originalDefault = NSTimeZone.default
        defer {
            if let originalTZ { setenv("TZ", originalTZ, 1) } else { unsetenv("TZ") }
            tzset()
            NSTimeZone.resetSystemTimeZone()
            NSTimeZone.default = originalDefault
        }
        // 20 marca i 1 lipca 19:15 czasu polskiego w przyszłym roku: zawsze w przyszłości (jednorazowy
        // wyzwalacz z przeszłości nie ma następnej chwili), 20 marca zawsze w czasie zimowym (UTC+1,
        // zmiana czasu jest w ostatnią niedzielę marca), 1 lipca w letnim (UTC+2).
        let year = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: Date()).year! + 1
        let cases: [(String, Date)] = [
            ("zima", utc("\(year)-03-20T18:15:00Z")),
            ("lato", utc("\(year)-07-01T17:15:00Z")),
        ]
        for zoneID in ["America/New_York", "Asia/Tokyo", "UTC", "Europe/Warsaw"] {
            setenv("TZ", zoneID, 1)
            tzset()
            NSTimeZone.resetSystemTimeZone()
            NSTimeZone.default = TimeZone(identifier: zoneID)!
            for (name, fire) in cases {
                let trigger = UserNotificationScheduler.trigger(for: fire)
                let next = trigger.nextTriggerDate()
                print("PROGRAMISTA-POWIADOMIENIA wyzwalacz strefa=\(zoneID) \(name) oczekiwane=\(fire) nextTriggerDate=\(next.map { "\($0)" } ?? "brak") składniki=\(trigger.dateComponents)")
                XCTAssertNotNil(next, "\(zoneID), \(name): brak następnej chwili")
                if let next {
                    XCTAssertEqual(next.timeIntervalSince1970, fire.timeIntervalSince1970, accuracy: 1, "\(zoneID), \(name)")
                }
                XCTAssertFalse(trigger.repeats)
            }
        }
        // Ta sama chwila z pakietu (czas polski z bazy stref systemu).
        let day = CalendarDay(year: year, month: 7, day: 1)!
        let time = ClockTime(hour: 19, minute: 15)!
        XCTAssertEqual(PolishTimeZone.standard.date(day: day, time: time), cases[1].1)
    }

    // MARK: limit oczekujących (6.2)

    // Próba limitu (70 żądań, odczyt oczekujących) i zapis przez adapter z odczytem skrótu są
    // w `RemindersScreensTests.test11_systemPermissionDialog` (zlecenie `proba-powiadomien`,
    // w procesie aplikacji po zgodzie z okna systemu): w gospodarzu testów jednostkowych bez
    // zgody system przyjmuje żądania bez błędu, ale żadnego nie zatrzymuje (przebieg 25:
    // 70 dodanych, 0 oczekujących).

    // MARK: kategorie i treść żądań (6.9, 6.10)

    func test03_categoriesAndRequestContent() async throws {
        UserNotificationScheduler.registerCategories(center: center)
        let categories = await center.notificationCategories()
        let series = try XCTUnwrap(categories.first { $0.identifier == NotificationIdentifiers.seriesCategory })
        let single = try XCTUnwrap(categories.first { $0.identifier == NotificationIdentifiers.singleCategory })
        XCTAssertEqual(series.actions.map(\.identifier), [NotificationIdentifiers.stopAction])
        XCTAssertEqual(series.actions.map(\.title), ["Nie przypominaj więcej"])
        XCTAssertFalse(series.actions[0].options.contains(.foreground), "„Nie przypominaj więcej” wykonuje się w tle")
        XCTAssertTrue(single.actions.isEmpty)
        XCTAssertEqual(series.hiddenPreviewsBodyPlaceholder, "Przypomnienie o programie")
        XCTAssertEqual(single.hiddenPreviewsBodyPlaceholder, "Przypomnienie o programie")

        let reminderID = UUID()
        let fire = Date().addingTimeInterval(3 * 86_400).rounded(toSeconds: 60)
        let planned = PlannedNotification(
            identifier: NotificationIdentifiers.reminder(reminderID, number: 1), fireDate: fire,
            title: "Wiadomości", body: "TVP 1, 19:30, rozpocznie się za 15 minut.",
            threadIdentifier: reminderID.uuidString.lowercased(), categoryIdentifier: NotificationIdentifiers.seriesCategory,
            interruptionLevel: .active, relevanceScore: 0.5, targetContentIdentifier: reminderID.uuidString.lowercased(),
            userInfo: ["przypomnienie": reminderID.uuidString.lowercased(), "numer": "1", "skrot": "abc"]
        )
        let request = UserNotificationScheduler.request(for: planned)
        XCTAssertEqual(request.identifier, planned.identifier)
        XCTAssertEqual(request.content.title, "Wiadomości")
        XCTAssertEqual(request.content.body, "TVP 1, 19:30, rozpocznie się za 15 minut.")
        XCTAssertNotNil(request.content.sound)
        XCTAssertNil(request.content.badge)
        XCTAssertEqual(request.content.threadIdentifier, planned.threadIdentifier)
        XCTAssertEqual(request.content.categoryIdentifier, NotificationIdentifiers.seriesCategory)
        XCTAssertEqual(request.content.targetContentIdentifier, planned.targetContentIdentifier)
        XCTAssertEqual(request.content.interruptionLevel, .active)
        XCTAssertEqual(request.content.relevanceScore, 0.5, accuracy: 0.001)
        XCTAssertEqual(UserNotificationScheduler.strings(request.content.userInfo), planned.userInfo)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.nextTriggerDate()?.timeIntervalSince1970 ?? 0, fire.timeIntervalSince1970, accuracy: 1)

    }

    func test04_authorizationMapping() async {
        XCTAssertEqual(UserNotificationScheduler.authorization(.authorized), .authorized)
        XCTAssertEqual(UserNotificationScheduler.authorization(.provisional), .authorized)
        XCTAssertEqual(UserNotificationScheduler.authorization(.ephemeral), .authorized)
        XCTAssertEqual(UserNotificationScheduler.authorization(.denied), .denied)
        XCTAssertEqual(UserNotificationScheduler.authorization(.notDetermined), .notDetermined)
        let state = await UserNotificationScheduler(center: center).authorization()
        print("PROGRAMISTA-POWIADOMIENIA zgoda w gospodarzu testów: \(state.rawValue)")
    }

    // MARK: sprawdzanie w tle (6.6)

    /// Klucze `Info.plist` w paczce aplikacji (gospodarz testów) i adapter `BGTaskScheduler`.
    /// Na symulatorze `submit` zwykle kończy się błędem „niedostępne” — wynik trafia do logu.
    func test05_backgroundRefreshKeysAndAdapter() async throws {
        let info = Bundle.main.infoDictionary ?? [:]
        let modes = info[BackgroundRefreshIdentifiers.backgroundModesKey] as? [String] ?? []
        let permitted = info[BackgroundRefreshIdentifiers.permittedIdentifiersKey] as? [String] ?? []
        XCTAssertTrue(modes.contains(BackgroundRefreshIdentifiers.backgroundMode), "UIBackgroundModes: \(modes)")
        XCTAssertEqual(permitted, [BackgroundRefreshIdentifiers.task])
        // Numer kompilacji (`CURRENT_PROJECT_VERSION` z ios/project.yml) to dodatnia liczba całkowita.
        // Właściwy numer sprawdza procedura wydania (docs/ios/wydawanie.md), więc test nie zmienia się
        // z każdą kompilacją.
        let build = info["CFBundleVersion"] as? String ?? ""
        XCTAssertTrue((Int(build) ?? 0) > 0, "CFBundleVersion: \(build)")

        let scheduler = BackgroundRefreshTaskScheduler()
        let request = BackgroundRefreshRequest(earliestBeginDate: Date().addingTimeInterval(3600))
        var outcome = "zgłoszone"
        do {
            try await scheduler.submit(request)
        } catch {
            let code = (error as NSError).code
            outcome = "błąd \(code) (\(error.localizedDescription))"
        }
        let pending = await BGTaskScheduler.shared.pendingTaskRequests()
        let refreshStatus = await MainActor.run { UIApplication.shared.backgroundRefreshStatus.rawValue }
        print("PROGRAMISTA-POWIADOMIENIA zadanie w tle: \(outcome), oczekujące=\(pending.map(\.identifier)), odświeżanie w tle=\(refreshStatus)")
        await scheduler.cancel(identifier: BackgroundRefreshIdentifiers.task)
        let afterCancel = await BGTaskScheduler.shared.pendingTaskRequests()
        XCTAssertFalse(afterCancel.contains { $0.identifier == BackgroundRefreshIdentifiers.task })
    }

    // MARK: czas polski (6.3)

    /// Reguła wbudowana w pakiet (UTC+1, letni UTC+2 od ostatniej niedzieli marca do ostatniej
    /// niedzieli października, zmiana o 01:00 UTC) zgadza się z bazą stref iOS co godzinę przez
    /// lata 2024–2032 (krok 16a sprawdził to na Linuksie).
    func test06_builtInPolishTimeMatchesSystemZone() {
        XCTAssertTrue(PolishTimeZone.standard.usesSystemZone)
        let start = utc("2024-01-01T00:00:00Z")
        let end = utc("2033-01-01T00:00:00Z")
        var date = start
        var differences = 0
        while date < end {
            if PolishTimeZone.builtIn.secondsFromGMT(at: date) != PolishTimeZone.standard.secondsFromGMT(at: date) {
                differences += 1
            }
            date = date.addingTimeInterval(3600)
        }
        print("PROGRAMISTA-POWIADOMIENIA strefa: różnice reguły wbudowanej i bazy iOS w latach 2024–2032: \(differences)")
        XCTAssertEqual(differences, 0)
    }
}

private extension Date {
    /// Zaokrąglenie w dół do pełnych `seconds` (wyzwalacz ma dokładność sekundy).
    func rounded(toSeconds seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: (timeIntervalSince1970 / seconds).rounded(.down) * seconds)
    }
}
