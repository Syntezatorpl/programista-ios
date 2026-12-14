import Foundation

extension RemindersService {
    // MARK: uzgadnianie z ramówką (sekcja 6.6)

    /// Wczytana lista programów (dowolny ekran) — bez dodatkowych zapytań. Pomija listy, które
    /// nie są pełną ramówką stacji: wycinki transmisji na żywo, wyniki wyszukiwania, archiwum.
    public func ingest(_ items: [ScheduleItem], from listSource: ProgramListModel.Source, showsLiveOnly: Bool) {
        guard !showsLiveOnly, let identity = ListIdentity(listSource) else { return }
        var changed: [Reminder] = []
        var modified = false
        let moment = now()
        // Lista przygotowana raz, przy pierwszym przypomnieniu z tej ramówki.
        var schedule: ReminderReconciler.Schedule?
        for (index, reminder) in reminders.enumerated() {
            let queries = ReminderReconciler.queries(for: reminder)
            guard queries.count == 1, let query = queries.first, ListIdentity(query) == identity else { continue }
            let prepared = schedule ?? ReminderReconciler.Schedule(lists: [items], zone: zone)
            schedule = prepared
            let outcome = ReminderReconciler.reconcile(reminder, in: prepared)
            let updated = ReminderReconciler.applying(outcome, to: reminder, replacementSource: identity.source, now: moment)
            if updated != reminder {
                reminders[index] = updated
                modified = true
                if case .timeChanged = outcome {
                    changed.append(updated)
                }
            }
        }
        guard modified else { return }
        reminders = Self.sorted(reminders)
        revision += 1
        _ = persist()
        announceTimeChanges(changed)
        if !changed.isEmpty {
            Task { await self.syncNotifications() }
        }
    }

    /// Sprawdzenie ramówek: „Odśwież” na ekranie „Przypomnienia” (`userInitiated`, wszystkie
    /// przypomnienia, ogłoszenia startu z opóźnieniem, końca i błędu) albo automatyczne
    /// (tylko zmiany godzin). Zwraca liczbę sprawdzonych przypomnień.
    @discardableResult
    public func checkSchedules(forceRefresh: Bool = false, userInitiated: Bool = true) async -> Int {
        guard !isChecking else { return 0 }
        let moment = now()
        let targets = userInitiated ? reminders : reminders.filter { reminder in
            reminder.startDate.timeIntervalSince(moment) <= Self.automaticHorizon
                && (reminder.check.map { moment.timeIntervalSince($0.date) >= Self.automaticStaleAfter } ?? true)
        }
        guard !targets.isEmpty else {
            if userInitiated {
                context.announce(.finished(ReminderText.checked(0)))
            }
            return 0
        }
        isChecking = true
        var queries: [ReminderReconciler.Query] = []
        for reminder in targets {
            for query in ReminderReconciler.queries(for: reminder) where !queries.contains(query) {
                queries.append(query)
            }
        }
        let announceTask: Task<Void, Never>? = userInitiated
            ? context.scheduleStartAnnouncement(ReminderText.checking) { [weak self] in self?.isChecking == true }
            : nil
        let results = await Self.fetchAll(queries, backend: context.backend, forceRefresh: forceRefresh, limit: queryLimit)
        announceTask?.cancel()
        isChecking = false

        let (checkedCount, changed, firstError) = apply(results, to: targets.map(\.id))
        _ = persist()
        if userInitiated {
            if checkedCount == 0, let firstError {
                context.announce(.failed(AnnouncementTexts.error(firstError.message)))
            } else {
                context.announce(.finished(ReminderText.checked(checkedCount)))
            }
        }
        announceTimeChanges(changed)
        if !changed.isEmpty {
            await syncNotifications()
        }
        return checkedCount
    }

