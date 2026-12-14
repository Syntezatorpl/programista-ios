import ProgramistaKit
import SwiftUI

/// Wybór widoku („Widok”): Telewizja i Radio, udogodnienia, Ulubione, wyniki w Szukaj.
/// `Menu` SwiftUI z systemowym wyborem w środku (`ChoiceMenu`), a nie `Picker` w stylu `.menu`:
/// ten w liście jest platformowym `UIButton` z menu, do którego zdjęcie cechy przycisku nie
/// dociera, więc VoiceOver czytałby „Widok: Wg kanałów, przycisk przycisk”. Etykieta dla
/// VoiceOver: „Widok, wg kanałów”. Identyfikator dla testów: `viewModePicker`.
struct ViewModeMenu<Mode: Hashable>: View {
    let modes: [Mode]
    @Binding var selection: Mode
    let title: (Mode) -> String

    var body: some View {
        ChoiceMenu(
            title: ShellText.viewPicker,
            values: modes,
            selection: $selection,
            valueTitle: title,
            identifier: "viewModePicker"
        )
    }
}
