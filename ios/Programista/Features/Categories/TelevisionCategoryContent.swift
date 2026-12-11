import ProgramistaKit
import SwiftUI

/// Treść trybu „wg kategorii” na ekranie głównym Telewizji (krok 8; desktop: `TvTab`,
/// „Widok: wg kategorii”) — sekcja „Kategorie” listy ekranu głównego: „Popularne,
/// 3 stacje”, „Sportowe, 2 stacje”. Filtr stacji zakładki (`browser.stationFilter`)
/// ukrywa kategorie bez pasujących stacji i przechodzi do stacji kategorii (jak do stacji
/// dnia w widoku „wg dni”).
///
/// Dalsze poziomy: stacje kategorii (`CategoryStationsScreen`, z przełącznikiem „Pokaż
/// tylko programy na żywo” w kategorii Sport) → dni → programy → szczegóły. Wszystkie to
/// łącza z celem w postaci widoku: ta treść leży w liście ekranu wspólnego, gdzie
/// `navigationDestination` nie działa, a cały przepływ używa jednego rodzaju łączy.
///
/// Model jest jeden na przeglądarkę Telewizji (`CategoryScreensRegistry`), więc kategorie
/// i stan przełącznika przetrwają zmianę widoku.
struct TelevisionCategoryContent: View {
    let browser: ScheduleBrowserModel
    @Environment(AppServices.self) private var services

    init(browser: ScheduleBrowserModel) {
        self.browser = browser
    }

    var body: some View {
        CategoryListSection(
            screens: CategoryScreensRegistry.model(for: browser, context: services.context),
            browser: browser
        )
    }
}

/// Sekcja „Kategorie”: stan wczytywania, błąd z „Spróbuj ponownie”, pusta lista albo wiersze.
private struct CategoryListSection: View {
    let screens: CategoryScreensModel
    let browser: ScheduleBrowserModel
    @Environment(AppServices.self) private var services

    init(screens: CategoryScreensModel, browser: ScheduleBrowserModel) {
        self.screens = screens
        self.browser = browser
    }

    var body: some View {
        let state = screens.categories.state
        let rows = screens.categoryRows(filter: browser.stationFilter)
        Section {
            if state.phase == .idle || state.isLoading {
                LoadingRow(text: UIText.loadingCategories)
            } else if let error = state.error {
                Text(UIText.errorDetails(error.message))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("errorText")
                RetryButton {
                    Task { await screens.load() }
                }
            } else if let message = state.emptyMessage {
                Text(message)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("emptyText")
            }
            ForEach(rows) { row in
                NavigationLink {
                    CategoryStationsScreen(
                        model: screens.makeStations(category: row.category),
                        initialFilter: browser.stationFilter
                    )
                } label: {
                    CategoryRowLabel(row: row)
                }
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityIdentifier(CategoryScreensModel.focusID(row))
            }
            if state.phase == .loaded, rows.isEmpty {
                // Filtr stacji nie pasuje do żadnej stacji w żadnej kategorii.
                Text(UIText.noStations)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("emptyText")
            }
        } header: {
            // Nagłówek jest zawsze na liście w tym trybie, więc tu startuje wczytanie
            // (sekcje listy nie mają własnego „pojawienia się”).
            SectionHeader(CategoryText.categoriesHeader)
                .task {
                    await screens.loadIfNeeded()
                }
                .onChange(of: services.context.favoritesRevision) {
                    Task { await screens.refreshIfNeeded() }
                }
                .onChange(of: browser.stations.isLoading) { _, loading in
                    // „Odśwież” ekranu głównego (przycisk, pociągnięcie, menu) w tym trybie
                    // odświeża też kategorie, jak `TvTab.refresh` na desktopie. Tak samo ciche
                    // wczytanie list po aktualizacji dostawców albo wyczyszczeniu cache.
                    if loading, browser.viewMode == .byCategory {
                        Task { await screens.browserReloadStarted() }
                    }
                }
        }
    }
}

/// Wiersz kategorii na ekranie: nazwa i liczba stacji pod nią (VoiceOver czyta etykietę
/// z pakietu: „Sportowe, 2 stacje”).
private struct CategoryRowLabel: View {
    let row: CategoryRow

    init(row: CategoryRow) {
        self.row = row
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.category.name)
            Text(CategoryText.stationCount(row.stationCount))
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}
