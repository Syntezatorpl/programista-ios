import Foundation
import Testing

@testable import ProgramistaKit

@Suite("Przypomnienia: planowanie powiadomień (sekcja 6.2)")
struct ReminderPlannerTests {
    private let polish: @Sendable (Date) -> Int = { PolishTimeZone.builtIn.secondsFromGMT(at: $0) }

    /// `count` programów co minutę od 19:00, każdy z jednym powiadomieniem 15 minut przed.
    private func reminders(_ count: Int, start: String = "19:00") -> [Reminder] {
        let base = warsaw("2026-12-10", start)
        return (0..<count).map { index in
            let date = base.addingTimeInterval(TimeInterval(index * 60))
            let local = reminderZone.local(date)
            let item = reminderItem(local.time.text, "Program \(index)")
            return makeReminder(tvCandidate(item))
        }
    }

    private func plan(_ reminders: [Reminder], settings: ReminderSettings = ReminderSettings(), now: Date = warsaw("2026-12-10", "08:00"), options: NotificationPlanOptions = NotificationPlanOptions()) -> NotificationPlan {
        NotificationPlanner.plan(reminders: reminders, settings: settings, now: now, zone: reminderZone, deviceOffset: polish, options: options)
    }

    @Test func singleNotificationContent() {
        let reminder = makeReminder(tvCandidate(reminderItem("19:30")))
        let result = plan([reminder])
        #expect(result.notifications.count == 1)
        let notification = result.notifications[0]
        #expect(notification.identifier == "przyp.\(reminder.id.uuidString.lowercased()).1")
        #expect(notification.fireDate == warsaw("2026-12-10", "19:15"))
        #expect(notification.title == "Wiadomości")
        #expect(notification.body == "TVP 1, 19:30, rozpocznie się za 15 minut.")
        #expect(notification.threadIdentifier == reminder.id.uuidString.lowercased())
        #expect(notification.categoryIdentifier == NotificationIdentifiers.singleCategory)
        #expect(notification.interruptionLevel == .active)
        #expect(notification.relevanceScore == 0.5)
        #expect(notification.userInfo[NotificationIdentifiers.reminderKey] == reminder.id.uuidString.lowercased())
        #expect(notification.userInfo[NotificationIdentifiers.numberKey] == "1")
        #expect(notification.digest.count == 16)
        #expect(!result.hasGuardian)
    }

