import Foundation

/// Krok 16a: uzgadnianie przypomnienia z odświeżoną ramówką (`docs/ios/powiadomienia.md`,
/// sekcja 6.6) — czysta funkcja. Reguły w kolejności:
/// 1. ten sam tytuł znormalizowany i ta sama chwila — bez zmian;
/// 2. ten sam tytuł, inna chwila w oknie ±3 godzin — zmiana godziny (przy kilku kandydatach
///    najbliższy pierwotnej chwili);
/// 3. ta sama chwila, inny tytuł — adnotacja „w ramówce jest teraz: <tytuł>”;
/// 4. brak programu — adnotacja „nie ma w aktualnej ramówce”;
/// 5. błąd zapytania — bez zmian i bez adnotacji (obsługuje usługa).
/// Przypomnienia nigdy nie są usuwane automatycznie przed emisją.
public enum ReminderReconciler {
    public static let window: TimeInterval = 3 * 3600

    public enum Outcome: Hashable, Sendable {
        case matches
        /// Nowa pozycja, jej dzień ramówki, dzień emisji i chwila.
        case timeChanged(item: ScheduleItem, broadcastDay: CalendarDay, startDate: Date)
        case otherTitle(String)
        case missing
    }

    /// Zapytanie mostu, które daje ramówkę do uzgodnienia.
    public enum Query: Hashable, Sendable {
        /// `get_schedule` rodzaju (bez `favorites` — Ulubione uzgadnia się z ramówką stacji).
        case schedule(kind: ScheduleKind, station: Station, day: CalendarDay)
        /// `category_schedule` bez filtra na żywo (pełna ramówka stacji kategorii).
        case category(categoryId: String, station: Station, day: CalendarDay)

        public var day: CalendarDay {
            switch self {
            case .schedule(_, _, let day), .category(_, _, let day): return day
            }
        }

        /// Źródło przypomnienia, gdy pozycja zostanie zastąpiona pozycją z tej ramówki.
        public var reminderSource: ReminderSource {
            switch self {
            case .schedule(let kind, _, _): return .schedule(kind: kind)
            case .category(let categoryId, _, _): return .category(categoryId: categoryId)
            }
        }
    }

    /// Zapytania dla przypomnienia: ramówka stacji z klucza i dnia ramówki. Dla „Teraz w TV”
    /// przy programie przed 6:00 także ramówka poprzedniego dnia (strona Telemana sięga za północ).
    public static func queries(for reminder: Reminder) -> [Query] {
        let station = reminder.stationKey.station(name: reminder.stationName)
        let kind = reminder.stationKey.kind
        switch reminder.source {
        case .category(let categoryId):
            return [.category(categoryId: categoryId, station: station, day: reminder.day)]
        case .nowTv:
            var result: [Query] = [.schedule(kind: kind, station: station, day: reminder.day)]
            if reminder.start.hour < 6 {
                result.append(.schedule(kind: kind, station: station, day: reminder.day.adding(days: -1)))
            }
            return result
        case .schedule, .search:
            return [.schedule(kind: kind, station: station, day: reminder.day)]
        }
    }

    /// Ramówki przygotowane do uzgadniania: dzień emisji, chwila i znormalizowany tytuł każdej
    /// pozycji — liczone raz dla wszystkich przypomnień z tych samych list.
    struct Schedule {
        struct Entry {
            let item: ScheduleItem
            let broadcastDay: CalendarDay
            let date: Date
            let title: String
        }

        let entries: [Entry]

        /// Każda lista w kolejności dostawcy — reguła dnia emisji liczy się w obrębie jednej listy.
        init(lists: [[ScheduleItem]], zone: PolishTimeZone) {
            var entries: [Entry] = []
            for items in lists {
                let days = BroadcastDayResolver.calendarDays(for: items)
                for (item, day) in zip(items, days) {
                    guard let start = item.start else { continue }
                    entries.append(Entry(
                        item: item, broadcastDay: day, date: zone.date(day: day, time: start),
                        title: ReminderNormalization.title(item.title)
                    ))
                }
            }
            self.entries = entries
        }
    }

    /// Uzgodnienie z ramówkami (każda w kolejności dostawcy — reguła dnia emisji liczy się
    /// w obrębie jednej listy).
    public static func reconcile(_ reminder: Reminder, lists: [[ScheduleItem]], zone: PolishTimeZone = .standard) -> Outcome {
        reconcile(reminder, in: Schedule(lists: lists, zone: zone))
    }

