import Foundation
import Observation

/// Wiersz tekstowy ekranu „O programie”.
public struct AboutRow: Identifiable, Hashable, Sendable {
    public let id: String
    public let text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }
}

/// Ekran „O programie” (krok 10): wersje aplikacji, rdzenia i Pythona (`diagnostics`)
/// oraz plik logu (`log_path`). Stan paczek dostawców daje `MaintenanceModel`.
@MainActor
@Observable
public final class AboutModel {
    /// Wersja aplikacji z Info.plist (`CFBundleShortVersionString`).
    public let appVersion: String
    /// Numer kompilacji z Info.plist (`CFBundleVersion`).
    public let appBuild: String?
    public private(set) var diagnostics: LoadState<Diagnostics> = .idle
    public private(set) var logFiles: LoadState<LogFiles> = .idle

    private let context: ModelContext
    private let diagnosticsRequests = RequestSequence()
    private let logRequests = RequestSequence()

    public init(context: ModelContext, appVersion: String, appBuild: String? = nil) {
        self.context = context
        self.appVersion = appVersion
        self.appBuild = appBuild
    }

    /// Wersje: aplikacja zawsze, rdzeń i Python po wczytaniu diagnostyki.
    public var versionRows: [AboutRow] {
        var rows = [AboutRow(id: "aplikacja", text: AboutText.appVersionRow(version: appVersion, build: appBuild))]
        if let diagnostics = diagnostics.value {
            rows.append(AboutRow(id: "rdzen", text: AboutText.coreVersionRow(diagnostics.app.coreVersion)))
            rows.append(AboutRow(id: "python", text: AboutText.pythonRow(diagnostics.python.pythonVersion)))
        }
        return rows
    }

    /// Plik logu bieżącego uruchomienia (a bez niego najnowszy z listy).
    public var currentLog: LogFileInfo? {
        guard let files = logFiles.value else { return nil }
        return files.files.first(where: { $0.path == files.logFile }) ?? files.files.first
    }

    /// „Bieżący log: Dziś, wtorek, 8 grudnia, 12:00”.
    public var currentLogLabel: String? {
        currentLog.map { AboutText.currentLogRow(LogFileRow(file: $0, today: context.today()).label) }
    }

    /// Wczytanie przy pierwszym pojawieniu się ekranu (bez sieci, bez ogłoszeń startu).
    public func loadIfNeeded() async {
        if diagnostics.phase == .idle {
            await loadDiagnostics()
        }
        if logFiles.phase == .idle {
            await loadLogFiles()
        }
    }

    /// Ponowne wczytanie („Odśwież”, „Spróbuj ponownie”).
    public func load() async {
        await loadDiagnostics()
        await loadLogFiles()
    }

    private func loadDiagnostics() async {
        let request = diagnosticsRequests.begin()
        diagnostics = diagnostics.startingLoad()
        let backend = context.backend
        let outcome = await context.run(diagnosticsRequests, request, startAnnouncement: nil) {
            try await backend.diagnostics()
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { diagnostics = diagnostics.cancellingLoad() }
        case .failure(let error, _):
            diagnostics = diagnostics.failing(with: error)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let result, _):
            diagnostics = .loaded(result)
        }
    }

    private func loadLogFiles() async {
        let request = logRequests.begin()
        logFiles = logFiles.startingLoad()
        let backend = context.backend
        let outcome = await context.run(logRequests, request, startAnnouncement: nil) {
            try await backend.logPath()
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { logFiles = logFiles.cancellingLoad() }
        case .failure(let error, _):
            logFiles = logFiles.failing(with: error)
        case .success(let files, _):
            logFiles = .loaded(files)
        }
    }
}

/// Wiersz podglądu logu.
public struct LogLine: Identifiable, Hashable, Sendable {
    /// Numer wiersza w pliku (od 1, bez pustych wierszy).
    public let id: Int
    public let text: String

    public init(id: Int, text: String) {
        self.id = id
        self.text = text
    }
}

/// Podgląd pliku logu: końcówka pliku, wiersz po wierszu (każdy osobnym elementem
/// VoiceOver), bez pustych wierszy. Plik ma do 1 MB, więc lista ma limit wierszy.
public struct LogPreview: Hashable, Sendable {
    public static let defaultMaxLines = 300

    public let lines: [LogLine]
    /// Liczba niepustych wierszy w pliku.
    public let totalLines: Int

    public init(lines: [LogLine], totalLines: Int) {
        self.lines = lines
        self.totalLines = totalLines
    }

    public var isTruncated: Bool { lines.count < totalLines }

    /// „Liczba wierszy: 12.” albo „Końcówka pliku: 300 z 1250 wierszy.”.
    public var summary: String {
        AboutText.logSummary(shown: lines.count, total: totalLines)
    }

    public static func make(text: String, maxLines: Int = defaultMaxLines) -> LogPreview {
        let all = text.replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let shown = all.suffix(max(0, maxLines))
        let first = all.count - shown.count
        let lines = shown.enumerated().map { LogLine(id: first + $0.offset + 1, text: $0.element) }
        return LogPreview(lines: lines, totalLines: all.count)
    }
}

/// Ekran podglądu pliku logu (krok 10, ekran „O programie”).
@MainActor
@Observable
public final class LogViewerModel {
    public let path: String
    public private(set) var state: LoadState<LogPreview> = .idle

    private let context: ModelContext
    private let read: @Sendable (String) throws -> String
    private let requests = RequestSequence()

    /// `read` — odczyt pliku (w testach podmieniany).
    public init(
        path: String,
        context: ModelContext,
        read: @escaping @Sendable (String) throws -> String = { try LogViewerModel.readFile($0) }
    ) {
        self.path = path
        self.context = context
        self.read = read
    }

    /// Odczyt pliku jako UTF-8 (niepoprawne bajty zamieniane, nie przerywają odczytu).
    public nonisolated static func readFile(_ path: String) throws -> String {
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        return String(decoding: data, as: UTF8.self)
    }

    public func loadIfNeeded() async {
        guard state.phase == .idle else { return }
        await load()
    }

    /// Wczytuje końcówkę pliku poza wątkiem głównym i ogłasza liczbę wierszy.
    public func load() async {
        let request = requests.begin()
        state = state.startingLoad()
        let path = self.path
        let read = self.read
        let outcome = await context.run(requests, request, startAnnouncement: nil) { () async throws -> LogPreview in
            let text: String
            do {
                text = try read(path)
            } catch {
                throw BridgeError(code: .io, message: AboutText.logReadError, details: "\(error)")
            }
            return LogPreview.make(text: text)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { state = state.cancellingLoad() }
        case .failure(let error, _):
            state = state.failing(with: error)
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let preview, _):
            if preview.lines.isEmpty {
                state = .empty(message: AboutText.logEmpty)
                context.announce(.finished(AboutText.logEmpty))
            } else {
                state = .loaded(preview)
                context.announce(.finished(AnnouncementTexts.loaded(preview.lines.count, .line, emptyText: AboutText.logEmpty)))
            }
        }
    }
}
