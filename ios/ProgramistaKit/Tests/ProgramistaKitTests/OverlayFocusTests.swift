import Foundation
import Testing

@testable import ProgramistaKit

/// Krok 20 — punkty 121 i 122 trzeciego testu na telefonie (2026-12-10): po zamknięciu arkusza
/// „Przypomnienie” fokus VoiceOver skakał na górę ekranu („Wróć”), a ogłoszenie „Ustawiono
/// przypomnienie…” nie wybrzmiewało. Fokus wraca na element, z którego nakładkę otwarto
/// (`FocusPlanner.overlayPresented`, `overlayDismissed`), a ogłoszenie czeka, aż fokus stanie
/// (`AnnouncementScheduler.holdForOverlay`, `releaseOverlay`).
@MainActor
@Suite("Fokus i ogłoszenia po nakładkach")
struct OverlayFocusTests {
    static let program = "program:19:30|Wiadomości|0"
    static let next = "program:20:05|Pogoda|0"
    static let previous = "program:06:00|Kawa czy herbata?|0"
    static let rows = [previous, program, next]
    static let saved = Announcement.info("Ustawiono przypomnienie: Wiadomości, 15 minut przed.")

    // MARK: - FocusPlanner

    @Test func sheetReturnsFocusToRowItWasOpenedFrom() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        _ = planner.screenAppeared(preferredRow: Self.previous)
        planner.focusChanged(to: Self.program)

        planner.overlayPresented(rows: Self.rows)
        planner.focusChanged(to: nil)  // fokus w arkuszu
        let target = planner.overlayDismissed(rows: Self.rows, preferredRow: Self.previous)
        #expect(target == Self.program, "fokus na wierszu programu, nie na „Wróć”")