    static func reconcile(_ reminder: Reminder, in schedule: Schedule) -> Outcome {
        let entries = schedule.entries
        let title = ReminderNormalization.title(reminder.title)
        let sameTitle = entries.filter { $0.title == title }
        if sameTitle.contains(where: { $0.date == reminder.startDate }) {
            return .matches
        }
        let moved = sameTitle
            .filter { abs($0.date.timeIntervalSince(reminder.startDate)) <= window }
            .min { abs($0.date.timeIntervalSince(reminder.startDate)) < abs($1.date.timeIntervalSince(reminder.startDate)) }
        if let moved {
            return .timeChanged(item: moved.item, broadcastDay: moved.broadcastDay, startDate: moved.date)
        }
        if let other = entries.first(where: { $0.date == reminder.startDate }) {
            return .otherTitle(VoiceOverLabels.displayTitle(other.item.title))
        }
        return .missing
    }

    /// Przypomnienie po uzgodnieniu. Adnotacja „godzina zmieniona z …” zostaje przy kolejnych
    /// zgodnych uzgodnieniach (zmiana była, nawet jeśli później ramówka jej nie zmienia).
    /// `replacementSource` — źródło pozycji z ramówki, z której pochodzi wynik (po zmianie godziny
    /// pozycja przypomnienia jest zastępowana pozycją z tej ramówki).
    public static func applying(_ outcome: Outcome, to reminder: Reminder, replacementSource: ReminderSource?, now: Date) -> Reminder {
        var updated = reminder
        switch outcome {
        case .matches:
            if case .timeChanged(let from)? = reminder.check?.result {
                updated.check = ReminderCheck(date: now, result: .timeChanged(from: from))
            } else {
                updated.check = ReminderCheck(date: now, result: .matches)
            }
        case .timeChanged(let item, _, let startDate):
            let original: ClockTime
            if case .timeChanged(let from)? = reminder.check?.result {
                original = from
            } else {
                original = reminder.start
            }
            if let start = item.start {
                updated.start = start
            }
            updated.day = item.day
            updated.startDate = startDate
            updated.program = .schedule(item)
            if let replacementSource {
                updated.source = replacementSource
            }
            // Powrót do pierwotnej godziny — bez adnotacji.
            updated.check = ReminderCheck(date: now, result: updated.start == original ? .matches : .timeChanged(from: original))
        case .otherTitle(let title):
            updated.check = ReminderCheck(date: now, result: .otherTitle(title))
        case .missing:
            updated.check = ReminderCheck(date: now, result: .missing)
        }
        return updated
    }
}

/// Tożsamość pełnej ramówki stacji: rodzaj stacji, dostawca, stacja i dzień ramówki. Lista
/// z ekranu i zapytanie uzgadniania z tą samą tożsamością dają tę samą ramówkę.
struct ListIdentity: Hashable {
    let kind: ScheduleKind
    let providerId: String
    let sourceId: String
    let day: CalendarDay
    /// Źródło przypomnienia po zastąpieniu pozycji pozycją z tej listy.
    let source: ReminderSource

    static func == (lhs: ListIdentity, rhs: ListIdentity) -> Bool {
        (lhs.kind, lhs.providerId, lhs.sourceId, lhs.day) == (rhs.kind, rhs.providerId, rhs.sourceId, rhs.day)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(providerId)
        hasher.combine(sourceId)
        hasher.combine(day)
    }

    init?(_ listSource: ProgramListModel.Source) {
        switch listSource {
        case .schedule(let kind, let station, let day):
            if kind == .favorites {
                guard let favorite = station.favorite else { return nil }
                self.kind = ScheduleKind(rawValue: favorite.kind.rawValue)
                self.providerId = favorite.providerId
                self.sourceId = favorite.sourceId
                // Pozycje Ulubionych mają dostawcę `favorites` — szczegóły tylko przez ten rodzaj.
                self.source = .schedule(kind: .favorites)
            } else {
                self.kind = kind
                self.providerId = station.providerId
                self.sourceId = station.sourceId
                self.source = .schedule(kind: kind)
            }
            self.day = day
        case .category(let categoryId, let station, let day, let liveOnly):
            guard !liveOnly else { return nil }
            self.kind = .tv
            self.providerId = station.providerId
            self.sourceId = station.sourceId
            self.day = day
            self.source = .category(categoryId: categoryId)
        case .search, .archive:
            return nil
        }
    }

    init(_ query: ReminderReconciler.Query) {
        switch query {
        case .schedule(let kind, let station, let day):
            self.kind = kind
            self.providerId = station.providerId
            self.sourceId = station.sourceId
            self.day = day
        case .category(_, let station, let day):
            self.kind = .tv
            self.providerId = station.providerId
            self.sourceId = station.sourceId
            self.day = day
        }
        self.source = query.reminderSource
    }
}
