import ProgramistaKit
import SwiftUI

/// Stan analizy udogodnień w treści ekranu (desktop: pasek stanu „Analizowanie udogodnień…”
/// przy zablokowanym drzewie). W toku: pasek postępu z wartością „22 procent, krok 4 z 18”
/// i „Przerwij analizę”; po przerwaniu: komunikat mostu i „Analizuj udogodnienia”; po
/// błędzie: „Błąd: …” i „Spróbuj ponownie”. Przycisk ma jeden identyfikator we wszystkich
/// stanach i stoi w tym samym miejscu, więc fokus VoiceOver na nim nie ginie, gdy zmienia
/// się jego nazwa. Bez okien modalnych, jak w wersji desktop.
struct AccessibilityAnalysisSection: View {
    let section: AnalysisSection
    let perform: (AnalysisSection.Action) -> Void

    var body: some View {
        Section {
            if section.isRunning {
                AnalysisProgressRow(section: section)
            } else {
                Text(section.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("analysisStatus")
            }
            CommandRowButton(
                title: section.action.title,
                systemImage: section.action == .cancel ? "xmark.circle" : "arrow.clockwise",
                identifier: "analysisAction"
            ) {
                perform(section.action)
            }
        } header: {
            SectionHeader(AccessibilityTabText.analysisHeader)
        }
    }
}

/// Postęp analizy: dla VoiceOver jeden element z etykietą stanu i wartością postępu
/// (jak wiersz ładowania z kroku 7, ale z wartością, którą VoiceOver czyta po zmianie).
struct AnalysisProgressRow: View {
    let section: AnalysisSection

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(section.text)
            ProgressView(value: section.progressFraction)
            if let value = section.progressValue {
                Text(value)
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(section.text)
        .accessibilityValue(section.progressValue ?? "")
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("analysisProgress")
    }
}
