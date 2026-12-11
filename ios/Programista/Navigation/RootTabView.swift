import ProgramistaKit
import SwiftUI

/// Pasek pięciu zakładek (PLAN.md, sekcja 5). Plik wspólny — kroki 8–10 go nie zmieniają:
/// treść każdej zakładki jest w `Features/<Funkcja>/<Nazwa>Tab.swift`.
///
/// Zakładka udogodnień ma na pasku krótki napis „Udogodnienia”, a dla VoiceOver
/// i Sterowania głosem pełną nazwę zakładki desktopu „Programy TV z udogodnieniami”
/// (`AppTab.accessibility`). Od iOS 18 ustawia ją oficjalne API zakładek SwiftUI
/// (`Tab` z `accessibilityLabel`); w iOS 26 przyciski paska ignorują etykietę ustawioną
/// z UIKit (przebiegi 1 i 2 kroku 7). Dla iOS 17 zostaje `tabItem` z poprawką
/// `TabBarAccessibility`. Teksty są literałami, bo API przyjmuje zasoby tekstowe —
/// muszą być równe `AppTab.accessibilityLabel` i `userInputLabels`.
///
/// Na iPadzie aplikacja działa w tym samym układzie (boczny pasek i trzy kolumny — decyzja
/// właściciela, krok 11: `docs/ios/voiceover-checklist.md`, iPad).
///
/// Krok 11: analiza udogodnień biegnie od startu aplikacji; jej ogłoszenia VoiceOver są
/// włączone tylko wtedy, gdy wybrana jest zakładka udogodnień.
struct RootTabView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        @Bindable var services = services
        tabs
            .onChange(of: services.selectedTab) { _, tab in
                services.accessibility.announcesWork = tab == .accessibility
            }
            // Krok 16b: arkusz „Przypomnienie” (z opcji wiersza, szczegółów i listy przypomnień)
            // i okno po pierwszej odmowie zgody na powiadomienia (`docs/ios/powiadomienia.md`,
            // 4.3 i 6.1) — jedne na aplikację, nad wszystkimi zakładkami.
            // Krok 20 (punkty 121–122 trzeciego testu): po zamknięciu arkusza albo okna fokus
            // VoiceOver wraca na element, z którego je otwarto, a ogłoszenie wyniku czeka na to
            // (`AppServices.overlayClosed`); system stawiał fokus na górze ekranu („Wróć”).
            .sheet(item: $services.reminderSheet, onDismiss: {
                services.overlayClosed()
            }) { item in
                ReminderSheet(model: item.model)
            }
            .onChange(of: services.showsNotificationsDeniedAlert) { wasShown, isShown in
                if wasShown, !isShown {
                    services.overlayClosed()
                }
            }
            .alert(ReminderText.deniedAlertTitle, isPresented: $services.showsNotificationsDeniedAlert) {
                Button(ReminderText.openSettings) {
                    NotificationSettingsLink.open()
                }
                Button(ReminderText.notNow, role: .cancel) {}
            } message: {
                Text(ReminderText.deniedAlertMessage)
            }
    }

    @ViewBuilder
    private var tabs: some View {
        @Bindable var services = services
        if #available(iOS 18.0, *) {
            TabView(selection: $services.selectedTab) {
                Tab(value: AppTab.television) {
                    TelevisionTab()
                        .environment(\.appTab, .television)
                } label: {
                    AppTabLabel(tab: .television)
                }
                Tab(value: AppTab.accessibility) {
                    AccessibilityTab()
                        .environment(\.appTab, .accessibility)
                } label: {
                    AppTabLabel(tab: .accessibility)
                }
                .accessibilityLabel("Programy TV z udogodnieniami")
                .accessibilityInputLabels(["Udogodnienia", "Programy TV z udogodnieniami"])
                Tab(value: AppTab.radio) {
                    RadioTab()
                        .environment(\.appTab, .radio)
                } label: {
                    AppTabLabel(tab: .radio)
                }
                Tab(value: AppTab.favorites) {
                    FavoritesTab()
                        .environment(\.appTab, .favorites)
                } label: {
                    AppTabLabel(tab: .favorites)
                }
                Tab(value: AppTab.search) {
                    SearchTab()
                        .environment(\.appTab, .search)
                } label: {
                    AppTabLabel(tab: .search)
                }
            }
            .background {
                TabBarAccessibility(selectedTab: services.selectedTab)
            }
        } else {
            legacyTabView(selection: $services.selectedTab)
        }
    }

    /// iOS 17: `tabItem` i etykiety ustawiane z UIKit (`TabBarAccessibility`).
    private func legacyTabView(selection: Binding<AppTab>) -> some View {
        TabView(selection: selection) {
            TelevisionTab()
                .environment(\.appTab, .television)
                .tabItem { AppTabLabel(tab: .television) }
                .tag(AppTab.television)
            AccessibilityTab()
                .environment(\.appTab, .accessibility)
                .tabItem { AppTabLabel(tab: .accessibility) }
                .tag(AppTab.accessibility)
            RadioTab()
                .environment(\.appTab, .radio)
                .tabItem { AppTabLabel(tab: .radio) }
                .tag(AppTab.radio)
            FavoritesTab()
                .environment(\.appTab, .favorites)
                .tabItem { AppTabLabel(tab: .favorites) }
                .tag(AppTab.favorites)
            SearchTab()
                .environment(\.appTab, .search)
                .tabItem { AppTabLabel(tab: .search) }
                .tag(AppTab.search)
        }
        .background {
            TabBarAccessibility(selectedTab: selection.wrappedValue)
        }
    }
}

/// Napis i ikona zakładki. Ikona jest tylko dodatkiem: nazwę niesie napis.
struct AppTabLabel: View {
    let tab: AppTab

    var body: some View {
        Label(tab.title, systemImage: tab.symbolName)
    }
}
