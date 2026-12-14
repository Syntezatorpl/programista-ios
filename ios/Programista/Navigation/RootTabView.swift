import ProgramistaKit
import SwiftUI

/// Pasek pięciu zakładek; treść każdej zakładki jest w `Features/<Funkcja>/<Nazwa>Tab.swift`.
///
/// Zakładka udogodnień ma na pasku krótki napis „Udogodnienia”, a dla VoiceOver
/// i Sterowania głosem pełną nazwę zakładki desktopu „Programy TV z udogodnieniami”
/// (`AppTab.accessibility`). Ustawia ją API zakładek SwiftUI (`Tab` z `accessibilityLabel`),
/// bo w iOS 26 przyciski paska ignorują etykietę ustawioną z UIKit; `TabBarAccessibility`
/// ustawia ją dodatkowo na elementach systemowego paska. Teksty są literałami, bo API przyjmuje
/// zasoby tekstowe — muszą być równe `AppTab.accessibilityLabel` i `userInputLabels`.
///
/// Na iPadzie aplikacja działa w tym samym układzie (zob. `docs/ios/voiceover-checklist.md`).
///
/// Analiza udogodnień biegnie od startu aplikacji; jej ogłoszenia VoiceOver są włączone tylko
/// wtedy, gdy wybrana jest zakładka udogodnień.
struct RootTabView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        @Bindable var services = services
        tabs
            .onChange(of: services.selectedTab) { _, tab in
                services.accessibility.announcesWork = tab == .accessibility
            }
            // Arkusz „Przypomnienie” (z opcji wiersza, szczegółów i listy przypomnień) i okno po
            // pierwszej odmowie zgody na powiadomienia (`docs/ios/powiadomienia.md`) — jedne na
            // aplikację, nad wszystkimi zakładkami. Po zamknięciu arkusza albo okna fokus
            // VoiceOver wraca na element, z którego je otwarto, a ogłoszenie wyniku czeka na to
            // (`AppServices.overlayClosed`); system stawiałby fokus na górze ekranu („Wróć”).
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

    private var tabs: some View {
        @Bindable var services = services
        return TabView(selection: $services.selectedTab) {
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
    }
}

/// Napis i ikona zakładki. Ikona jest tylko dodatkiem: nazwę niesie napis.
struct AppTabLabel: View {
    let tab: AppTab

    var body: some View {
        Label(tab.title, systemImage: tab.symbolName)
    }
}
