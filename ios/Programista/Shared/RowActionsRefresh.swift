import ProgramistaKit
import SwiftUI
import UIKit

/// VoiceOver pobiera czynności elementu, gdy stawia na nim fokus. Akcja nazwana z pokrętła
/// „Czynności” fokusu nie zabiera, więc po niej wiersz podawałby przy przesunięciu w górę i w dół
/// starą czynność („Dodaj do ulubionych” po dodaniu), dopóki fokus nie zejdzie z wiersza i na
/// niego nie wróci (przyczyna i reguły: `RowActionRefresh` w pakiecie).
///
/// Stan odświeżenia jednego wiersza (`@State` w `FavoriteActionsModifier`
/// i `ReminderActionsModifier`). Działa tylko przy prawdziwym VoiceOver: zapamiętuje element,
/// na którym VoiceOver wykonał akcję nazwaną, a gdy wiersz ma już nowe czynności — prosi
/// VoiceOver o ponowny fokus na tym samym elemencie, jeśli fokus nadal na nim stoi.
/// Kolejność „odświeżenie, potem ogłoszenie” daje `VoiceOverAnnouncer.focusWillMove`.
@MainActor
final class RowActionsRefresher {
    private var planner = RowActionRefresh()
    private weak var element: NSObject?

    /// Akcja nazwana z pokrętła „Czynności”, przed wykonaniem czynności. `names` — nazwy
    /// czynności wiersza w tej chwili (kolejność menu).
    func namedActionPerformed(names: [String], opensOverlay: Bool) {
        guard UIAccessibility.isVoiceOverRunning, let focused = Self.focusedElement() else {
            otherWayPerformed()
            return
        }
        element = focused
        planner.actionPerformed(names: names, opensOverlay: opensOverlay)
    }

    /// Czynność z menu kontekstowego: fokus po zamknięciu menu przywraca ekran
    /// (`AppServices.rowMenuActionPerformed`).
    func otherWayPerformed() {
        planner.cancel()
        element = nil
    }

    /// Wiersz ma teraz czynności `names` (`onChange` w modyfikatorze wiersza).
    func namesChanged(to names: [String], services: AppServices?) {
        let overlay = services?.isOverlayPresented ?? false
        guard let delay = planner.namesChanged(to: names, overlayPresented: overlay), let target = element else {
            return
        }
        element = nil
        // Ogłoszenie wyniku czeka do końca ciszy po ponownym fokusie (450 ms + 400 ms).
        services?.announcer.focusWillMove(after: delay)
        Task { @MainActor [weak target] in
            try? await Task.sleep(for: delay)
            // Użytkownik przeszedł na inny element, otworzył się arkusz albo okno, aplikacja nie
            // jest aktywna (okno systemu) — fokusu nie ruszamy; po powrocie VoiceOver pobierze
            // czynności sam.
            guard let target,
                  UIAccessibility.isVoiceOverRunning,
                  UIApplication.shared.applicationState == .active,
                  services?.isOverlayPresented != true,
                  Self.focusedElement() === target
            else {
                return
            }
            // Powiadomienie o zmianie układu z elementem wiersza: VoiceOver stawia fokus na tym
            // samym wierszu od nowa, jak po zejściu z wiersza i powrocie, więc pobiera nowe
            // czynności i etykietę („TVP 1, ulubiona”) i czyta wiersz jeszcze raz.
            UIAccessibility.post(notification: .layoutChanged, argument: target)
        }
    }

    /// Element z fokusem VoiceOver.
    private static func focusedElement() -> NSObject? {
        UIAccessibility.focusedElement(using: UIAccessibility.AssistiveTechnologyIdentifier.notificationVoiceOver) as? NSObject
    }
}
