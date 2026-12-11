import ProgramistaKit
import SwiftUI

/// Krok 18: przełącznik „Pokaż tylko programy na żywo” przy kanale sportowym (dni kanału,
/// lista programów, dni i wyniki stacji w Szukaj). Natywny `Toggle` z tym samym tekstem co
/// w kategorii Sport (desktop: pole wyboru w `TvTab`), cel dotyku co najmniej 44 pt; pod nim
/// w czasie pobierania listy transmisji wiersz „Pobieranie transmisji sportowych na żywo…”.
/// Stan jest wspólny dla aplikacji (`LiveSportFilter`); zmianę, wynik i błąd ogłasza model.
/// Identyfikator dostępności jak w kategorii Sport (`liveOnlyToggle`), a fokusu —
/// `LiveSportChannels.toggleFocusID`, żeby `FocusPlanner` nie zabierał z niego fokusu
/// po przeładowaniu listy.
struct LiveOnlyToggleSection: View {
    let isOn: Bool
    let isLoading: Bool
    let focus: AccessibilityFocusState<String?>.Binding
    let setOn: (Bool) -> Void

    var body: some View {
        Section {
            Toggle(UIText.liveOnlyToggle, isOn: Binding(get: { isOn }, set: setOn))
                .frame(minHeight: 44)
                .accessibilityHint(UIText.liveOnlyChannelHint)
                .accessibilityIdentifier("liveOnlyToggle")
                .accessibilityFocused(focus, equals: LiveSportChannels.toggleFocusID)
            if isLoading {
                LoadingRow(text: UIText.loadingLiveSport)
            }
        }
    }
}

/// Komunikat pustej listy przy działającym filtrze na żywo (np. „Brak transmisji na żywo
/// dla wybranego kanału.”) — w treści ekranu, żeby lista nie była pusta.
struct LiveEmptySection: View {
    let text: String

    var body: some View {
        Section {
            Text(text)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityIdentifier("emptyText")
        }
    }
}
