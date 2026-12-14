import ProgramistaKit
import SwiftUI

/// Lista dni widoku „wg dni” (Telewizja, Radio, Ulubione, udogodnienia): „Pokaż wcześniejsze
/// dni”, stan listy i wiersze dni pod nagłówkiem „Dni”.
struct DayListSections: View {
    let browser: ScheduleBrowserModel
    let focus: AccessibilityFocusState<String?>.Binding
    /// „Spróbuj ponownie” po błędzie listy dni.
    let retry: () -> Void

    var body: some View {
        EarlierDaysSection(
            isShown: browser.showsEarlierDaysButton, isLoading: browser.isLoadingEarlierDays, focus: focus
        ) {
            Task { await browser.loadEarlierDays() }
        }
        LoadStateSection(state: browser.days, loadingText: AnnouncementTexts.loadingDays, retry: retry)
        let rows = browser.dayRows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    DayRowView(row: row, route: DayRoute(day: row.day))
                        .accessibilityFocused(focus, equals: ScheduleBrowserModel.focusID(row.day))
                }
            } header: {
                SectionHeader(ShellText.daysHeader)
            }
        }
    }
}
