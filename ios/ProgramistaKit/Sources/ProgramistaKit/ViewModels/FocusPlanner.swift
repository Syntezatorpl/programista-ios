import Foundation

/// Reguły przenoszenia fokusu VoiceOver na liście (PLAN.md, 6.1, punkt 6): po wejściu
/// na ekran fokus trafia na sensowny element, a po przeładowaniu listy nie ginie.
/// Widok SwiftUI przekazuje tu zdarzenia (pojawienie się ekranu, zmiana fokusu
/// użytkownika, koniec wczytywania) i ustawia `@AccessibilityFocusState` na zwrócony
/// identyfikator wiersza; `nil` znaczy „nie ruszać fokusu”.
///
/// Zasady:
/// - Po wejściu na ekran z gotową listą fokus idzie na wiersz wskazany przez model
///   (wybrany, a bez niego pierwszy). Ekran zakładki (`focusOnAppear: false`) nie zabiera
///   fokusu przy przełączeniu zakładki — zostaje on na pasku zakładek, jak w systemie.
/// - Gdy lista dopiero się wczytuje, fokus zostaje na tytule ekranu (wybiera go system).
///   Jeśli wczytanie skończy się w ciągu `initialWindow` od wejścia, a użytkownik nie
///   stanął w tym czasie na żadnym wierszu, fokus przechodzi na wiersz z modelu. Po
///   dłuższym czasie nie jest przenoszony — użytkownik mógł już przejść gdzie indziej,
///   a wynik i tak usłyszy w ogłoszeniu.
/// - Po przeładowaniu: jeśli wiersz z fokusem nadal istnieje, nic się nie dzieje
///   (wiersze mają stałe identyfikatory). Jeśli zniknął — fokus idzie na wiersz z modelu.
///
/// Krok 17 (punkty 21 i 22 testu na telefonie: raz tytuł i po chwili „Telewizja, przycisk
/// Wróć”, raz pierwszy wiersz; po powrocie raz otwierana stacja, raz góra ekranu) — jedno
/// zachowanie na wszystkich ekranach list:
/// - po wejściu fokus na pierwszym wierszu (albo wybranym), po powrocie — na wierszu,
///   który był otwierany (`preferredRow` modelu); system czyta przy przejściu tytuł ekranu;
/// - ekran zakładki (`focusOnAppear: false`) nie zabiera fokusu przy zmianie zakładki, ale
///   po powrocie z ekranu otwartego w tej zakładce (`screenDisappeared(coveredByPush: true)`)
///   ustawia go jak każdy ekran — wcześniej zostawiał to systemowi;
/// - VoiceOver po zakończeniu przejścia sam przenosi fokus (na „Wróć” albo górę ekranu),
///   czasem już po ustawieniu go przez aplikację. Dlatego widok próbuje kilka razy
///   (`focusAttempts`, `attempt`): jeśli w chwili próby fokus nie jest na wierszu docelowym
///   ani na innym wierszu listy, ustawia go znowu; gdy użytkownik stanął na innym wierszu
///   albo ekran zniknął — przestaje.
///
/// Krok 20 (punkty 121 i 122 trzeciego testu na telefonie): po zamknięciu nakładki — arkusza
/// „Przypomnienie”, okna („Powiadomienia są wyłączone”, potwierdzenie) albo menu kontekstowego
/// wiersza — VoiceOver przenosił fokus na górę ekranu („Wróć”) zamiast na element, z którego
/// nakładkę otwarto. Zasady:
/// - `overlayPresented(rows:)` — nakładka przykryła ekran: trwające przeniesienie fokusu
///   przestaje (żeby nie ciągnąć fokusu spod arkusza), a wiersz, na którym ostatnio stał
///   użytkownik, i kolejność wierszy są zapamiętane;
/// - `overlayDismissed(rows:preferredRow:)` — nakładka się zamknęła: fokus wraca na ten wiersz
///   (próbami `attempt`, jak po przejściu); jeśli wiersz zniknął (np. „Usuń przypomnienie”
///   w arkuszu na ekranie „Przypomnienia”) — na następny z zapamiętanej kolejności, przy
///   ostatnim na poprzedni, a gdy nie ma żadnego — na `preferredRow`. Ekran niewidoczny
///   (przykryty innym ekranem albo w innej zakładce) nic nie robi.
/// Menu kontekstowe nie ma chwili otwarcia, więc przy nim liczy się sam koniec (ostatni wiersz
/// z fokusem). „Wiersz” to każdy element z identyfikatorem fokusu ekranu — także przycisk
/// w szczegółach programu.
@MainActor
public final class FocusPlanner {
    /// Wynik próby ustawienia fokusu (`attempt`).
    public enum FocusAttempt: Equatable, Sendable {
        /// Ustawić fokus na wierszu docelowym.
        case place
        /// Fokus już jest na wierszu docelowym — sprawdzić przy następnej próbie.
        case keep
        /// Koniec prób: nowsze przeniesienie, ekran zniknął albo użytkownik wybrał inny wiersz.
        case stop
    }

