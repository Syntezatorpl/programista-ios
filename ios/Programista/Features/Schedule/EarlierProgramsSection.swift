import ProgramistaKit
import SwiftUI

/// Rozszerzenie spoza wersji desktop: natywny przycisk „Pokaż wcześniejsze programy” na górze
/// dzisiejszej listy programów, gdy dostawca ucina dzień do trwającego programu (Teleman.pl;
/// `ProgramListModel.showsEarlierButton`) — bez niego ramówka pokazuje tylko programy bliskie
/// aktualnej godzinie. Po użyciu wcześniejsze programy są nad dotychczasowymi,
/// ogłoszenie podaje ich liczbę, fokus trafia na najbliższy wcześniejszy program, a przycisk znika.
/// Wspólny dla `ProgramListScreen` (Telewizja, Ulubione) i `CategoryProgramsScreen`.
struct EarlierProgramsSection: View {
    let model: ProgramListModel
    let focus: AccessibilityFocusState<String?>.Binding

    var body: some View {
        if model.showsEarlierButton {
            Section {
                CommandRowButton(
                    title: UIText.showEarlierPrograms, systemImage: "arrow.up.circle", identifier: "earlierProgramsButton"
                ) {
                    Task { await model.loadEarlier() }
                }
                .accessibilityFocused(focus, equals: ProgramListModel.earlierButtonFocusID)
                if model.isLoadingEarlier {
                    LoadingRow(text: UIText.loadingEarlierPrograms)
                }
            }
        }
    }
}
