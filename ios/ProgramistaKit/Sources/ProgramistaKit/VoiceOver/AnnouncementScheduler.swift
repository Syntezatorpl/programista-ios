import Foundation

/// Krok 17: kiedy publikować ogłoszenie VoiceOver, żeby nie zginęło (PLAN.md, 6.1,
/// punkt 5; punkty 7, 48 i 100 testu na telefonie).
///
/// Na telefonie ogłoszenia przepadały, gdy padały tuż przed zmianą fokusu VoiceOver:
/// po starcie aplikacji (błąd po 12–23 ms, zanim VoiceOver przeczytał pierwszy element),
/// po wejściu na ekran z danymi z pamięci („Wczytano N dni.” po 0 ms, zanim system i
/// aplikacja przeniosły fokus po przejściu) i po zniknięciu elementu z fokusem.
/// Ogłoszenie z kolejki mowy (`accessibilitySpeechQueueAnnouncement`) czeka na koniec
/// bieżącej mowy, ale zmiana fokusu przerywa je od razu.
///
/// Zasady (aplikacja wykonuje je w `VoiceOverAnnouncer`, gdy VoiceOver działa):
/// - każde ogłoszenie czeka co najmniej `minimumDelay` — widok zdąży w tym czasie
///   zgłosić zaplanowane przeniesienie fokusu (`focusWillMove`);
/// - po starcie aplikacji (`afterLaunch`), po pojawieniu się ekranu (`screenChanged`)
///   i przed zaplanowanym przeniesieniem fokusu (`focusWillMove`) jest okres ciszy:
///   ogłoszenia czekają do jego końca, a potem trafiają do kolejki mowy za tekstem
///   elementu, na którym stanął fokus;
/// - ogłoszenie startu albo postępu, po którym w kolejce czeka już inne ogłoszenie,
///   jest nieaktualne i przepada; to samo ogłoszenie dwa razy w kolejce — raz;
/// - ogłoszenie zakończenia, błędu albo informacji, które VoiceOver zgłosił jako
///   przerwane (`announcementDidFinish` z `wasSuccessful == false`) w ciągu
///   `retryWindow` od publikacji, jest publikowane jeszcze raz (najwyżej `maxRetries`).
///   Ten sam tekst ogłoszony ponownie nie jest pomijany — każde wczytanie zakończone
///   błędem ogłasza „Błąd: …”, także gdy błąd się powtarza.
///
/// Krok 20 (punkty 121 i 122 trzeciego testu na telefonie: po „Ustaw przypomnienie” arkusz
/// się zamyka, VoiceOver przenosi fokus na górę ekranu i przerywa „Ustawiono przypomnienie…”):
/// nakładka (arkusz, okno potwierdzenia) zamykana czynnością, której wynik jest ogłaszany,
/// wstrzymuje ogłoszenia (`holdForOverlay`) do chwili, gdy ekran pod nią przywróci fokus
/// (`releaseOverlay`) — najdłużej `overlayHold`, gdyby nakładka się nie zamknęła (np. błąd
/// zapisu zostawia arkusz otwarty). Czas zamknięcia nakładki nie jest znany z góry, dlatego
/// wstrzymanie zamiast stałego opóźnienia.
@MainActor
public final class AnnouncementScheduler {
    public struct Timing: Hashable, Sendable {
        public var minimumDelay: Duration
        public var afterLaunch: Duration
        public var afterScreenChange: Duration
        /// Cisza po przeniesieniu fokusu (VoiceOver zaczyna czytać element).
        public var afterFocusMove: Duration
        public var retryWindow: Duration
        public var maxRetries: Int
        /// Krok 20: najdłuższe wstrzymanie ogłoszeń przez zamykaną nakładkę (`holdForOverlay`).
        public var overlayHold: Duration

        public init(
            minimumDelay: Duration = .milliseconds(150),
            afterLaunch: Duration = .milliseconds(1500),
            afterScreenChange: Duration = .milliseconds(1000),
            afterFocusMove: Duration = .milliseconds(400),
            retryWindow: Duration = .seconds(4),
            maxRetries: Int = 1,
            overlayHold: Duration = .seconds(3)
        ) {
            self.minimumDelay = minimumDelay
            self.afterLaunch = afterLaunch
            self.afterScreenChange = afterScreenChange
            self.afterFocusMove = afterFocusMove
            self.retryWindow = retryWindow
            self.maxRetries = maxRetries
            self.overlayHold = overlayHold
        }
    }

    /// Ogłoszenie do opublikowania; `attempt` 0 — pierwsza publikacja, 1 — ponowna.
    public struct Delivery: Hashable, Sendable {
        public let announcement: Announcement
        public let attempt: Int
    }

    private struct Entry {
        let announcement: Announcement
        let attempt: Int
        let readyAt: ContinuousClock.Instant
    }

    private struct Posted {
        let announcement: Announcement
        let attempt: Int
        let postedAt: ContinuousClock.Instant
    }

