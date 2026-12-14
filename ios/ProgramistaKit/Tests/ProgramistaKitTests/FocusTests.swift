import Foundation
import Testing

@testable import ProgramistaKit

/// Po zamknięciu arkusza „Przypomnienie” VoiceOver przenosi fokus na górę ekranu („Wróć”),
/// a ogłoszenie „Ustawiono przypomnienie…” by nie wybrzmiało. Fokus wraca na element,
/// z którego nakładkę otwarto
/// (`FocusPlanner.overlayPresented`, `overlayDismissed`), a ogłoszenie czeka, aż fokus stanie
/// (`AnnouncementScheduler.holdForOverlay`, `releaseOverlay`).
@MainActor
@Suite("Fokus i ogłoszenia po nakładkach")
struct FocusOverlayTests {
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

/// Fokus VoiceOver po wejściu na ekran listy, po przeładowaniu i po powrocie.
@MainActor
@Suite("Fokus na listach")
struct FocusPlannerTests {
    @Test func focusPlannerOnAppearAndAfterLoad() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        #expect(planner.screenAppeared(preferredRow: "a") == "a", "gotowa lista — fokus na wierszu")

        let loading = FocusPlanner(now: clock.now)
        #expect(loading.screenAppeared(preferredRow: nil) == nil, "lista się wczytuje — fokus na tytule")
        clock.advance(.seconds(1))
        #expect(loading.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a", "b"]) == "a")
        #expect(loading.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a", "b"]) == nil, "tylko raz")

        let slow = FocusPlanner(now: clock.now)
        _ = slow.screenAppeared(preferredRow: nil)
        clock.advance(.seconds(5))
        #expect(slow.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == nil, "po długim czekaniu fokus zostaje")

        let tab = FocusPlanner(focusOnAppear: false, now: clock.now)
        #expect(tab.screenAppeared(preferredRow: "a") == nil, "zakładka nie zabiera fokusu z paska zakładek")
        #expect(tab.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == nil)
    }

    @Test func focusPlannerKeepsFocusOnReload() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        _ = planner.screenAppeared(preferredRow: "a")
        planner.focusChanged(to: "b")
        #expect(planner.listLoaded(preferredRow: "a", focusedRow: "b", rows: ["a", "b"]) == nil, "wiersz nadal jest")
        #expect(planner.listLoaded(preferredRow: "a", focusedRow: "b", rows: ["a"]) == "a", "wiersz zniknął")
        planner.focusChanged(to: "c")
        planner.focusChanged(to: nil)
        #expect(planner.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == "a", "fokus zginął razem z wierszem")
        planner.focusChanged(to: "a")
        planner.focusChanged(to: nil)
        #expect(planner.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == nil, "użytkownik przeszedł poza listę")
    }

    /// System po przejściu przenosi fokus VoiceOver sam (na „Wróć” albo górę
    /// ekranu) — kolejna próba przywraca wiersz, ale nie cofa wyboru użytkownika.
    @Test func focusAttemptsRestoreRowAfterSystemMovedFocus() {
        let clock = TestClock()
        let planner = FocusPlanner(now: clock.now)
        #expect(planner.focusAttempts == [.milliseconds(450), .milliseconds(1100), .milliseconds(1800)])
        let target = planner.screenAppeared(preferredRow: "dzien:2026-12-09")
        #expect(target == "dzien:2026-12-09")
        let move = planner.beginMove(to: "dzien:2026-12-09")
        #expect(planner.attempt(move, currentFocus: nil) == .place, "pierwsza próba")
        planner.focusChanged(to: "dzien:2026-12-09")
        #expect(planner.attempt(move, currentFocus: "dzien:2026-12-09") == .keep, "fokus na miejscu")
        planner.focusChanged(to: nil)
        #expect(planner.attempt(move, currentFocus: nil) == .place, "system przeniósł fokus na „Wróć”")

        let userMove = planner.beginMove(to: "dzien:2026-12-09")
        planner.focusChanged(to: "dzien:2026-12-10")
        #expect(planner.attempt(userMove, currentFocus: "dzien:2026-12-10") == .stop, "użytkownik wybrał inny wiersz")
        #expect(planner.attempt(userMove, currentFocus: nil) == .stop)

        let stale = planner.beginMove(to: "a")
        let newer = planner.beginMove(to: "b")
        #expect(planner.attempt(stale, currentFocus: nil) == .stop, "nowsze przeniesienie")
        #expect(planner.attempt(newer, currentFocus: nil) == .place)
        planner.screenDisappeared(coveredByPush: true)
        #expect(planner.attempt(newer, currentFocus: nil) == .stop, "ekran zniknął")
    }

    /// Ekran zakładki nie zabiera fokusu przy zmianie zakładki, ale po powrocie
    /// z otwartej stacji ustawia go na niej.
    @Test func tabScreenRestoresFocusOnlyAfterReturn() {
        let clock = TestClock()
        let tab = FocusPlanner(focusOnAppear: false, now: clock.now)
        #expect(tab.screenAppeared(preferredRow: "stacja:teleman/TVP-1") == nil, "pierwsze wejście do zakładki")
        tab.screenDisappeared(coveredByPush: false)
        #expect(tab.screenAppeared(preferredRow: "stacja:teleman/TVP-1") == nil, "powrót do zakładki z paska")
        tab.screenDisappeared(coveredByPush: true)
        #expect(tab.screenAppeared(preferredRow: "stacja:teleman/TVP-1") == "stacja:teleman/TVP-1", "powrót z dni stacji")
        tab.screenDisappeared(coveredByPush: false)
        #expect(tab.screenAppeared(preferredRow: "stacja:teleman/TVP-1") == nil, "znowu zmiana zakładki")

        // Powrót, gdy lista się jeszcze wczytuje: fokus po wczytaniu (w oknie startowym).
        tab.screenDisappeared(coveredByPush: true)
        #expect(tab.screenAppeared(preferredRow: nil) == nil)
        clock.advance(.seconds(1))
        #expect(tab.listLoaded(preferredRow: "a", focusedRow: nil, rows: ["a"]) == "a")
    }
}

/// Zegar testowy dla `FocusPlanner`.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private let start = ContinuousClock.now
    private var offset: Duration = .zero

    var now: @Sendable () -> ContinuousClock.Instant {
        { [self] in
            lock.lock()
            defer { lock.unlock() }
            return start + offset
        }
    }

    func advance(_ duration: Duration) {
        lock.lock()
        offset += duration
        lock.unlock()
    }
}
