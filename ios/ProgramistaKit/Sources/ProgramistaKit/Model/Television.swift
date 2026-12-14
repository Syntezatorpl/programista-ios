import Foundation

/// Pozycja „Teraz w TV” (`NowTvItem` rdzenia). Swift odsyła ją bez zmian do
/// `now_tv_details`, więc puste pola są zapisywane jako `null`.
public struct NowTvItem: Hashable, Sendable, Codable {
    /// Zawsze `teleman`.
    public var providerId: String
    /// Stacja Teleman — można ją przekazać do `favorite_add` z rodzajem `tv`.
    public var source: Station
    public var start: ClockTime?
    /// Może być po północy, np. `01:15`.
    public var end: ClockTime?
    public var title: String
    public var subtitle: String?
    public var detailsRef: String?
    /// Emitowany teraz.
    public var isCurrent: Bool
    /// Kolumna „Status”: „Teraz” albo „Za chwilę”.
    public var status: String
    /// Tekst panelu szczegółów przed pobraniem opisu (`format_now_tv_item`).
    public var summary: String

    public init(
        providerId: String = "teleman", source: Station, start: ClockTime?, end: ClockTime?,
        title: String, subtitle: String? = nil, detailsRef: String? = nil,
        isCurrent: Bool, status: String, summary: String
    ) {
        self.providerId = providerId
        self.source = source
        self.start = start
        self.end = end
        self.title = title
        self.subtitle = subtitle
        self.detailsRef = detailsRef
        self.isCurrent = isCurrent
        self.status = status
        self.summary = summary
    }

    enum CodingKeys: String, CodingKey {
        case providerId = "provider_id"
        case source, start, end, title, subtitle
        case detailsRef = "details_ref"
        case isCurrent = "is_current"
        case status, summary
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(providerId, forKey: .providerId)
        try container.encode(source, forKey: .source)
        try container.encodeNullable(start, forKey: .start)
        try container.encodeNullable(end, forKey: .end)
        try container.encode(title, forKey: .title)
        try container.encodeNullable(subtitle, forKey: .subtitle)
        try container.encodeNullable(detailsRef, forKey: .detailsRef)
        try container.encode(isCurrent, forKey: .isCurrent)
        try container.encode(status, forKey: .status)
        try container.encode(summary, forKey: .summary)
    }
}

/// Wynik `now_tv`.
public struct NowTvResult: Hashable, Sendable, Codable {
    public var count: Int
    public var currentCount: Int
    public var upcomingCount: Int
    /// „Załadowano programy: N. Emitowane teraz: M.”
    public var statusText: String
    /// „Teleman.pl nie zwrócił żadnych programów.” przy pustej liście.
    public var emptyMessage: String?
    public var items: [NowTvItem]

    public init(items: [NowTvItem], statusText: String, emptyMessage: String? = nil) {
        let current = items.filter(\.isCurrent).count
        self.count = items.count
        self.currentCount = current
        self.upcomingCount = items.count - current
        self.statusText = statusText
        self.emptyMessage = emptyMessage
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case count
        case currentCount = "current_count"
        case upcomingCount = "upcoming_count"
        case statusText = "status_text"
        case emptyMessage = "empty_message"
        case items
    }
}

/// Wynik `now_tv_details`.
public struct NowTvDetails: Hashable, Sendable, Codable {
    public var summary: String
    /// Opis albo brak (pusty albo równy tytułowi lub podtytułowi).
    public var details: String?
    /// Tekst panelu: skrót, a z opisem skrót, pusty wiersz i opis.
    public var text: String
    /// Czy most pytał serwis.
    public var fetched: Bool

    public init(summary: String, details: String?, text: String, fetched: Bool) {
        self.summary = summary
        self.details = details
        self.text = text
        self.fetched = fetched
    }
}

/// Kategoria stacji Teleman (`TvCategory` rdzenia).
public struct TvCategory: Hashable, Sendable, Codable, Identifiable {
    /// Np. `popularne`; kategoria „Sportowe” ma zawsze `sport`.
    public var id: String
    public var name: String
    public var count: Int
    /// Czy jest przełącznik „Pokaż tylko programy na żywo” (tylko `sport`).
    public var liveFilter: Bool
    public var sources: [Station]

    public init(id: String, name: String, liveFilter: Bool = false, sources: [Station]) {
        self.id = id
        self.name = name
        self.count = sources.count
        self.liveFilter = liveFilter
        self.sources = sources
    }

    enum CodingKeys: String, CodingKey {
        case id, name, count
        case liveFilter = "live_filter"
        case sources
    }
}

/// Wynik `tv_categories`.
public struct TvCategories: Hashable, Sendable, Codable {
    public var today: CalendarDay
    public var count: Int
    public var emptyMessage: String?
    /// Dni wszystkich stacji kategorii (poza kategorią `sport` z filtrem na żywo).
    public var days: [CalendarDay]
    /// Krok 28 (wersja 6): minione dni Teleman.pl (przycisk „Pokaż wcześniejsze dni” na dniach
    /// stacji kategorii; aplikacja dokłada je sama). Brak w odpowiedziach sprzed kroku 28.
    public var earlierDays: [CalendarDay]?
    public var categories: [TvCategory]

