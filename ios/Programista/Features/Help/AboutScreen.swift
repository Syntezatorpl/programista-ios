import ProgramistaKit
import SwiftUI

/// „O programie” (krok 10) — zamiennik „Sprawdź aktualizacje programu…” desktopu
/// (PLAN.md, sekcja 5: iOS nie pozwala aplikacji instalować własnych aktualizacji):
/// - nazwa i informacja o porcie (od 0.1.1 bez „nieoficjalny” — zgoda autora, PLAN.md 6.4);
/// - wersje: aplikacja (Info.plist), rdzeń z wersji desktop i Python (`diagnostics`),
///   paczki dostawców (`services.maintenance`, ten sam stan co „Aktualizuj dostawców”);
/// - autor oryginału, autor aplikacji na iOS z informacją o Claude (0.1.1) i podziękowania;
/// - licencje: pełny tekst MIT oryginału (plik `LICENSE`), Python, BeeWare, biblioteki;
/// - plik logu: podgląd i udostępnianie (PLAN.md, sekcja 5: „Logi w pliku → 1:1, plus
///   podgląd i udostępnianie”);
/// - polityka prywatności dostosowana do iOS.
struct AboutScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        AboutContentScreen(
            model: AboutModel(context: services.context, appVersion: AboutAppInfo.version, appBuild: AboutAppInfo.build),
            maintenance: services.maintenance,
            context: services.context
        )
    }
}

/// Wersja i numer kompilacji z Info.plist.
enum AboutAppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    static var build: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }
}

/// Ekrany otwierane z „O programie”. Cele zależą tylko od wartości trasy.
enum AboutRoute: Hashable {
    case license
    case privacy
    case log(path: String)
}

struct AboutContentScreen: View {
    @State private var model: AboutModel
    let maintenance: MaintenanceModel
    let context: ModelContext

    init(model: AboutModel, maintenance: MaintenanceModel, context: ModelContext) {
        _model = State(initialValue: model)
        self.maintenance = maintenance
        self.context = context
    }

    var body: some View {
        List {
            Section {
                ScreenHeading(text: AboutText.appName)
                ParagraphRow(text: AboutText.portNote)
            }
            Section {
                ForEach(model.versionRows) { row in
                    ParagraphRow(text: row.text)
                        .accessibilityIdentifier("wersja:\(row.id)")
                }
                if let error = model.diagnostics.error {
                    ParagraphRow(text: UIText.errorDetails(error.message))
                        .accessibilityIdentifier("errorText")
                    RetryButton {
                        Task { await model.load() }
                    }
                }
            } header: {
                SectionHeader(AboutText.versionsHeader)
            }
            Section {
                packRows
                ParagraphRow(text: AboutText.packsNote)
            } header: {
                SectionHeader(AboutText.packsHeader)
            }
            Section {
                ParagraphRow(text: AboutText.updatesNote)
                    .accessibilityIdentifier("updatesNote")
            }
            Section {
                ParagraphRow(text: AboutText.author)
                ParagraphRow(text: AboutText.iosAuthor)
                ParagraphRow(text: AboutText.thanksAuthor)
                ParagraphRow(text: AboutText.thanksBeeWare)
            } header: {
                SectionHeader(AboutText.authorHeader)
            }
            Section {
                NavigationLink(value: AboutRoute.license) {
                    LinkRowText(text: AboutText.programistaLicenseRow)
                }
                .accessibilityIdentifier("licenseRow")
                ForEach(LicenseCatalog.components) { component in
                    ParagraphRow(text: component.accessibilityLabel)
                }
                ParagraphRow(text: AboutText.licensesNote)
                ParagraphRow(text: AboutText.providersLicenseNote)
            } header: {
                SectionHeader(AboutText.licensesHeader)
            }
            Section {
                logRows
            } header: {
                SectionHeader(AboutText.logHeader)
            }
            Section {
                NavigationLink(value: AboutRoute.privacy) {
                    LinkRowText(text: AboutText.privacyRow)
                }
                .accessibilityIdentifier("privacyRow")
            }
        }
        .navigationTitle(AboutText.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await reload()
        }
        .screenToolbar(refresh: { _ in
            await reload()
        })
        .navigationDestination(for: AboutRoute.self) { route in
            destination(route)
        }
        .task {
            await model.loadIfNeeded()
            await maintenance.loadProvidersStatusIfNeeded()
        }
    }

    @ViewBuilder
    private var packRows: some View {
        let rows = maintenance.providerRows
        if !rows.isEmpty {
            ForEach(rows) { row in
                ParagraphRow(text: row.accessibilityLabel)
                    .accessibilityIdentifier("paczka:\(row.id.rawValue)")
            }
        } else if maintenance.providers.isLoading {
            LoadingRow(text: UIText.loading)
        } else if let error = maintenance.providers.error {
            ParagraphRow(text: UIText.errorDetails(error.message))
        }
    }

    @ViewBuilder
    private var logRows: some View {
        if let log = model.currentLog, let label = model.currentLogLabel {
            ParagraphRow(text: label)
                .accessibilityIdentifier("currentLog")
            NavigationLink(value: AboutRoute.log(path: log.path)) {
                LinkRowText(text: AboutText.showLog)
            }
            .accessibilityIdentifier("showLog")
            CommandRowButton(title: AboutText.shareLog, systemImage: "square.and.arrow.up", identifier: "shareLog") {
                ShareSheetPresenter.present(items: [URL(fileURLWithPath: log.path)])
            }
        } else if model.logFiles.isLoading {
            LoadingRow(text: UIText.loading)
        } else if let error = model.logFiles.error {
            ParagraphRow(text: UIText.errorDetails(error.message))
        } else if model.logFiles.phase == .loaded {
            ParagraphRow(text: AboutText.noLog)
        }
    }

    @ViewBuilder
    private func destination(_ route: AboutRoute) -> some View {
        switch route {
        case .license:
            LicenseTextScreen()
        case .privacy:
            PrivacyPolicyScreen()
        case .log(let path):
            LogViewerScreen(model: LogViewerModel(path: path, context: context))
        }
    }

    /// „Odśwież”: wersje, plik logu i stan paczek (bez sieci).
    private func reload() async {
        await model.load()
        await maintenance.loadProvidersStatus()
    }
}
