import SwiftUI
import UIKit

/// Nagłówek sekcji listy: cecha nagłówka (pokrętło VoiceOver „Nagłówki”), pełny kontrast
/// i bez zamiany na wielkie litery. Kolor to konkretny kolor etykiety systemu
/// (`UIColor.label`): styl `.primary` lista przyciemnia w nagłówku do szarego, co audyt
/// dostępności zgłaszał jako za słaby kontrast (kroki 6 i 7).
struct SectionHeader: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(Color(uiColor: .label))
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Nagłówek treści ekranu (pierwszy element listy) z cechą nagłówka — dla ekranów,
/// których pełnego tytułu nie da się pokazać w pasku nawigacji.
struct ScreenHeading: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color(uiColor: .label))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("screenHeading")
    }
}
