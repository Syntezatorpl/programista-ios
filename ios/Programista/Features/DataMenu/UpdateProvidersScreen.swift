import ProgramistaKit
import SwiftUI

/// „Aktualizuj dostawców” (Ctrl+U desktopu, krok 10): ekran otwierany z menu „Więcej”.
/// Przy pierwszym pojawieniu się od razu uruchamia aktualizację
/// (`services.maintenance`, wspólny model z ekranem „O programie” i sprawdzeniem przy
/// starcie) i pokazuje to, co desktop pokazuje na pasku stanu, oraz więcej:
/// - stan: „Aktualizowanie dostawców…”, komunikat mostu („Dostawcy są aktualni.”,
///   „Zaktualizowano dostawców: …”) albo błąd z „Spróbuj ponownie”;
/// - co się zmieniło: zaktualizowane paczki z wersjami i błędy ładowania paczek;
/// - wersje wszystkich paczek dostawców.
/// Wynik i błąd są też ogłaszane (model). „Odśwież” i pociągnięcie w dół uruchamiają
/// aktualizację ponownie. Aktualizacja biegnie w zadaniu niezależnym od ekranu: wyjście
/// z ekranu jej nie przerywa, a jej wynik i tak odświeża listy zakładek.
struct UpdateProvidersScreen: View {
    @Environment(AppServices.self) private var services
    @State private var started = false

    var body: some View {
        let maintenance = services.maintenance
        List {
            Section {
                if maintenance.isUpdatingProviders {
                    LoadingRow(text: maintenance.providersMessage ?? UIText.updatingProviders)
                } else if let message = maintenance.providersMessage {
                    ParagraphRow(text: message)
                        .accessibilityIdentifier("updateStatus")
                    if maintenance.updateError != nil {
                        RetryButton {
                            Self.runUpdate(maintenance)
                        }
                    }
                }
            } header: {
                SectionHeader(DataMenuText.statusHeader)
            }
            if !maintenance.isUpdatingProviders {
                let updates = maintenance.updateRows
                if !updates.isEmpty {
                    Section {
                        ForEach(updates) { row in
                            Text(row.accessibilityLabel)
                        }
                    } header: {
                        SectionHeader(DataMenuText.updatedHeader)
                    }
                }
                let loadErrors = maintenance.loadErrorRows
                if !loadErrors.isEmpty {
                    Section {
                        ForEach(loadErrors) { row in
                            ParagraphRow(text: row.accessibilityLabel)
                        }
                    } header: {
                        SectionHeader(DataMenuText.loadErrorsHeader)
                    }
                }
            }
            let packs = maintenance.providerRows
            if !packs.isEmpty {
                Section {
                    ForEach(packs) { row in
                        ParagraphRow(text: row.accessibilityLabel)
                            .accessibilityIdentifier("paczka:\(row.id.rawValue)")
                    }
                } header: {
                    SectionHeader(DataMenuText.packsHeader)
                }
            }
        }
        .navigationTitle(ShellText.updateProviders)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await Task { await maintenance.updateProviders() }.value
        }
        .screenToolbar(refresh: { _ in
            await Task { await maintenance.updateProviders() }.value
        })
        .onAppear {
            guard !started else { return }
            started = true
            Task {
                await maintenance.loadProvidersStatusIfNeeded()
                await maintenance.updateProviders()
            }
        }
    }

    /// Aktualizacja w zadaniu niezależnym od ekranu.
    private static func runUpdate(_ maintenance: MaintenanceModel) {
        Task { await maintenance.updateProviders() }
    }
}
