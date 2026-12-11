import Foundation

/// Atrapa warstwy C do kontroli na Linuksie: błąd startu, wolne wywołania,
/// dowolne odpowiedzi i zapis, na jakim wątku wykonano wywołanie.
final class FakeEngine: PythonEngine, @unchecked Sendable {
    typealias Responder = @Sendable (_ method: String, _ arguments: String) -> String?

    private let lock = NSLock()
    private let startError: String?
    private let delays: [String: TimeInterval]
    private let responder: Responder
    private var startCount = 0
    private var log: [(method: String, arguments: String)] = []
    private var onMain = 0

    init(startError: String? = nil, delays: [String: TimeInterval] = [:], responder: @escaping Responder = FakeEngine.ok) {
        self.startError = startError
        self.delays = delays
        self.responder = responder
    }

    static let ok: Responder = { _, _ in #"{"ok": true, "result": {}}"# }

    var starts: Int {
        lock.lock()
        defer { lock.unlock() }
        return startCount
    }

    var methods: [String] {
        lock.lock()
        defer { lock.unlock() }
        return log.map(\.method)
    }

    func arguments(of method: String) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return log.filter { $0.method == method }.map(\.arguments)
    }

    var callsOnMainThread: Int {
        lock.lock()
        defer { lock.unlock() }
        return onMain
    }

    func start(resourcePath: String, pycachePath: String?) -> String? {
        lock.lock()
        startCount += 1
        if Thread.isMainThread { onMain += 1 }
        lock.unlock()
        Thread.sleep(forTimeInterval: 0.05)
        return startError
    }

    func call(method: String, argumentsJSON: String) -> String? {
        lock.lock()
        log.append((method, argumentsJSON))
        if Thread.isMainThread { onMain += 1 }
        lock.unlock()
        if let delay = delays[method] {
            Thread.sleep(forTimeInterval: delay)
        }
        return responder(method, argumentsJSON)
    }
}