    /// Wyniki zapytań naniesione na przypomnienia (reguły 6.6). Przypomnienie z nieudanym
    /// zapytaniem zostaje bez zmian i bez adnotacji (reguła 5).
    func apply(
        _ results: [ReminderReconciler.Query: Result<[ScheduleItem], BridgeError>], to ids: [UUID]
    ) -> (checked: Int, changed: [Reminder], firstError: BridgeError?) {
        var changed: [Reminder] = []
        var checkedCount = 0
        var firstError: BridgeError?
        let applied = now()
        for id in ids {
            guard let index = reminders.firstIndex(where: { $0.id == id }) else { continue }
            let reminder = reminders[index]
            let reminderQueries = ReminderReconciler.queries(for: reminder)
            var lists: [[ScheduleItem]] = []
            var failed = false
            for query in reminderQueries {
                switch results[query] {
                case .success(let items)?:
                    lists.append(items)
                case .failure(let error)?:
                    failed = true
                    firstError = firstError ?? error
                case nil:
                    failed = true
                }
            }
            guard !failed else { continue }
            checkedCount += 1
            let outcome = ReminderReconciler.reconcile(reminder, lists: lists, zone: zone)
            let updated = ReminderReconciler.applying(outcome, to: reminder, replacementSource: reminderQueries.first?.reminderSource, now: applied)
            reminders[index] = updated
            if case .timeChanged = outcome {
                changed.append(updated)
            }
        }
        reminders = Self.sorted(reminders)
        revision += 1
        return (checkedCount, changed, firstError)
    }

    /// Automatyczne sprawdzenie przy powrocie na pierwszy plan — najwyżej raz na godzinę.
    public func checkSchedulesIfDue() async {
        let moment = now()
        if let lastAutomaticCheck, moment.timeIntervalSince(lastAutomaticCheck) < Self.automaticInterval {
            return
        }
        lastAutomaticCheck = moment
        await checkSchedules(forceRefresh: false, userInitiated: false)
    }

    /// Wynik wyszukiwania: dzień emisji ustalany z ramówki stacji (sekcja 6.4) — pozycja
    /// odszukana po tytule i godzinie. Bez odpowiedzi albo bez pozycji kandydat zostaje
    /// niesprawdzony (przypomnienie dostanie adnotację „nie sprawdzono w ramówce”).
    public func verified(_ candidate: ReminderCandidate) async -> ReminderCandidate {
        guard !candidate.isVerified, case .schedule(let item) = candidate.program,
              let key = candidate.stationKey, let start = item.start
        else {
            return candidate
        }
        do {
            let result = try await context.backend.schedule(
                kind: key.kind, source: key.station(name: candidate.stationName), day: item.day, forceRefresh: false
            )
            let days = BroadcastDayResolver.calendarDays(for: result.items)
            let title = ReminderNormalization.title(item.title)
            guard let index = result.items.indices.first(where: {
                result.items[$0].start == start && ReminderNormalization.title(result.items[$0].title) == title
            }) else {
                return candidate
            }
            var verified = candidate
            verified.broadcastDay = days[index]
            let startDate = zone.date(day: days[index], time: start)
            verified.startDate = startDate
            verified.endDate = ReminderCandidates.endDate(start: startDate, day: days[index], startTime: start, end: item.end, zone: zone)
            verified.isVerified = true
            return verified
        } catch {
            return candidate
        }
    }

    nonisolated static func fetchAll(
        _ queries: [ReminderReconciler.Query], backend: any Backend, forceRefresh: Bool, limit: Int
    ) async -> [ReminderReconciler.Query: Result<[ScheduleItem], BridgeError>] {
        var results: [ReminderReconciler.Query: Result<[ScheduleItem], BridgeError>] = [:]
        await withTaskGroup(of: (ReminderReconciler.Query, Result<[ScheduleItem], BridgeError>).self) { group in
            var iterator = queries.makeIterator()
            var running = 0
            while running < max(1, limit), let query = iterator.next() {
                group.addTask { (query, await RemindersService.fetch(query, backend: backend, forceRefresh: forceRefresh)) }
                running += 1
            }
            while let finished = await group.next() {
                results[finished.0] = finished.1
                if let next = iterator.next() {
                    group.addTask { (next, await RemindersService.fetch(next, backend: backend, forceRefresh: forceRefresh)) }
                }
            }
        }
        return results
    }

    nonisolated static func fetch(
        _ query: ReminderReconciler.Query, backend: any Backend, forceRefresh: Bool
    ) async -> Result<[ScheduleItem], BridgeError> {
        do {
            switch query {
            case .schedule(let kind, let station, let day):
                return .success(try await backend.schedule(kind: kind, source: station, day: day, forceRefresh: forceRefresh).items)
            case .category(let categoryId, let station, let day):
                return .success(try await backend.categorySchedule(
                    categoryId: categoryId, source: station, day: day, liveOnly: false, forceRefresh: forceRefresh
                ).items)
            }
        } catch {
            return .failure(BridgeError.wrapping(error))
        }
    }
}
