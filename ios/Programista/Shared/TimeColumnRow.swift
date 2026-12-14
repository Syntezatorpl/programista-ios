import SwiftUI

/// Treść wiersza z godziną w pierwszej kolumnie — kolumny desktopu jako tekst na ekranie
/// (programy, wyniki wyszukiwania, „Teraz w TV”, przypomnienia). Etykietę VoiceOver daje
/// wiersz. Pusta godzina — bez kolumny.
struct TimeColumnRow<Details: View>: View {
    let time: String
    let details: Details
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(time: String, @ViewBuilder details: () -> Details) {
        self.time = time
        self.details = details()
    }

    var body: some View {
        dynamicTypeSize.rowLayout {
            if !time.isEmpty {
                Text(time)
                    .font(.body.monospacedDigit())
                    .fontWeight(.semibold)
            }
            VStack(alignment: .leading, spacing: 2) {
                details
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

extension DynamicTypeSize {
    /// Układ dwóch części wiersza: obok siebie, a przy rozmiarach dostępności — jedna pod
    /// drugą, żeby nic nie było obcinane na 375 pt.
    var rowLayout: AnyLayout {
        isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
    }
}
