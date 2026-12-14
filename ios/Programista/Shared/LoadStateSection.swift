import ProgramistaKit
import SwiftUI

/// Stan listy w treści ekranu (zamiast komunikatów paska stanu desktopu): wskaźnik
/// postępu z etykietą, błąd z przyciskiem „Spróbuj ponownie” albo komunikat pustej listy.
/// Bez okien modalnych, jak w wersji desktop. Dane z poprzedniego wczytania zostają
/// pod spodem (`LoadState.value`).
///
/// W czasie ponownego wczytywania po błędzie (`LoadState.retrying`) błąd i „Spróbuj
/// ponownie” zostają na miejscu, a wskaźnik postępu jest pod nimi. Gdyby przycisk znikał
/// na czas wczytywania, VoiceOver straciłby element z fokusem, przeniósłby fokus i przerwał
/// ogłoszenie „Błąd: …”.
struct LoadStateSection<Value: Sendable>: View {
    let state: LoadState<Value>
    let loadingText: String
    let retry: () -> Void

    var body: some View {
        if let error = state.displayedError {
            Section {
                Text(UIText.errorDetails(error.message))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("errorText")
                RetryButton(action: retry)
                if state.isLoading {
                    LoadingRow(text: loadingText)
                }
            }
        } else if state.isLoading {
            Section {
                LoadingRow(text: loadingText)
            }
        } else if let message = state.emptyMessage {
            Section {
                Text(message)
                    .accessibilityIdentifier("emptyText")
            }
        }
    }
}

/// Wiersz „trwa wczytywanie”: kółko postępu i tekst, dla VoiceOver jeden element z samym
/// tekstem (bez wartości nieokreślonego wskaźnika, którą VoiceOver czyta jako „1”).
struct LoadingRow: View {
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("statusLoading")
    }
}
