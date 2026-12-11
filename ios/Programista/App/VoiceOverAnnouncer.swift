import ProgramistaKit
import UIKit

/// Publikuje ogłoszenia z ProgramistaKit przez VoiceOver (PLAN.md, 6.1, punkt 5):
/// w kolejce (nie przerywa bieżącej mowy) i bez przenoszenia fokusu, z priorytetem
/// z `Announcement.priority` (start i postęp — niski, błąd — wysoki).
///
/// Krok 17: kiedy VoiceOver działa, chwilę publikacji wybiera `AnnouncementScheduler`
/// z pakietu — ogłoszenie czeka na koniec okresu ciszy po starcie aplikacji, po
/// pojawieniu się ekranu (`screenChanged`, woła je `screenToolbar`) i przed przeniesieniem
/// fokusu przez aplikację (`focusWillMove`, `ListFocusModifier` i formularz zgłoszenia),
/// a ogłoszenie przerwane zmianą fokusu (`announcementDidFinishNotification`
/// z `wasSuccessful == false`) wraca raz do kolejki. Bez VoiceOver ogłoszenia idą od razu,
/// jak przed krokiem 17 (testy interfejsu na symulatorze).
@MainActor
final class VoiceOverAnnouncer: Announcer {
    /// Ostatnie ogłoszenia (diagnostyka).
    private(set) var recent: [Announcement] = []
    /// Ogłoszenia do transkryptu testu interfejsu (od poprzedniego zapisu).
    private var transcriptLog: [Announcement] = []
    private let scheduler = AnnouncementScheduler()
    private var flushTask: Task<Void, Never>?
    private var finishObserver: NSObjectProtocol?

    init() {
        finishObserver = NotificationCenter.default.addObserver(
            forName: UIAccessibility.announcementDidFinishNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let text = notification.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String
            let success = (notification.userInfo?[UIAccessibility.announcementWasSuccessfulUserInfoKey] as? NSNumber)?.boolValue ?? true
            MainActor.assumeIsolated {
                self?.announcementFinished(text: text, success: success)
            }
        }
    }

    func announce(_ announcement: Announcement) {
        recent.append(announcement)
        if recent.count > 20 {
            recent.removeFirst(recent.count - 20)
        }
        // Transkrypt zapisuje ogłoszenie od razu, niezależnie od chwili publikacji.
        transcriptLog.append(announcement)
        if transcriptLog.count > 50 {
            transcriptLog.removeFirst(transcriptLog.count - 50)
        }
        guard UIAccessibility.isVoiceOverRunning else {
            post(announcement)
            return
        }
        scheduler.enqueue(announcement)
        scheduleFlush()
    }

    /// Ekran się pojawił (wejście, powrót, zmiana zakładki): VoiceOver przenosi fokus.
    func screenChanged() {
        scheduler.screenChanged()
        rescheduleFlush()
    }

    /// Aplikacja przeniesie fokus VoiceOver za `delay`.
    func focusWillMove(after delay: Duration = .zero) {
        scheduler.focusWillMove(after: delay)
        rescheduleFlush()
    }

    /// Krok 20: nakładka (arkusz, okno potwierdzenia) zamknie się po czynności, której wynik
    /// zaraz będzie ogłoszony — ogłoszenia czekają do `releaseOverlay` (najdłużej 3 s).
    func holdForOverlay() {
        scheduler.holdForOverlay()
        rescheduleFlush()
    }

    /// Krok 20: nakładka się zamknęła; ekran przywróci fokus za `delay`.
    func releaseOverlay(focusAfter delay: Duration) {
        scheduler.releaseOverlay(focusAfter: delay)
        rescheduleFlush()
    }

    /// Ogłoszenia zakończenia, błędu i informacji od poprzedniego wywołania. Ogłoszenia
    /// startu i postępu zależą od czasu odpowiedzi, więc transkrypt ich nie zawiera.
    func takeTranscriptAnnouncements() -> [String] {
        let kinds: [Announcement.Kind] = [.finished, .failed, .info]
        let texts = transcriptLog.filter { kinds.contains($0.kind) }.map(\.text)
        transcriptLog = []
        return texts
    }

    // MARK: - Publikacja

    private func scheduleFlush() {
        guard flushTask == nil, let deadline = scheduler.nextDeadline else { return }
        flushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard let self, !Task.isCancelled else { return }
            self.flushTask = nil
            self.flush()
        }
    }

    /// Okres ciszy się wydłużył: czekanie od nowa do nowego terminu.
    private func rescheduleFlush() {
        flushTask?.cancel()
        flushTask = nil
        scheduleFlush()
    }

    private func flush() {
        for delivery in scheduler.due() {
            post(delivery.announcement)
        }
        scheduleFlush()
    }

    private func announcementFinished(text: String?, success: Bool) {
        guard let text, scheduler.finished(text: text, success: success) else { return }
        scheduleFlush()
    }

    private func post(_ announcement: Announcement) {
        let priority: UIAccessibilityPriority
        switch announcement.priority {
        case .low: priority = .low
        case .normal: priority = .default
        case .high: priority = .high
        }
        let text = NSAttributedString(
            string: announcement.text,
            attributes: [
                .accessibilitySpeechQueueAnnouncement: true,
                .accessibilitySpeechAnnouncementPriority: priority,
            ]
        )
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}