    /// Chwile kolejnych prób od decyzji o przeniesieniu fokusu (krok 17). Pierwsza — jak
    /// do kroku 11: wiersz musi już istnieć, a VoiceOver skończyć zmianę ekranu.
    public static let defaultFocusAttempts: [Duration] = [.milliseconds(450), .milliseconds(1100), .milliseconds(1800)]

    public let focusOnAppear: Bool
    public let initialWindow: Duration
    public let focusAttempts: [Duration]
    private let now: @Sendable () -> ContinuousClock.Instant
    private var appearedAt: ContinuousClock.Instant?
    private var waitingForInitialLoad = false
    private var lastFocusedRow: String?
    private var moveID = 0
    private var moveTarget: String?
    private var coveredByPush = false
    /// Ekran widoczny: między `screenAppeared` a `screenDisappeared` (krok 20).
    private var isVisible = false
    /// Nakładka otwarta (`overlayPresented`) — wiersz z fokusem i kolejność wierszy z tej chwili.
    private var overlayOrigin: (row: String?, rows: [String])?

    public init(
        focusOnAppear: Bool = true,
        initialWindow: Duration = .seconds(3),
        focusAttempts: [Duration] = FocusPlanner.defaultFocusAttempts,
        now: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.focusOnAppear = focusOnAppear
        self.initialWindow = initialWindow
        self.focusAttempts = focusAttempts
        self.now = now
    }

    /// Ekran się pojawił. Zwraca wiersz do zogniskowania od razu albo `nil`.
    public func screenAppeared(preferredRow: String?) -> String? {
        appearedAt = now()
        isVisible = true
        let returning = coveredByPush
        coveredByPush = false
        guard focusOnAppear || returning else {
            waitingForInitialLoad = false
            return nil
        }
        if let preferredRow {
            waitingForInitialLoad = false
            return preferredRow
        }
        waitingForInitialLoad = true
        return nil
    }

    /// Fokus VoiceOver zmienił się (wartość `@AccessibilityFocusState`; `nil` — fokus poza
    /// wierszami listy).
    public func focusChanged(to row: String?) {
        if let row {
            lastFocusedRow = row
            waitingForInitialLoad = false
            if row != moveTarget {
                // Użytkownik wybrał inny wiersz: kolejne próby nie mogą go cofnąć.
                moveTarget = nil
            }
        }
    }

    /// Ekran zniknął: przerywa próby przeniesienia fokusu. `coveredByPush` — przykrył go
    /// ekran otwarty w tej samej zakładce (nie zmiana zakładki); po powrocie fokus wraca
    /// na wiersz z modelu także na ekranie zakładki.
    public func screenDisappeared(coveredByPush: Bool) {
        moveID += 1
        moveTarget = nil
        isVisible = false
        overlayOrigin = nil
        self.coveredByPush = coveredByPush
    }

    /// Krok 20: nakładka (arkusz, okno) przykryła ekran. `rows` — identyfikatory wierszy w tej
    /// chwili (do wyboru sąsiada, gdyby wiersz zniknął, zanim nakładka się zamknie).
    public func overlayPresented(rows: [String]) {
        moveID += 1
        moveTarget = nil
        if overlayOrigin == nil {
            overlayOrigin = (lastFocusedRow, rows)
        }
    }

