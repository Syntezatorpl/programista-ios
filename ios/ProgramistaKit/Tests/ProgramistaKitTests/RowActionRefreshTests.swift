import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 22 — piąty test na telefonie (2026-12-10, `ios-cm-32`): po czynności z pokrętła
/// „Czynności” wiersz ma od razu podawać nowe czynności („Usuń z ulubionych”, „Usuń
/// przypomnienie”), a ogłoszenie wyniku ma wybrzmieć po ponownym odczycie wiersza
/// (`RowActionRefresh` i `AnnouncementScheduler.focusWillMove`).
@MainActor
@Suite("Odświeżenie czynności wiersza po akcji z pokrętła")
struct RowActionRefreshTests {
    static let addFavorite = [VoiceOverLabels.favoriteActionName(isFavorite: false)]
    static let removeFavorite = [VoiceOverLabels.favoriteActionName(isFavorite: true)]
    static let withoutReminder = [ReminderOption.quickAdd(leadMinutes: 15).name, ReminderOption.chooseTime.name]
    static let withReminder = [ReminderOption.remove.name, ReminderOption.change.name]

    @Test func texts() {
        #expect(Self.addFavorite == ["Dodaj do ulubionych"])
        #expect(Self.removeFavorite == ["Usuń z ulubionych"])
        #expect(Self.withoutReminder == ["Przypomnij 15 minut przed", "Wybierz czas przypomnienia…"])
        #expect(Self.withReminder == ["Usuń przypomnienie", "Edytuj przypomnienie…"])
    }

    @Test func favoriteFromRotorRefreshesRowOnce() {
        let clock = TestClock()
        var refresh = RowActionRefresh(now: clock.now)
        // TVP 1, „Dodaj do ulubionych” z pokrętła.
        refresh.actionPerformed(names: Self.addFavorite, opensOverlay: false)
        #expect(refresh.isPending)
        clock.advance(.milliseconds(30))  // odpowiedź mostu
        let delay1 = refresh.namesChanged(to: Self.removeFavorite, overlayPresented: false)
        #expect(delay1 == .milliseconds(450))
        #expect(!refresh.isPending)
        // Kolejna zmiana (np. usunięcie z menu kontekstowego) nie jest już skutkiem tej akcji.
        let delay2 = refresh.namesChanged(to: Self.addFavorite, overlayPresented: false)
        #expect(delay2 == nil)
    }

    @Test func reminderQuickAddAndRemoveFromRotor() {
        let clock = TestClock()
        var refresh = RowActionRefresh(now: clock.now)
        refresh.actionPerformed(names: Self.withoutReminder, opensOverlay: ReminderOption.quickAdd(leadMinutes: 15).opensSheet)
        clock.advance(.milliseconds(80))
        let delay3 = refresh.namesChanged(to: Self.withReminder, overlayPresented: false)
        #expect(delay3 == .milliseconds(450))

        // „Usuń przypomnienie” na liście programów — wiersz zostaje, wracają opcje ustawienia.
        refresh.actionPerformed(names: Self.withReminder, opensOverlay: ReminderOption.remove.opensSheet)
        clock.advance(.milliseconds(80))
        let delay4 = refresh.namesChanged(to: Self.withoutReminder, overlayPresented: false)
        #expect(delay4 == .milliseconds(450))
    }

    @Test func sheetActionsLeaveFocusToOverlayMechanism() {
        let clock = TestClock()
        var refresh = RowActionRefresh(now: clock.now)
        // „Wybierz czas przypomnienia…” i „Edytuj przypomnienie…” otwierają arkusz: fokus wraca
        // na wiersz po jego zamknięciu (krok 20), a VoiceOver pobiera wtedy czynności od nowa.
        refresh.actionPerformed(names: Self.withoutReminder, opensOverlay: ReminderOption.chooseTime.opensSheet)
        #expect(!refresh.isPending)
        clock.advance(.seconds(4))
        let delay5 = refresh.namesChanged(to: Self.withReminder, overlayPresented: false)
        #expect(delay5 == nil)

        refresh.actionPerformed(names: Self.withReminder, opensOverlay: ReminderOption.change.opensSheet)
        #expect(!refresh.isPending)
    }

    @Test func changesWithoutRotorActionDoNothing() {
        let clock = TestClock()
        var refresh = RowActionRefresh(now: clock.now)
        // Zmiana z innej zakładki albo po przeładowaniu listy.
        let delay6 = refresh.namesChanged(to: Self.removeFavorite, overlayPresented: false)
        #expect(delay6 == nil)

        // Menu kontekstowe po nieudanej akcji z pokrętła: drogę menu obsługuje krok 20.
        refresh.actionPerformed(names: Self.addFavorite, opensOverlay: false)
        refresh.cancel()
        #expect(!refresh.isPending)
        let delay7 = refresh.namesChanged(to: Self.removeFavorite, overlayPresented: false)
        #expect(delay7 == nil)
    }

