import ProgramistaKit
import SwiftUI

/// Wiersz „Teraz w TV” na ekranie głównym Telewizji, pod wyborem widoku (krok 8; desktop:
/// przycisk „Teraz w TV” w zakładce Telewizja z podpowiedzią „Pokaż programy emitowane
/// teraz i rozpoczynające się za chwilę”). Ekran główny jest wspólny (krok 7), więc tu
/// tylko łącze z celem w postaci widoku — `navigationDestination` nie może leżeć w liście.
struct NowTvEntry: View {
    var body: some View {
        NavigationLink {
            NowTvScreen()
        } label: {
            Text(NowTvText.title)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .accessibilityHint(NowTvText.entryHint)
        .accessibilityIdentifier("nowTvLink")
    }
}