    @Test func seriesCategoriesAndRelevance() {
        let reminder = makeReminder(tvCandidate(reminderItem("19:30")), timing: ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
        let notifications = plan([reminder]).notifications
        #expect(notifications.map(\.categoryIdentifier) == [
            NotificationIdentifiers.seriesCategory, NotificationIdentifiers.seriesCategory,
            NotificationIdentifiers.seriesCategory, NotificationIdentifiers.singleCategory,
        ])
        #expect(notifications.map(\.relevanceScore) == [0.5, 0.5, 0.5, 1.0])
        #expect(notifications.map(\.body) == [
            "TVP 1, 19:30, rozpocznie się za 15 minut.", "TVP 1, 19:30, rozpocznie się za 10 minut.",
            "TVP 1, 19:30, rozpocznie się za 5 minut.", "TVP 1, 19:30, rozpoczyna się teraz.",
        ])
    }

    /// Budżet 60 i strażnik minutę po 60. chwili (limit systemu: 64).
    @Test func budgetAndGuardian() {
        let exact = plan(reminders(60))
        #expect(exact.notifications.count == 60)
        #expect(!exact.hasGuardian)

        let over = plan(reminders(70))
        #expect(over.notifications.count == 61)
        #expect(over.omittedCount == 10)
        let guardian = over.notifications[60]
        #expect(guardian.identifier == NotificationIdentifiers.guardian)
        #expect(guardian.fireDate == over.notifications[59].fireDate.addingTimeInterval(60))
        #expect(guardian.title == "Przypomnienia")
        #expect(guardian.body == "Otwórz Programistę, aby zaplanować kolejne przypomnienia.")
        #expect(over.notifications.count <= 64)
        // Najwcześniejsze mają pierwszeństwo.
        #expect(over.notifications.prefix(60).map(\.fireDate) == over.notifications.prefix(60).map(\.fireDate).sorted())
    }

    /// Remis chwil: wcześniejszy program, potem identyfikator.
    @Test func tieOrdering() {
        let early = makeReminder(tvCandidate(reminderItem("19:30", "A")), timing: ReminderTiming(leadMinutes: 30))
        let late = makeReminder(tvCandidate(reminderItem("19:45", "B")), timing: ReminderTiming(leadMinutes: 45))
        // Oba o 19:00 — najpierw program o 19:30.
        #expect(plan([late, early]).notifications.map(\.title) == ["A", "B"])
        let first = makeReminder(tvCandidate(reminderItem("19:30", "C")), id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
        let second = makeReminder(tvCandidate(reminderItem("19:30", "D")), id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!)
        #expect(plan([second, first]).notifications.map(\.title) == ["C", "D"])
    }

    @Test func pastNotificationsAreDropped() {
        let reminder = makeReminder(tvCandidate(reminderItem("19:30")), timing: ReminderTiming(leadMinutes: 15, intervalMinutes: 5))
        let notifications = plan([reminder], now: warsaw("2026-12-10", "19:22")).notifications
        #expect(notifications.map(\.identifier).map { $0.hasSuffix(".3") || $0.hasSuffix(".4") } == [true, true])
        #expect(plan([reminder], now: warsaw("2026-12-10", "19:31")).notifications.isEmpty)
    }

    /// Telefon w innej strefie — dopisek „czasu polskiego”.
    @Test func foreignZoneBody() {
        let reminder = makeReminder(tvCandidate(reminderItem("19:30")))
        let london = NotificationPlanner.plan(
            reminders: [reminder], settings: ReminderSettings(), now: warsaw("2026-12-10", "08:00"), zone: reminderZone,
            deviceOffset: { _ in 0 }
        )
        #expect(london.notifications[0].body == "TVP 1, 19:30 czasu polskiego, rozpocznie się za 15 minut.")
    }

    /// „Pilne” tylko w wariancie z uprawnieniem i tylko w ostatniej godzinie przed emisją.
    @Test func timeSensitiveOnlyWithinHour() {
        let reminder = makeReminder(tvCandidate(reminderItem("19:30")), timing: ReminderTiming(leadMinutes: 90, intervalMinutes: 30))
        let plain = plan([reminder]).notifications.map(\.interruptionLevel)
        #expect(plain.allSatisfy { $0 == .active })
        let entitled = plan([reminder], options: NotificationPlanOptions(timeSensitiveEnabled: true)).notifications.map(\.interruptionLevel)
        #expect(entitled == [.active, .timeSensitive, .timeSensitive, .timeSensitive])
    }

    /// Różnica z oczekującymi: dodaj, usuń, zastąp; bez zmian — brak operacji.
    @Test func changesAgainstPending() {
        let a = makeReminder(tvCandidate(reminderItem("19:30", "A")))
        let b = makeReminder(tvCandidate(reminderItem("20:00", "B")))
        let current = plan([a, b])
        let pendingAll = current.notifications.map { PendingNotification(identifier: $0.identifier, userInfo: $0.userInfo) }
        #expect(NotificationPlanner.changes(plan: current, pending: pendingAll).isEmpty)

        // Brak jednego — dodaj; obcy prefiks — nie ruszaj; nieznany nasz — usuń.
        let foreign = PendingNotification(identifier: "inna.aplikacja", userInfo: [:])
        let stale = PendingNotification(identifier: "przyp.00000000-0000-0000-0000-000000000009.1", userInfo: [:])
        let changes = NotificationPlanner.changes(plan: current, pending: [pendingAll[0], foreign, stale])
        #expect(changes.add.map(\.identifier) == [current.notifications[1].identifier])
        #expect(changes.remove == [stale.identifier])

        // Zmieniona treść albo data — zastąp (ten sam identyfikator).
        var moved = a
        moved.startDate = warsaw("2026-12-10", "19:35")
        moved.start = time("19:35")
        let replaced = NotificationPlanner.changes(plan: plan([moved, b]), pending: pendingAll)
        #expect(replaced.add.map(\.identifier) == [current.notifications[0].identifier])
        #expect(replaced.remove.isEmpty)
    }

    /// Uzgodnienie jest idempotentne: drugi przebieg nie wykonuje operacji.
    @Test func syncIsIdempotent() async {
        let scheduler = InMemoryNotificationScheduler(authorization: .authorized)
        let current = plan(reminders(3))
        for notification in NotificationPlanner.changes(plan: current, pending: await scheduler.pending()).add {
            try? await scheduler.add(notification)
        }
        let second = NotificationPlanner.changes(plan: current, pending: await scheduler.pending())
        #expect(second.isEmpty)
    }

    /// Atrapa centrum zachowuje 64 najwcześniejsze, jak system.
    @Test func inMemorySchedulerKeepsEarliest() async throws {
        let scheduler = InMemoryNotificationScheduler(authorization: .authorized, capacity: 64)
        for index in (0..<70).reversed() {
            let date = warsaw("2026-12-10", "19:00").addingTimeInterval(TimeInterval(index * 60))
            try await scheduler.add(PlannedNotification(identifier: "przyp.test.\(index)", fireDate: date, title: "", body: "", threadIdentifier: "", categoryIdentifier: ""))
        }
        let pending = await scheduler.pendingSorted
        #expect(pending.count == 64)
        #expect(pending.last?.identifier == "przyp.test.63")
    }

    @Test func identifierParsing() {
        let id = UUID()
        let identifier = NotificationIdentifiers.reminder(id, number: 3)
        #expect(NotificationIdentifiers.parse(identifier)?.id == id)
        #expect(NotificationIdentifiers.parse(identifier)?.number == 3)
        #expect(NotificationIdentifiers.parse(NotificationIdentifiers.guardian) == nil)
        #expect(NotificationIdentifiers.parse("przyp.nie-uuid.1") == nil)
        #expect(NotificationIdentifiers.parse("inna.\(id.uuidString).1") == nil)
    }
}
