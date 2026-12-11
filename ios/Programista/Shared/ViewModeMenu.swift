import ProgramistaKit
import SwiftUI

/// Krok 19, część C — punkt 11 drugiego testu na telefonie (2026-12-10, iOS 27): „Więcej” po
/// kroku 18 brzmi „Więcej, przycisk” (raz), a „Widok” nadal „Widok: Wg kanałów, przycisk
/// przycisk”. Krok 18 ustalił, że „Widok” (`Picker` w stylu `.menu`) jest w liście platformowym
/// `UIButton` z menu, do którego `accessibilityRemoveTraits(.isButton)` nie dociera, a „Więcej”
/// (`Menu` SwiftUI) jest elementem SwiftUI z cechą przycisku i niepubliczną cechą przycisku
/// z menu — po zdjęciu cechy przycisku VoiceOver mówi „przycisk” raz.
///
/// Dlatego „Widok” to tu `Menu` SwiftUI z tym samym wariantem dostępności co „Więcej”
/// (`MenuControlKind.viewPicker`). W menu jest systemowy wybór (`Picker` w stylu `.inline`):
/// wybrana pozycja ma znacznik i jest dla VoiceOver „wybrana”, jak w poprzednim menu. Etykieta
/// dla VoiceOver jak dotąd: „Widok, wg kanałów”.
///
/// Forma kontrolki (wybór albo menu) jest w jednym miejscu (`ViewModeControlForm.applied`);
/// test interfejsu może wymusić inną zmienną `PROGRAMISTA_UI_WIDOK_FORMA` (tylko Debug).
enum ViewModeControlForm: String {
    /// `Picker` w stylu `.menu` (do kroku 18).
    case picker = "wybor"
    /// `Menu` SwiftUI z wyborem w środku (krok 19).
    case menu

    static let environmentKey = "PROGRAMISTA_UI_WIDOK_FORMA"

    /// Forma w aplikacji.
    static let applied: ViewModeControlForm = .menu

    static var current: ViewModeControlForm {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment[environmentKey], let form = ViewModeControlForm(rawValue: raw) {
            return form
        }
        #endif
        return applied
    }
}

/// Wybór widoku („Widok”): Telewizja i Radio, udogodnienia, Ulubione, wyniki w Szukaj.
/// Identyfikator dla testów: `viewModePicker`.
struct ViewModeMenu<Mode: Hashable>: View {
    let modes: [Mode]
    @Binding var selection: Mode
    let title: (Mode) -> String

    var body: some View {
        switch ViewModeControlForm.current {
        case .picker:
            picker
        case .menu:
            menu
        }
    }

    private var options: some View {
        ForEach(modes, id: \.self) { mode in
            Text(title(mode)).tag(mode)
        }
    }

    private var picker: some View {
        Picker(selection: $selection) {
            options
        } label: {
            Text(ShellText.viewPicker)
        }
        .pickerStyle(.menu)
        .frame(minHeight: 44)
        .menuControlAccessibility(.viewPicker)
        .accessibilityIdentifier("viewModePicker")
    }

    /// Krok 20: ten sam składnik co „Odstęp” i wybory formularza zgłoszenia (`ChoiceMenu`) —
    /// dla VoiceOver bez zmian względem kroku 19 („Widok, wg kanałów, przycisk”).
    private var menu: some View {
        ChoiceMenu(
            title: ShellText.viewPicker,
            values: modes,
            selection: $selection,
            valueTitle: title,
            identifier: "viewModePicker",
            kind: .viewPicker
        )
    }
}
