import ProgramistaKit
import SwiftUI

/// Napis wiersza z przejściem dalej (`NavigationLink`), z celem dotyku 44 pt.
struct LinkRowText: View {
    let text: String

    var body: some View {
        Text(text)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

/// Wiersz tekstu ciągłego (opis, akapit licencji, zdanie polityki prywatności):
/// pełna szerokość, bez obcinania przy dużym tekście.
struct ParagraphRow: View {
    let text: String

    var body: some View {
        Text(text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Komunikat walidacji pola formularza: tekst (nie tylko kolor) z ikoną dodatku,
/// w kolorze etykiety systemu (czerwony nie ma kontrastu 4,5:1 na białym tle).
struct FormValidationMessage: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle")
            .labelStyle(.titleAndIcon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(uiColor: .label))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            // Bez tej cechy element jest „inny” i audyt sprawdzał go jak kontrolkę („Hit area
            // is too small”, 184×18 pt); to tylko tekst komunikatu, bez akcji.
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier("validationMessage")
    }
}
