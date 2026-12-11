import ProgramistaKit
import SwiftUI

/// Pełny tekst licencji MIT oryginału — dosłownie plik `LICENSE` repozytorium
/// (`LicenseCatalog.programistaMIT`, test pakietu porównuje go z plikiem). Akapit to
/// jeden element VoiceOver (wiersze akapitu złączone, słowa bez zmian).
struct LicenseTextScreen: View {
    var body: some View {
        List {
            Section {
                ForEach(Array(LicenseCatalog.programistaParagraphs.enumerated()), id: \.offset) { item in
                    ParagraphRow(text: item.element)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle(AboutText.programistaLicenseTitle)
        .navigationBarTitleDisplayMode(.inline)
        .screenToolbar(refresh: nil)
    }
}

/// Polityka prywatności dla iOS (`PrivacyPolicy` w pakiecie, ten sam tekst
/// w `docs/ios/polityka-prywatnosci.md`; od 0.1.1 z adresem kontaktowym administratora). Sekcje z nagłówkami
/// (pokrętło VoiceOver „Nagłówki”), każde zdanie osobnym elementem.
struct PrivacyPolicyScreen: View {
    var body: some View {
        List {
            Section {
                ParagraphRow(text: PrivacyPolicy.updated)
            }
            ForEach(PrivacyPolicy.sections) { section in
                Section {
                    ForEach(section.sentences, id: \.self) { sentence in
                        ParagraphRow(text: sentence)
                    }
                } header: {
                    SectionHeader(section.title)
                }
            }
        }
        .navigationTitle(AboutText.privacyTitle)
        .navigationBarTitleDisplayMode(.inline)
        .screenToolbar(refresh: nil)
    }
}

/// Podgląd pliku logu: podsumowanie („Liczba wierszy: 12.” albo „Końcówka pliku: 300
/// z 1250 wierszy.”) i wiersze logu, każdy osobnym elementem VoiceOver.
struct LogViewerScreen: View {
    @State private var model: LogViewerModel

    init(model: LogViewerModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            LoadStateSection(state: model.state, loadingText: UIText.loading) {
                Task { await model.load() }
            }
            if let preview = model.state.value {
                Section {
                    ParagraphRow(text: preview.summary)
                        .accessibilityIdentifier("logSummary")
                }
                Section {
                    ForEach(preview.lines) { line in
                        ParagraphRow(text: line.text)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle(AboutText.logTitle)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.load()
        }
        .screenToolbar(refresh: { _ in
            await model.load()
        })
        .task {
            await model.loadIfNeeded()
        }
    }
}