    @Test func sameNamesKeepWaiting() {
        let clock = TestClock()
        var refresh = RowActionRefresh(now: clock.now)
        refresh.actionPerformed(names: Self.addFavorite, opensOverlay: false)
        let delay8 = refresh.namesChanged(to: Self.addFavorite, overlayPresented: false)
        #expect(delay8 == nil)
        #expect(refresh.isPending, "wiersz przerysowany bez zmiany czynności")
        clock.advance(.milliseconds(200))
        let delay9 = refresh.namesChanged(to: Self.removeFavorite, overlayPresented: false)
        #expect(delay9 == .milliseconds(450))
    }

    @Test func overlayOverScreenSkipsRefresh() {
        let clock = TestClock()
        var refresh = RowActionRefresh(now: clock.now)
        // Pierwsze przypomnienie po odmowie zgody: okno „Powiadomienia są wyłączone”; po jego
        // zamknięciu fokus wraca na wiersz sam (krok 20).
        refresh.actionPerformed(names: Self.withoutReminder, opensOverlay: false)
        let delay10 = refresh.namesChanged(to: Self.withReminder, overlayPresented: true)
        #expect(delay10 == nil)
        #expect(!refresh.isPending)
    }

    @Test func windowCoversPermissionPromptButNotLater() {
        let clock = TestClock()
        var refresh = RowActionRefresh(now: clock.now)
        // Pierwsze przypomnienie: okno zgody systemu, odpowiedź po kilku sekundach.
        refresh.actionPerformed(names: Self.withoutReminder, opensOverlay: false)
        clock.advance(.seconds(8))
        let delay11 = refresh.namesChanged(to: Self.withReminder, overlayPresented: false)
        #expect(delay11 == .milliseconds(450))

        refresh.actionPerformed(names: Self.addFavorite, opensOverlay: false)
        clock.advance(.seconds(30))
        let delay12 = refresh.namesChanged(to: Self.removeFavorite, overlayPresented: false)
        #expect(delay12 == .milliseconds(450),
                "granica okna")

        refresh.actionPerformed(names: Self.addFavorite, opensOverlay: false)
        clock.advance(.milliseconds(30_001))
        let delay13 = refresh.namesChanged(to: Self.removeFavorite, overlayPresented: false)
        #expect(delay13 == nil)
        #expect(!refresh.isPending)
    }

    // MARK: - Kolejność: odświeżenie, potem ogłoszenie

    @Test func favoriteAnnouncementWaitsForRefreshedRow() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        var refresh = RowActionRefresh(now: clock.now)
        clock.advance(.seconds(5))
        refresh.actionPerformed(names: Self.addFavorite, opensOverlay: false)
        clock.advance(.milliseconds(30))
        // Ulubione: ogłoszenie i zmiana wiersza w tym samym kroku.
        scheduler.enqueue(.info("Dodano do ulubionych: TVP 1"))
        clock.advance(.milliseconds(16))  // SwiftUI przerysował wiersz
        let delay = refresh.namesChanged(to: Self.removeFavorite, overlayPresented: false)
        #expect(delay == .milliseconds(450))
        scheduler.focusWillMove(after: delay ?? .zero)
        // Po 450 ms prośba o ponowny fokus, VoiceOver czyta „TVP 1, ulubiona”; ogłoszenie
        // trafia do kolejki mowy 400 ms później, za odczytem wiersza.
        clock.advance(.milliseconds(849))
        #expect(scheduler.due().isEmpty)
        clock.advance(.milliseconds(1))
        #expect(scheduler.due().map(\.announcement.text) == ["Dodano do ulubionych: TVP 1"])
    }

    @Test func reminderAnnouncementAfterSchedulingAlsoWaits() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        var refresh = RowActionRefresh(now: clock.now)
        clock.advance(.seconds(5))
        refresh.actionPerformed(names: Self.withoutReminder, opensOverlay: false)
        clock.advance(.milliseconds(40))
        // Przypomnienia: wiersz zmienia się przed planowaniem powiadomień, ogłoszenie — po nim.
        let delay = refresh.namesChanged(to: Self.withReminder, overlayPresented: false)
        scheduler.focusWillMove(after: delay ?? .zero)
        clock.advance(.milliseconds(120))
        scheduler.enqueue(.finished("Ustawiono przypomnienie: Wiadomości, 15 minut przed."))
        clock.advance(.milliseconds(729))
        #expect(scheduler.due().isEmpty, "cisza od zmiany wiersza: 450 ms + 400 ms")
        clock.advance(.milliseconds(1))
        #expect(scheduler.due().count == 1)
    }

    @Test func announcementInterruptedByRefreshComesBackOnce() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        // Wolny telefon: ogłoszenie wyszło przed odświeżeniem i zostało przez nie przerwane.
        scheduler.enqueue(.info("Dodano do ulubionych: TVP 1"))
        clock.advance(.milliseconds(150))
        #expect(scheduler.due().count == 1)
        clock.advance(.milliseconds(300))
        scheduler.focusWillMove()
        #expect(scheduler.finished(text: "Dodano do ulubionych: TVP 1", success: false))
        clock.advance(.milliseconds(400))
        #expect(scheduler.due().map(\.attempt) == [1], "ogłoszenie w całości, za odczytem wiersza")
    }
}
