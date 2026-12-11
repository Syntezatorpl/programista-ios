import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 17: kiedy aplikacja publikuje ogłoszenia VoiceOver (punkty 7, 48 i 100 testu na
/// telefonie — ogłoszenia ginęły po starcie, po wejściu na ekran z danymi z pamięci
/// i po „Spróbuj ponownie”).
@MainActor
@Suite("Harmonogram ogłoszeń")
struct AnnouncementSchedulerTests {
    static let error = Announcement.failed("Błąd: Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.")
    static let days = Announcement.finished("Wczytano 7 dni.")

    private func texts(_ deliveries: [AnnouncementScheduler.Delivery]) -> [String] {
        deliveries.map(\.announcement.text)
    }

    @Test func waitsAfterLaunchThenPublishesInOrder() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.milliseconds(20))
        scheduler.enqueue(Self.error)
        #expect(scheduler.due().isEmpty, "zaraz po starcie VoiceOver czyta pierwszy element")
        #expect(scheduler.nextDeadline == clock.now() + .milliseconds(1480))
        clock.advance(.milliseconds(1480))
        #expect(texts(scheduler.due()) == [Self.error.text])
        #expect(scheduler.due().isEmpty, "każde ogłoszenie raz")
    }

    @Test func minimumDelayLetsViewAnnounceFocusMove() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        scheduler.enqueue(Self.days)
        // Widok zgłasza przeniesienie fokusu na wiersz za 450 ms, zanim ogłoszenie wyjdzie.
        clock.advance(.milliseconds(10))
        scheduler.focusWillMove(after: .milliseconds(450))
        clock.advance(.milliseconds(200))
        #expect(scheduler.due().isEmpty, "ogłoszenie czeka, aż VoiceOver zacznie czytać wiersz")
        clock.advance(.milliseconds(650))
        #expect(texts(scheduler.due()) == [Self.days.text])
    }

    @Test func screenChangeDefersCachedResult() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        scheduler.screenChanged()
        scheduler.enqueue(Self.days)
        clock.advance(.milliseconds(999))
        #expect(scheduler.due().isEmpty, "po przejściu system przenosi fokus VoiceOver")
        clock.advance(.milliseconds(1))
        #expect(texts(scheduler.due()) == [Self.days.text])
    }

    @Test func noWaitWhenNothingHappens() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        scheduler.enqueue(.finished("Dodano do ulubionych: TVP 1"))
        clock.advance(.milliseconds(150))
        #expect(texts(scheduler.due()) == ["Dodano do ulubionych: TVP 1"])
    }

    @Test func staleStartAndDuplicatesAreDropped() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        scheduler.enqueue(.started("Ładowanie listy dni…"))
        scheduler.enqueue(.progress("Analizowanie udogodnień: 25 procent."))
        scheduler.enqueue(Self.days)
        scheduler.enqueue(Self.days)
        #expect(scheduler.pending.map(\.text) == [Self.days.text])
        scheduler.enqueue(.started("Pobieranie programów…"))
        #expect(scheduler.pending.map(\.text) == [Self.days.text, "Pobieranie programów…"])
    }

    @Test func interruptedResultIsRepeatedOnce() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        scheduler.enqueue(Self.error)
        clock.advance(.milliseconds(150))
        #expect(scheduler.due().map(\.attempt) == [0])
        clock.advance(.milliseconds(300))
        #expect(scheduler.finished(text: Self.error.text, success: false), "przerwane przez zmianę fokusu")
        clock.advance(.milliseconds(150))
        let again = scheduler.due()
        #expect(texts(again) == [Self.error.text])
        #expect(again.map(\.attempt) == [1])
        #expect(!scheduler.finished(text: Self.error.text, success: false), "najwyżej jedna powtórka")
        #expect(scheduler.due().isEmpty)
    }

    @Test func sameErrorAgainIsNotSuppressed() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        scheduler.enqueue(Self.error)
        clock.advance(.milliseconds(150))
        #expect(texts(scheduler.due()) == [Self.error.text])
        #expect(!scheduler.finished(text: Self.error.text, success: true))
        // „Spróbuj ponownie” kończy się tym samym błędem — ogłoszenie jeszcze raz.
        scheduler.enqueue(Self.error)
        clock.advance(.milliseconds(150))
        #expect(texts(scheduler.due()) == [Self.error.text])
    }

    @Test func noRetryForStartLateResultsOrUnknownTexts() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        scheduler.enqueue(.started("Ładowanie listy kanałów…"))
        clock.advance(.milliseconds(150))
        _ = scheduler.due()
        #expect(!scheduler.finished(text: "Ładowanie listy kanałów…", success: false), "start może przepaść")
        #expect(!scheduler.finished(text: "Coś innego", success: false))

        scheduler.enqueue(Self.days)
        clock.advance(.milliseconds(150))
        _ = scheduler.due()
        clock.advance(.seconds(5))
        #expect(!scheduler.finished(text: Self.days.text, success: false), "po kilku sekundach użytkownik robi już co innego")
    }
}
