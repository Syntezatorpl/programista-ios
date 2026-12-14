import ProgramistaKit
import SwiftUI

/// Wcześniejsze dni (rozszerzenie spoza wersji desktop): natywny przycisk „Pokaż wcześniejsze
/// dni” na początku listy dni, gdy most ma minione dni. Po użyciu minione dni są nad
/// dotychczasowymi, ogłoszenie podaje ich liczbę, fokus trafia na najbliższy miniony dzień,
/// a przycisk znika (reguły: `EarlierDays` w pakiecie). Bez pociągnięcia i bez gestów — jak
/// „Pokaż wcześniejsze programy” (`EarlierProgramsSection`).
///
/// Wspólny dla list dni: widok „wg dni” Telewizji, Radia, Ulubionych i udogodnień
/// (`DayListSections`), dni stacji (`StationDaysScreen`) i dni stacji kategorii
/// (`CategoryDaysScreen`).
struct EarlierDaysSection: View {
    let isShown: Bool
    let isLoading: Bool
    let focus: AccessibilityFocusState<String?>.Binding
    let action: () -> Void

    var body: some View {
        if isShown {
            Section {
                CommandRowButton(
                    title: UIText.showEarlierDays, systemImage: "arrow.up.circle", identifier: "earlierDaysButton",
                    action: action
                )
                .accessibilityFocused(focus, equals: EarlierDays.buttonFocusID)
                if isLoading {
                    LoadingRow(text: UIText.loadingEarlierDays)
                }
            }
        }
    }
}
