import ProgramistaKit
import SwiftUI

/// „Zgłoś błąd lub sugestię” (krok 10; `FeedbackDialog` desktopu, PLAN.md, sekcja 5:
/// zamiennik). Ten sam formularz co w oryginale — kategoria, tytuł, opis, e-mail
/// (opcjonalnie), „Dołącz log” z wyborem pliku logu — i ta sama walidacja („Tytuł jest
/// wymagany.”, potem „Opis jest wymagany.”). „Wyślij” przygotowuje zgłoszenie w moście
/// (`feedback_prepare`) i otwiera systemowy arkusz udostępniania: użytkownik wybiera
/// aplikację i odbiorcę. Nic nie trafia do usługi Sygnalista autora, a aplikacja nie zna
/// żadnego adresu odbiorcy. „Anuluj” desktopu zastępuje przycisk Wstecz i gest
/// „szorowania”.
struct FeedbackScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        FeedbackFormScreen(model: FeedbackFormModel(context: services.context), presentsShareSheet: presentsShareSheet)
    }

    /// W testach interfejsu na atrapie arkusz udostępniania nie jest pokazywany: pliki
    /// z przykładowych odpowiedzi nie istnieją, a arkusz działa poza procesem aplikacji
    /// (nie da się go odczytać w transkrypcie). Arkusz sprawdza lista kontrolna na telefonie.
    private var presentsShareSheet: Bool {
        #if DEBUG
        return !services.launch.usesMock
        #else
        return true
        #endif
    }
}

/// Krok 17 (punkt 76 testu na telefonie: po „Wyślij” bez tytułu komunikat nie został
/// wypowiedziany, a fokus nie przeszedł na pole): pola „Tytuł (wymagane)” i „Opis
/// (wymagane)”; po błędzie walidacji formularz przewija się do pola (lista tworzy wiersze
/// leniwie, więc pole poza ekranem nie mogło dostać fokusu), fokus przechodzi na pole,
/// a ogłoszenie komunikatu czeka, aż VoiceOver przeczyta pole (`focusWillMove`).
struct FeedbackFormScreen: View {
    @State private var model: FeedbackFormModel
    private let presentsShareSheet: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services: AppServices?
    @AccessibilityFocusState private var focusedField: FeedbackFormModel.Field?

    init(model: FeedbackFormModel, presentsShareSheet: Bool) {
        _model = State(initialValue: model)
        self.presentsShareSheet = presentsShareSheet
    }

    var body: some View {
        ScrollViewReader { proxy in
            form(proxy)
        }
        .navigationTitle(UIText.feedbackTitle)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        .screenToolbar(refresh: nil)
        .task {
            await model.loadLogFilesIfNeeded()
        }
    }

    private func form(_ proxy: ScrollViewProxy) -> some View {
        Form {
            Section {
                ParagraphRow(text: FeedbackText.intro)
                    .accessibilityIdentifier("feedbackIntro")
            }
            Section {
                // Krok 20: wybór z menu jak „Widok” i „Odstęp” (`ChoiceMenu`) — `Picker` w stylu
                // `.menu` VoiceOver na iPhonie czytał „…, przycisk przycisk”.
                ChoiceMenu(
                    title: UIText.feedbackKindLabel,
                    values: FeedbackFormModel.kinds,
                    selection: kindBinding,
                    valueTitle: { UIText.feedbackKindName($0) },
                    identifier: "feedbackKind",
                    keepsFocusAfterChoice: true
                )

                VStack(alignment: .leading, spacing: 6) {
                    TextField(FeedbackText.titleField, text: titleBinding)
                        .textInputAutocapitalization(.sentences)
                        .frame(minHeight: 44)
                        .accessibilityFocused($focusedField, equals: .title)
                        .accessibilityHint(Text(validationMessage(for: .title) ?? ""))
                        .accessibilityInputLabels([Text(FeedbackText.titleField), Text(UIText.feedbackTitleField)])
                        .accessibilityIdentifier("feedbackTitle")
                    if let message = validationMessage(for: .title) {
                        FormValidationMessage(text: message)
                    }
                }
                .id(FeedbackFormModel.Field.title)

                VStack(alignment: .leading, spacing: 6) {
                    TextField(FeedbackText.descriptionField, text: descriptionBinding, axis: .vertical)
                        .lineLimit(4...12)
                        .textInputAutocapitalization(.sentences)
                        .frame(minHeight: 44)
                        // Pole wielowierszowe to `UITextView`, który nie dostaje nazwy z tytułu
                        // pola: transkrypt pokazał je bez etykiety, z „Opis” tylko jako wartością.
                        .accessibilityLabel(Text(FeedbackText.descriptionField))
                        .accessibilityFocused($focusedField, equals: .description)
                        .accessibilityHint(Text(validationMessage(for: .description) ?? ""))
                        .accessibilityInputLabels([Text(FeedbackText.descriptionField), Text(UIText.feedbackDescriptionField)])
                        .accessibilityIdentifier("feedbackDescription")
                    if let message = validationMessage(for: .description) {
                        FormValidationMessage(text: message)
                    }
                }
                .id(FeedbackFormModel.Field.description)

                VStack(alignment: .leading, spacing: 6) {
                    TextField(UIText.feedbackEmailField, text: emailBinding)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("feedbackEmail")
                    ParagraphRow(text: FeedbackText.emailNote)
                        .font(.subheadline)
                        .accessibilityIdentifier("feedbackEmailNote")
                }
            } header: {
                SectionHeader(FeedbackText.reportHeader)
            }

            Section {
                Toggle(UIText.feedbackIncludeLog, isOn: includeLogBinding)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("feedbackIncludeLog")
                let logRows = model.logFileRows
                if model.includeLog, logRows.count > 1 {
                    ChoiceMenu(
                        title: FeedbackText.logFilePicker,
                        values: logRows.map(\.id),
                        selection: logFileBinding,
                        valueTitle: { id in logRows.first { $0.id == id }?.label ?? "" },
                        identifier: "feedbackLogFile",
                        keepsFocusAfterChoice: true
                    )
                }
            } header: {
                SectionHeader(FeedbackText.logHeader)
            }

            Section {
                if model.isPreparing {
                    LoadingRow(text: AnnouncementTexts.preparingFeedback)
                } else {
                    if let error = model.state.error {
                        ParagraphRow(text: UIText.errorDetails(error.message))
                            .accessibilityIdentifier("errorText")
                    }
                    CommandRowButton(title: UIText.feedbackSend, systemImage: "paperplane", identifier: "feedbackSend") {
                        send(proxy)
                    }
                }
            }
        }
    }

