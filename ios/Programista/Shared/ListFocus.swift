import ProgramistaKit
import SwiftUI
import UIKit

/// Fokus VoiceOver na liście według `FocusPlanner` z ProgramistaKit (PLAN.md, 6.1,
/// punkt 6): po wejściu na ekran — wiersz wskazany przez model, po powrocie — wiersz,
/// który był otwierany (także na ekranie zakładki), po przeładowaniu — fokus nie ginie.
/// Wiersze listy muszą mieć `.accessibilityFocused(focus, equals: id)`.
///
/// Krok 17: przy działającym VoiceOver kilka prób (`FocusPlanner.focusAttempts`): system
/// po zakończeniu przejścia sam przenosi fokus (na „Wróć” albo górę ekranu), czasem już po
/// ustawieniu go tutaj — kolejna próba przywraca wiersz, chyba że użytkownik wybrał inny.
/// Przed każdą próbą ogłoszenia czekają (`VoiceOverAnnouncer.focusWillMove`), żeby
/// zmiana fokusu ich nie przerwała. Bez VoiceOver — jedna próba, jak do kroku 11.
///
/// Krok 20 (punkty 121–122 trzeciego testu): po zamknięciu nakładki — arkusza
/// „Przypomnienie”, okna albo menu kontekstowego wiersza (`AppServices.overlayClosings`) —
/// fokus wraca na wiersz, z którego ją otwarto (`FocusPlanner.overlayDismissed`), tymi samymi
/// próbami. Ekran może też poprosić o przeniesienie fokusu (`request`, np. po usunięciu wiersza
/// czynnością). Próby nie stawiają fokusu, gdy aplikacja nie jest aktywna (okno zgody systemu
/// na powiadomienia, Centrum sterowania).
struct ListFocusModifier: ViewModifier {
    let planner: FocusPlanner
    let focus: AccessibilityFocusState<String?>.Binding
    /// Lista nie jest w trakcie ładowania.
    let isSettled: Bool
    /// Zmienia się przy każdej zmianie stanu listy (np. „loading” → „loaded”).
    let settleToken: String
    let preferredRow: String?
    let rows: [String]
    /// Prośba ekranu o przeniesienie fokusu (krok 20).
    let request: FocusRequest?
    @Environment(AppServices.self) private var services: AppServices?
    @Environment(\.appTab) private var appTab
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func body(content: Content) -> some View {
        content
            .onAppear {
                let ready = isSettled && !rows.isEmpty
                if let target = planner.screenAppeared(preferredRow: ready ? preferredRow : nil) {
                    move(to: target)
                }
            }
            .onDisappear {
                // Wybrana jest nadal ta sama zakładka — ekran przykrył otwarty ekran (powrót
                // przywróci fokus); inna zakładka — zmiana zakładki (fokus zostaje na pasku).
                let sameTab = appTab == nil || services?.selectedTab == appTab
                planner.screenDisappeared(coveredByPush: sameTab)
            }
            .onChange(of: focus.wrappedValue) {
                planner.focusChanged(to: focus.wrappedValue)
            }
            .onChange(of: settleToken) {
                guard isSettled else { return }
                if let target = planner.listLoaded(preferredRow: preferredRow, focusedRow: focus.wrappedValue, rows: rows) {
                    move(to: target)
                }
            }
            .onChange(of: services?.isOverlayPresented ?? false) { _, presented in
                if presented {
                    planner.overlayPresented(rows: rows)
                }
            }
            .onChange(of: services?.overlayClosings ?? 0) {
                if let target = planner.overlayDismissed(rows: rows, preferredRow: preferredRow) {
                    move(to: target)
                }
            }
            .onChange(of: request) { _, request in
                if let request {
                    move(to: request.target)
                }
            }
    }

    /// Z opóźnieniem: wiersz musi już istnieć na ekranie, a VoiceOver skończyć
    /// przenoszenie fokusu po zmianie ekranu. Przy VoiceOver — kolejne próby (opis wyżej).
    private func move(to target: String) {
        FocusMoves.run(
            planner: planner,
            target: target,
            attempts: voiceOverEnabled ? planner.focusAttempts : Array(planner.focusAttempts.prefix(1)),
            announcer: services?.announcer,
            current: { focus.wrappedValue },
            place: { focus.wrappedValue = target }
        )
    }
}

/// Krok 20: prośba ekranu o przeniesienie fokusu VoiceOver na wiersz (np. na następny wiersz
/// po usunięciu przypomnienia) — tymi samymi próbami co po przejściu. Każda prośba jest nowa
/// (`id`), także na ten sam wiersz.
struct FocusRequest: Equatable {
    let target: String
    let id = UUID()
}

/// Próby przeniesienia fokusu według `FocusPlanner` (kroki 17 i 20) — wspólne dla list
/// i pojedynczych kontrolek (`ChoiceMenu`).
@MainActor
enum FocusMoves {
    static func run(
        planner: FocusPlanner,
        target: String,
        attempts: [Duration],
        announcer: VoiceOverAnnouncer?,
        current: @escaping () -> String?,
        place: @escaping () -> Void
    ) {
        let move = planner.beginMove(to: target)
        announcer?.focusWillMove(after: attempts.first ?? .zero)
        Task { @MainActor in
            var elapsed = Duration.zero
            for (index, delay) in attempts.enumerated() {
                try? await Task.sleep(for: delay - elapsed)
                elapsed = delay
                // Okno systemu (np. zgoda na powiadomienia) albo aplikacja w tle: fokusu nie
                // zabieramy — po powrocie VoiceOver postawi go sam.
                guard UIApplication.shared.applicationState == .active else { return }
                switch planner.attempt(move, currentFocus: current()) {
                case .stop:
                    return
                case .keep:
                    continue
                case .place:
                    if index > 0 {
                        announcer?.focusWillMove()
                    }
                    place()
                }
            }
        }
    }
}

extension View {
    func listFocus(
        planner: FocusPlanner,
        focus: AccessibilityFocusState<String?>.Binding,
        isSettled: Bool,
        settleToken: String,
        preferredRow: String?,
        rows: [String],
        request: FocusRequest? = nil
    ) -> some View {
        modifier(ListFocusModifier(
            planner: planner, focus: focus, isSettled: isSettled,
            settleToken: settleToken, preferredRow: preferredRow, rows: rows, request: request
        ))
    }
}