        let move = planner.beginMove(to: Self.program)
        #expect(planner.attempt(move, currentFocus: nil) == .place, "system przeniósł fokus na górę ekranu")
        planner.focusChanged(to: Self.program)
        #expect(planner.attempt(move, currentFocus: Self.program) == .keep)
        #expect(planner.attempt(move, currentFocus: nil) == .place, "system przeniósł fokus drugi raz")
    }

    @Test func movesInProgressStopWhenSheetCoversScreen() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        _ = planner.screenAppeared(preferredRow: Self.program)
        let move = planner.beginMove(to: Self.program)
        planner.overlayPresented(rows: Self.rows)
        #expect(planner.attempt(move, currentFocus: nil) == .stop, "fokus nie może uciec spod arkusza")
        #expect(planner.listLoaded(preferredRow: Self.program, focusedRow: nil, rows: Self.rows) == nil,
                "zmiana listy pod arkuszem nie przenosi fokusu")
    }

    @Test func removedRowHandsFocusToNeighbour() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        _ = planner.screenAppeared(preferredRow: Self.previous)
        planner.focusChanged(to: Self.program)
        planner.overlayPresented(rows: Self.rows)
        // „Usuń przypomnienie” w arkuszu edycji na ekranie „Przypomnienia”.
        #expect(planner.overlayDismissed(rows: [Self.previous, Self.next], preferredRow: "ustawienia") == Self.next)

        planner.focusChanged(to: Self.next)
        planner.overlayPresented(rows: [Self.previous, Self.next])
        #expect(planner.overlayDismissed(rows: [Self.previous], preferredRow: "ustawienia") == Self.previous,
                "ostatni wiersz — fokus na poprzednim")

        planner.focusChanged(to: Self.previous)
        planner.overlayPresented(rows: [Self.previous])
        #expect(planner.overlayDismissed(rows: ["ustawienia"], preferredRow: "ustawienia") == "ustawienia",
                "żadnego wiersza — wiersz z modelu")
    }

    @Test func contextMenuWithoutPresentationUsesLastFocusedRow() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        _ = planner.screenAppeared(preferredRow: Self.previous)
        planner.focusChanged(to: Self.next)
        planner.focusChanged(to: nil)  // menu kontekstowe otwarte
        #expect(planner.overlayDismissed(rows: Self.rows, preferredRow: Self.previous) == Self.next)
    }

    @Test func hiddenScreenOrNothingFocusedDoesNothing() {
        let clock = TestClock()
        let hidden = FocusPlanner(now: clock.now)
        _ = hidden.screenAppeared(preferredRow: Self.program)
        hidden.focusChanged(to: Self.program)
        hidden.screenDisappeared(coveredByPush: true)
        hidden.overlayPresented(rows: Self.rows)
        #expect(hidden.overlayDismissed(rows: Self.rows, preferredRow: Self.program) == nil, "ekran przykryty szczegółami")

        let untouched = FocusPlanner(now: clock.now)
        _ = untouched.screenAppeared(preferredRow: nil)
        untouched.overlayPresented(rows: Self.rows)
        #expect(untouched.overlayDismissed(rows: Self.rows, preferredRow: Self.program) == nil,
                "nakładka otwarta spoza listy — fokus zostaje tam, gdzie postawi go system")

        let tab = FocusPlanner(focusOnAppear: false, now: clock.now)
        _ = tab.screenAppeared(preferredRow: Self.program)
        tab.focusChanged(to: Self.program)
        tab.screenDisappeared(coveredByPush: false)
        #expect(tab.overlayDismissed(rows: Self.rows, preferredRow: Self.program) == nil, "inna zakładka")
    }

    @Test func neighbourRule() {
        #expect(FocusPlanner.neighbour(of: "b", in: ["a", "b", "c"], existing: ["a", "c"]) == "c")
        #expect(FocusPlanner.neighbour(of: "c", in: ["a", "b", "c"], existing: ["a", "b"]) == "b")
        #expect(FocusPlanner.neighbour(of: "b", in: ["a", "b", "c", "d"], existing: ["a", "d"]) == "d")
        #expect(FocusPlanner.neighbour(of: "x", in: ["a", "b"], existing: ["a"]) == nil)
        #expect(FocusPlanner.neighbour(of: "a", in: ["a"], existing: []) == nil)
    }

    // MARK: - AnnouncementScheduler

    @Test func announcementWaitsForSheetToCloseAndFocusToReturn() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        // „Ustaw przypomnienie”: wstrzymanie, zapis i ogłoszenie, arkusz się zamyka.
        scheduler.holdForOverlay()
        #expect(scheduler.isHeldForOverlay)
        clock.advance(.milliseconds(40))
        scheduler.enqueue(Self.saved)
        clock.advance(.milliseconds(500))
        #expect(scheduler.due().isEmpty, "arkusz jeszcze się zamyka")
        // Koniec zamykania: ekran pod arkuszem przywraca fokus za 450 ms.
        scheduler.releaseOverlay(focusAfter: .milliseconds(450))
        #expect(!scheduler.isHeldForOverlay)
        clock.advance(.milliseconds(849))
        #expect(scheduler.due().isEmpty, "VoiceOver czyta wiersz, na który wrócił fokus")
        clock.advance(.milliseconds(1))
        #expect(scheduler.due().map(\.announcement.text) == [Self.saved.text])
    }

    @Test func holdEndsByItselfWhenOverlayStaysOpen() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        scheduler.holdForOverlay()
        scheduler.enqueue(.failed("Nie udało się zapisać przypomnienia."))
        #expect(scheduler.nextDeadline == clock.now() + .seconds(3))
        clock.advance(.milliseconds(2999))
        #expect(scheduler.due().isEmpty)
        clock.advance(.milliseconds(1))
        #expect(scheduler.due().count == 1, "błąd zapisu zostawia arkusz — ogłoszenie i tak wychodzi")
        #expect(!scheduler.isHeldForOverlay)
    }

    @Test func releaseWithoutHoldIsPlainFocusMove() {
        let clock = TestClock()
        let scheduler = AnnouncementScheduler(now: clock.now)
        clock.advance(.seconds(5))
        scheduler.enqueue(.info("Dodano do ulubionych: TVP 1"))
        // Menu kontekstowe: czynność, menu się zamyka, fokus wraca na wiersz.
        scheduler.releaseOverlay(focusAfter: .milliseconds(450))
        clock.advance(.milliseconds(849))
        #expect(scheduler.due().isEmpty)
        clock.advance(.milliseconds(1))
        #expect(scheduler.due().count == 1)
    }
}