    public init(
        today: CalendarDay, days: [CalendarDay], categories: [TvCategory], emptyMessage: String? = nil,
        earlierDays: [CalendarDay]? = nil
    ) {
        self.today = today
        self.count = categories.count
        self.emptyMessage = emptyMessage
        self.days = days
        self.earlierDays = earlierDays
        self.categories = categories
    }

    enum CodingKeys: String, CodingKey {
        case today, count
        case emptyMessage = "empty_message"
        case days
        case earlierDays = "earlier_days"
        case categories
    }
}

/// Wynik `live_sport`: transmisje sportowe na żywo.
public struct LiveSport: Hashable, Sendable, Codable {
    public var today: CalendarDay
    public var count: Int
    /// „Pobrano transmisje na żywo: N.”
    public var statusText: String
    public var emptyMessage: String?
    /// Stacje z transmisjami, każda z `days` — zastępują stacje kategorii `sport`.
    public var sources: [Station]
    public var items: [ScheduleItem]

    public init(today: CalendarDay, sources: [Station], items: [ScheduleItem], statusText: String, emptyMessage: String? = nil) {
        self.today = today
        self.count = items.count
        self.statusText = statusText
        self.emptyMessage = emptyMessage
        self.sources = sources
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case today, count
        case statusText = "status_text"
        case emptyMessage = "empty_message"
        case sources, items
    }
}

/// Wynik `category_schedule`.
public struct CategorySchedule: Hashable, Sendable, Codable {
    public var categoryId: String
    /// Czy filtr na żywo faktycznie zadziałał.
    public var liveOnly: Bool
    public var source: Station
    public var day: CalendarDay
    public var count: Int
    public var items: [ScheduleItem]
    /// „Brak transmisji na żywo dla wybranego kanału i dnia.” przy pustym wycinku.
    public var emptyMessage: String?
    /// Krok 20: jak w `ScheduleResult` (wcześniejsze programy dzisiejszej ramówki).
    public var canLoadEarlier: Bool?
    public var fullDay: Bool?
    public var earlierCount: Int?

    public init(
        categoryId: String, liveOnly: Bool, source: Station, day: CalendarDay, items: [ScheduleItem],
        emptyMessage: String? = nil, canLoadEarlier: Bool? = nil, fullDay: Bool? = nil, earlierCount: Int? = nil
    ) {
        self.categoryId = categoryId
        self.liveOnly = liveOnly
        self.source = source
        self.day = day
        self.count = items.count
        self.items = items
        self.emptyMessage = emptyMessage
        self.canLoadEarlier = canLoadEarlier
        self.fullDay = fullDay
        self.earlierCount = earlierCount
    }

    enum CodingKeys: String, CodingKey {
        case categoryId = "category_id"
        case liveOnly = "live_only"
        case source, day, count, items
        case emptyMessage = "empty_message"
        case canLoadEarlier = "can_load_earlier"
        case fullDay = "full_day"
        case earlierCount = "earlier_count"
    }
}

/// Stan zadania analizy udogodnień (`a11y_index_start`, `_status`, `_cancel`).
public struct A11yJobStatus: Hashable, Sendable, Codable {
    /// Brak przy `state` = `none`.
    public var jobId: String?
    public var kind: String?
    public var state: A11yJobState
    public var phase: A11yJobPhase?
    public var done: Int?
    /// Znane od fazy `warm_up`.
    public var total: Int?
    /// 0–100; 100 tylko w stanie `done`.
    public var percent: Int?
    public var cancelRequested: Bool?
    /// „Analizowanie udogodnień…”, „Gotowe.”, „Przerwano analizowanie udogodnień.” albo błąd.
    public var message: String
    public var elapsedMs: Double?
    public var error: BridgeErrorPayload?
    public var result: A11yIndexSummary?
    /// Czy to bieżące zadanie analizy.
    public var current: Bool
    /// Czy indeks z tego zadania jest gotowy do list.
    public var ready: Bool
    public var filters: AccessibilityFilters

    public init(
        jobId: String?, state: A11yJobState, phase: A11yJobPhase? = nil,
        done: Int? = nil, total: Int? = nil, percent: Int? = nil, cancelRequested: Bool? = nil,
        message: String, elapsedMs: Double? = nil, error: BridgeErrorPayload? = nil,
        result: A11yIndexSummary? = nil, current: Bool = true, ready: Bool = false,
        filters: AccessibilityFilters = AccessibilityFilters(features: AccessibilityFeature.all)
    ) {
        self.jobId = jobId
        self.kind = jobId == nil ? nil : "a11y_index"
        self.state = state
        self.phase = phase
        self.done = done
        self.total = total
        self.percent = percent
        self.cancelRequested = cancelRequested
        self.message = message
        self.elapsedMs = elapsedMs
        self.error = error
        self.result = result
        self.current = current
        self.ready = ready
        self.filters = filters
    }

    enum CodingKeys: String, CodingKey {
        case jobId = "job_id"
        case kind, state, phase, done, total, percent
        case cancelRequested = "cancel_requested"
        case message
        case elapsedMs = "elapsed_ms"
        case error, result, current, ready, filters
    }
}
