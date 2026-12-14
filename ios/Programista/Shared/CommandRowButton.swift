import ProgramistaKit
import SwiftUI

/// Polecenie w wierszu listy: „Spróbuj ponownie” (`RetryButton`), „Szukaj”, „Pokaż więcej”,
/// „Przerwij analizę”, „Analizuj udogodnienia”, „Wyślij”, „Udostępnij log”, „Wyczyść cache”.
/// Tekst w kolorze etykiety systemu i ikona jako dodatek — nazwę niesie tekst; cel dotyku
/// co najmniej 44 pt. Przycisk listy w kolorze akcentu iOS 26 i przycisk z obramowaniem nie
/// mają wystarczającego kontrastu, a audyt dostępności zgłasza przy nich też częściowy brak
/// Dynamic Type.
struct CommandRowButton: View {
    let title: String
    let systemImage: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.titleAndIcon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color(uiColor: .label))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
    }
}

/// „Spróbuj ponownie” pod błędem w treści ekranu (bez okien modalnych, jak na desktopie).
struct RetryButton: View {
    let action: () -> Void

    var body: some View {
        CommandRowButton(title: UIText.retry, systemImage: "arrow.clockwise", identifier: "retryButton", action: action)
    }
}