    /// Krok 20: nakładka (arkusz, okno, menu kontekstowe) się zamknęła — wiersz, na który ma wrócić
    /// fokus (`nil`: ekran niewidoczny albo nic do przywrócenia). Widok przenosi fokus tak jak
    /// po przejściu: `beginMove` i próby `attempt`.
    public func overlayDismissed(rows: [String], preferredRow: String?) -> String? {
        let origin = overlayOrigin
        overlayOrigin = nil
        guard isVisible else { return nil }
        let remembered: String?
        let order: [String]
        if let origin {
            remembered = origin.row
            order = origin.rows
        } else {
            remembered = lastFocusedRow
            order = rows
        }
        guard let row = remembered else { return nil }
        if rows.contains(row) {
            return row
        }
        if let neighbour = Self.neighbour(of: row, in: order, existing: rows) {
            return neighbour
        }
        return preferredRow.flatMap { rows.contains($0) ? $0 : nil } ?? rows.first
    }

    /// Następny wiersz po `row` w dawnej kolejności, który nadal istnieje; przy ostatnim —
    /// poprzedni (zasada usuwania z kroku 8: fokus na sąsiedni wiersz).
    static func neighbour(of row: String, in order: [String], existing: [String]) -> String? {
        guard let index = order.firstIndex(of: row) else { return nil }
        let present = Set(existing)
        if let next = order[(index + 1)...].first(where: { present.contains($0) }) {
            return next
        }
        return order[..<index].last(where: { present.contains($0) })
    }

    /// Początek przeniesienia fokusu na `target` (wynik `screenAppeared` albo `listLoaded`);
    /// zwraca numer, który widok podaje przy każdej próbie (`attempt`).
    public func beginMove(to target: String) -> Int {
        moveID += 1
        moveTarget = target
        return moveID
    }

    /// Kolejna próba przeniesienia `move`; `currentFocus` — bieżąca wartość fokusu
    /// (`nil`: fokus poza wierszami listy, np. na „Wróć” po przejściu).
    public func attempt(_ move: Int, currentFocus: String?) -> FocusAttempt {
        guard move == moveID, let target = moveTarget else { return .stop }
        if currentFocus == target {
            return .keep
        }
        if currentFocus != nil {
            moveTarget = nil
            return .stop
        }
        return .place
    }

    /// Lista skończyła się wczytywać. `focusedRow` — bieżąca wartość fokusu,
    /// `rows` — identyfikatory wierszy po wczytaniu.
    public func listLoaded(preferredRow: String?, focusedRow: String?, rows: [String]) -> String? {
        defer { waitingForInitialLoad = false }
        if overlayOrigin != nil {
            // Krok 20: lista zmieniła się pod nakładką — fokus wróci przy jej zamknięciu
            // (`overlayDismissed`), a teraz nie może uciec spod arkusza.
            return nil
        }
        if let focusedRow {
            lastFocusedRow = focusedRow
            return rows.contains(focusedRow) ? nil : preferredRow
        }
        if let lastFocusedRow, !rows.contains(lastFocusedRow) {
            // Wiersz z fokusem zniknął przy przeładowaniu: fokus nie może zginąć.
            self.lastFocusedRow = nil
            return preferredRow
        }
        if waitingForInitialLoad, let appearedAt, now() - appearedAt <= initialWindow {
            return preferredRow
        }
        return nil
    }
}

/// Wiersz, na który ma trafić fokus VoiceOver po wejściu na ekran listy albo po powrocie
/// na niego (PLAN.md, 6.1, punkt 6): ostatnio otwarty, jeśli nadal jest na liście,
/// a bez niego pierwszy; pusta lista — brak (fokus zostaje na tytule ekranu).
public enum ListFocusChoice {
    public static func preferred(selected: String?, rows: [String]) -> String? {
        if let selected, rows.contains(selected) {
            return selected
        }
        return rows.first
    }
}