    // MARK: - Pola

    private var kindBinding: Binding<FeedbackKind> {
        Binding(get: { model.kind }, set: { model.kind = $0 })
    }

    private var titleBinding: Binding<String> {
        Binding(get: { model.title }, set: { model.title = $0 })
    }

    private var descriptionBinding: Binding<String> {
        Binding(get: { model.descriptionText }, set: { model.descriptionText = $0 })
    }

    private var emailBinding: Binding<String> {
        Binding(get: { model.email }, set: { model.email = $0 })
    }

    private var includeLogBinding: Binding<Bool> {
        Binding(get: { model.includeLog }, set: { model.includeLog = $0 })
    }

    private var logFileBinding: Binding<String> {
        Binding(get: { model.selectedLogPath ?? "" }, set: { model.logFile = $0 })
    }

    /// Komunikat walidacji pod polem, które go dotyczy (także podpowiedź VoiceOver pola).
    private func validationMessage(for field: FeedbackFormModel.Field) -> String? {
        model.invalidField == field ? model.validationMessage : nil
    }

    // MARK: - Wysyłka

    /// „Wyślij”: walidacja i przygotowanie w modelu (komunikat walidacji jest ogłaszany),
    /// potem fokus VoiceOver na pole z błędem albo arkusz udostępniania. Po ukończonym
    /// udostępnieniu formularz się zamyka, jak okno desktopu po wysłaniu.
    private func send(_ proxy: ScrollViewProxy) {
        // Krok 17: ogłoszenie walidacji poczeka, aż fokus stanie na polu i VoiceOver je
        // przeczyta — inaczej przeniesienie fokusu przerywało ogłoszenie.
        services?.announcer.focusWillMove(after: .milliseconds(600))
        Task {
            guard let prepared = await model.prepare() else {
                if let field = model.invalidField {
                    moveFocus(to: field, proxy: proxy)
                }
                return
            }
            guard presentsShareSheet else { return }
            let shown = ShareSheetPresenter.present(items: prepared.shareItems) { completed in
                if completed {
                    // Krok 20: arkusz udostępniania się zamyka, a formularz znika — ogłoszenie
                    // „Zgłoszenie przekazano…” czeka na fokus po powrocie (jak po zamknięciu
                    // arkusza „Przypomnienie”).
                    services?.announcer.focusWillMove(after: FocusPlanner.defaultFocusAttempts[0])
                }
                model.shareFinished(completed: completed)
                if completed {
                    dismiss()
                }
            }
            if !shown {
                model.shareUnavailable()
            }
        }
    }

    /// Najpierw przewinięcie do pola (wiersz poza ekranem nie istnieje), potem — z opóźnieniem,
    /// gdy VoiceOver skończy czytać przycisk „Wyślij” — fokus na polu.
    private func moveFocus(to field: FeedbackFormModel.Field, proxy: ScrollViewProxy) {
        proxy.scrollTo(field, anchor: .center)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            focusedField = field
        }
    }
}
