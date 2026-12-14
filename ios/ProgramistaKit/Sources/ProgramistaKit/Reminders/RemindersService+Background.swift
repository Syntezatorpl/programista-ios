import Foundation

extension RemindersService {
    // MARK: sprawdzanie w tle (decyzja 13, sekcja 6.6)

    /// Żądanie następnego uruchomienia w tle albo `nil` (nic do sprawdzania).
    public func backgroundRefreshRequest() -> BackgroundRefreshRequest? {
        BackgroundRefreshPlanner.nextEarliestBegin(reminders: reminders, now: now(), options: backgroundOptions)
            .map { BackgroundRefreshRequest(earliestBeginDate: $0) }
    }

    /// Zgłasza albo anuluje żądanie w systemie. Wołać przy przejściu aplikacji w tło, po zmianie
    /// przypomnień i po każdym uruchomieniu w tle (robi to `performBackgroundRefresh`).
    @discardableResult
    public func scheduleBackgroundRefresh() async -> BackgroundRefreshRequest? {
        guard let backgroundScheduler else { return nil }
        guard let request = backgroundRefreshRequest() else {
            await backgroundScheduler.cancel(identifier: BackgroundRefreshIdentifiers.task)
            return nil
        }
        do {
            try await backgroundScheduler.submit(request)
            return request
        } catch {
            return nil
        }
    }

    /// Jedno uruchomienie w tle (obsługa `BGAppRefreshTask` w 16b): plan od najbliższej emisji,
    /// zapytania partiami po `concurrentQueries` do `deadline` albo anulowania zadania (system
    /// kończy czas — `expirationHandler`), uzgodnienie bez ogłoszeń, nowy plan powiadomień,
    /// zapis stanu i zgłoszenie następnego żądania. Wymaga uruchomionego mostu.
    public func performBackgroundRefresh(deadline: Date? = nil) async -> BackgroundRefreshResult {
        let started = now()
        let limit = deadline ?? started.addingTimeInterval(backgroundOptions.timeBudget)
        removeExpired()
        backgroundState.lastStarted = started
        let plan = BackgroundRefreshPlanner.plan(reminders: reminders, now: started, options: backgroundOptions)
        var results: [ReminderReconciler.Query: Result<[ScheduleItem], BridgeError>] = [:]
        var remaining = plan.queries[...]
        var interrupted = false
        while !remaining.isEmpty {
            if Task.isCancelled || now() >= limit {
                interrupted = true
                break
            }
            let batch = Array(remaining.prefix(backgroundOptions.concurrentQueries))
            remaining = remaining.dropFirst(batch.count)
            let fetched = await Self.fetchAll(batch, backend: context.backend, forceRefresh: false, limit: batch.count)
            results.merge(fetched) { $1 }
        }
        if Task.isCancelled, !remaining.isEmpty {
            interrupted = true
        }
        let completedIDs = plan.reminderIDs.filter { id in
            guard let reminder = self.reminder(id: id) else { return false }
            return ReminderReconciler.queries(for: reminder).allSatisfy { results[$0] != nil }
        }
        let (checked, changed, _) = apply(results, to: completedIDs)
        let failed = results.values.filter { if case .failure = $0 { return true } else { return false } }.count
        backgroundState = BackgroundRefreshState(
            lastStarted: started, lastFinished: now(), checked: checked, failedQueries: failed,
            changed: changed.count, interrupted: interrupted
        )
        revision += 1
        _ = persist()
        if !changed.isEmpty {
            await syncNotifications()
        }
        let next = await scheduleBackgroundRefresh()
        return BackgroundRefreshResult(checked: checked, failedQueries: failed, changed: changed.count, interrupted: interrupted, nextRequest: next)
    }

    /// Stan sprawdzania ramówki w tle do pokazania na ekranie „Ustawienia powiadomień”:
    /// ostatnie uruchomienie (z pliku przypomnień) albo „jeszcze nie”, a gdy system nie pozwala
    /// na odświeżanie w tle (`backgroundRefreshStatus` inne niż „dostępne”) — najpierw to.
    public func backgroundStatusText(refreshAvailable: Bool) -> String {
        var parts: [String] = []
        if !refreshAvailable {
            parts.append(ReminderText.backgroundUnavailable)
        }
        if let moment = backgroundState.lastFinished ?? backgroundState.lastStarted {
            let local = zone.local(moment)
            let when = "\(DayLabels.inlineLabel(for: local.day, today: zone.day(of: now()))), \(local.time.text)"
            parts.append(ReminderText.backgroundLastRun(
                when: when, checked: backgroundState.checked, changed: backgroundState.changed,
                failedQueries: backgroundState.failedQueries, interrupted: backgroundState.interrupted
            ))
        } else if refreshAvailable {
            parts.append(ReminderText.backgroundNever)
        }
        return parts.joined(separator: " ")
    }
}