    public let timing: Timing
    private let now: @Sendable () -> ContinuousClock.Instant
    private var quietUntil: ContinuousClock.Instant
    /// Koniec wstrzymania przez nakładkę (`holdForOverlay`); `nil` — bez wstrzymania.
    private var heldUntil: ContinuousClock.Instant?
    private var queue: [Entry] = []
    private var posted: [Posted] = []

    public init(
        timing: Timing = Timing(),
        now: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.timing = timing
        self.now = now
        self.quietUntil = now() + timing.afterLaunch
    }

    /// Ogłoszenia czekające na publikację (diagnostyka i testy).
    public var pending: [Announcement] { queue.map(\.announcement) }

    /// Nowe ogłoszenie trafia do kolejki; publikuje je `due()`.
    public func enqueue(_ announcement: Announcement) {
        if !Self.isTransient(announcement.kind) {
            // Start i postęp, po których przyszło inne ogłoszenie, są już nieaktualne.
            queue.removeAll { Self.isTransient($0.announcement.kind) }
        }
        guard !queue.contains(where: { $0.announcement.text == announcement.text }) else { return }
        queue.append(Entry(announcement: announcement, attempt: 0, readyAt: now() + timing.minimumDelay))
    }

    /// Ekran się pojawił (wejście, powrót, zmiana zakładki): system przenosi fokus VoiceOver.
    public func screenChanged() {
        extendQuiet(by: timing.afterScreenChange)
    }

    /// Aplikacja przeniesie fokus VoiceOver za `delay` (np. `ListFocusModifier` po 450 ms).
    public func focusWillMove(after delay: Duration = .zero) {
        extendQuiet(by: delay + timing.afterFocusMove)
    }

    /// Nakładka (arkusz, okno) zamyka się po czynności, której wynik będzie ogłoszony:
    /// ogłoszenia czekają do `releaseOverlay`, najdłużej `timing.overlayHold`.
    public func holdForOverlay() {
        heldUntil = now() + timing.overlayHold
    }

    /// Nakładka się zamknęła, a aplikacja przeniesie fokus za `delay` (próby `FocusPlanner`):
    /// koniec wstrzymania i cisza jak przy `focusWillMove(after:)`. Bez wstrzymania — sama cisza.
    public func releaseOverlay(focusAfter delay: Duration) {
        heldUntil = nil
        focusWillMove(after: delay)
    }

    /// Czy ogłoszenia są wstrzymane przez nakładkę (diagnostyka i testy).
    public var isHeldForOverlay: Bool {
        guard let heldUntil else { return false }
        return now() < heldUntil
    }

    /// Chwila, w której `due()` może zwrócić ogłoszenia; `nil` — kolejka pusta.
    public var nextDeadline: ContinuousClock.Instant? {
        guard let ready = queue.map(\.readyAt).max() else { return nil }
        return max(ready, quietUntil, heldUntil ?? ready)
    }

    /// Ogłoszenia do opublikowania teraz, w kolejności zgłoszenia. Po okresie ciszy
    /// wychodzą wszystkie naraz (kolejka mowy VoiceOver czyta je po kolei).
    public func due() -> [Delivery] {
        let current = now()
        guard !queue.isEmpty, current >= quietUntil, current >= (heldUntil ?? current),
              queue.allSatisfy({ $0.readyAt <= current })
        else {
            return []
        }
        let ready = queue
        queue = []
        prunePosted(at: current)
        for entry in ready {
            posted.append(Posted(announcement: entry.announcement, attempt: entry.attempt, postedAt: current))
        }
        return ready.map { Delivery(announcement: $0.announcement, attempt: $0.attempt) }
    }

    /// VoiceOver zakończył ogłoszenie o tekście `text`; `success == false` — przerwane.
    /// Zwraca `true`, gdy ogłoszenie wróciło do kolejki (ponowna publikacja).
    @discardableResult
    public func finished(text: String, success: Bool) -> Bool {
        let current = now()
        prunePosted(at: current)
        guard let index = posted.lastIndex(where: { $0.announcement.text == text }) else { return false }
        let entry = posted.remove(at: index)
        guard !success,
              !Self.isTransient(entry.announcement.kind),
              entry.attempt < timing.maxRetries,
              current - entry.postedAt <= timing.retryWindow,
              !queue.contains(where: { $0.announcement.text == text })
        else {
            return false
        }
        queue.append(Entry(announcement: entry.announcement, attempt: entry.attempt + 1, readyAt: current + timing.minimumDelay))
        return true
    }

    private func extendQuiet(by duration: Duration) {
        quietUntil = max(quietUntil, now() + duration)
    }

    private func prunePosted(at current: ContinuousClock.Instant) {
        posted.removeAll { current - $0.postedAt > timing.retryWindow }
    }

    private static func isTransient(_ kind: Announcement.Kind) -> Bool {
        kind == .started || kind == .progress
    }
}
