import Foundation

/// Powiadomienia przypomnień: reakcja na powiadomienie i uzgodnienie planu z systemem.
extension RemindersService {
    /// Reakcja na powiadomienie (`didReceive`). „Nie przypominaj więcej” usuwa przypomnienie
    /// bez ogłoszenia (aplikacja zwykle działa w tle).
    public func handleNotification(identifier: String, action: NotificationResponseAction) async -> ReminderRoute {
        if identifier == NotificationIdentifiers.guardian {
            await syncNotifications()
            return .remindersList(announcement: nil)
        }
        guard let parsed = NotificationIdentifiers.parse(identifier) else { return .none }
        switch action {
        case .stop:
            // Najpierw oczekujące — nawet gdy zapis pliku się nie uda.
            await scheduler.removePending(NotificationIdentifiers.all(for: parsed.id))
            _ = await remove(parsed.id, announces: false)
            return .none
        case .open:
            await syncNotifications()
            guard let reminder = self.reminder(id: parsed.id) else {
                return .remindersList(announcement: ReminderText.alreadyRemoved)
            }
            return .details(reminderID: reminder.id, source: reminder.detailsSource)
        }
    }

    /// Uzgodnienie planu z systemem (`NotificationPlanner`): szeregowo, idempotentnie. Zwraca `false`,
    /// gdy któregoś powiadomienia nie udało się dodać.
    @discardableResult
    public func syncNotifications() async -> Bool {
        let previous = syncTask
        let task = Task { @MainActor [weak self] () -> Bool in
            _ = await previous?.value
            guard let self else { return true }
            return await self.performSync()
        }
        syncTask = task
        return await task.value
    }

    private func performSync() async -> Bool {
        let plan = NotificationPlanner.plan(
            reminders: reminders, settings: settings, now: now(), zone: zone,
            deviceOffset: deviceOffset, options: planOptions
        )
        let pending = await scheduler.pending()
        let changes = NotificationPlanner.changes(plan: plan, pending: pending)
        await scheduler.removePending(changes.remove)
        var succeeded = true
        for notification in changes.add {
            do {
                try await scheduler.add(notification)
            } catch {
                succeeded = false
            }
        }
        lastPlan = plan
        return succeeded
    }
}
