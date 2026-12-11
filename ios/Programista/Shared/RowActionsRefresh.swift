import ProgramistaKit
import SwiftUI
import UIKit

/// Krok 22 — piąty test na telefonie (2026-12-10, `ios-cm-32`): po czynności wybranej z pokrętła
/// „Czynności” wiersz podawał przy przesunięciu w górę i w dół starą czynność („Dodaj do
/// ulubionych” po dodaniu), dopóki fokus nie zszedł z wiersza i na niego nie wrócił. VoiceOver
/// pobiera czynności elementu, gdy stawia na nim fokus; akcja nazwana fokusu nie zabiera, więc
/// lista zostaje stara (przyczyna i reguły: `RowActionRefresh` w pakiecie).
///
/// Jak odświeżyć czynności wiersza z fokusem. Wybór w jednym miejscu: `inApp`.
enum RowActionsRefreshMode: String, CaseIterable {
    /// Wariant aplikacji: powiadomienie o zmianie układu z elementem wiersza
    /// (`UIAccessibility.post(notification: .layoutChanged, argument: wiersz)`). VoiceOver stawia
    /// fokus na tym samym wierszu od nowa — tak jak przy zejściu z wiersza i powrocie, które
    /// na telefonie dawało właściwe czynności — więc pobiera nowe czynności i etykietę („TVP 1,
    /// ulubiona”) i czyta wiersz jeszcze raz; ogłoszenie wyniku czeka za tym odczytem.
    case refocusRow = "ponowny-fokus"
    /// Gotowa alternatywa: powiadomienie o zmianie układu bez elementu (`argument: nil`). VoiceOver
    /// przegląda ekran od nowa, a fokus zostaje na wierszu bez ponownego odczytu. Niepewne, czy
    /// VoiceOver pobiera wtedy na nowo czynności elementu, na którym już stoi — do użycia, jeśli
    /// odsłuch wariantu `refocusRow` pokaże, że ponowny odczyt wiersza przeszkadza.
    case layoutOnly = "zmiana-ukladu"

    static let inApp: RowActionsRefreshMode = .refocusRow

    func post(for element: NSObject) {
        switch self {
        case .refocusRow:
            UIAccessibility.post(notification: .layoutChanged, argument: element)
        case .layoutOnly:
            UIAccessibility.post(notification: .layoutChanged, argument: nil)
        }
    }
}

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

    /// Czynność z menu kontekstowego: drogę obsługuje krok 20 (`AppServices.rowMenuActionPerformed`).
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
        let mode = RowActionsRefreshMode.inApp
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
            mode.post(for: target)
        }
    }

    /// Element z fokusem VoiceOver.
    private static func focusedElement() -> NSObject? {
        UIAccessibility.focusedElement(using: UIAccessibility.AssistiveTechnologyIdentifier.notificationVoiceOver) as? NSObject
    }
}
