#if DEBUG
import Foundation

/// Odpowiedź atrapy na jedno wywołanie.
public enum MockResponse: Sendable {
    /// Przykładowa odpowiedź z pliku, np. `list_sources--radio.json`.
    case fixture(String)
    /// Odpowiedź `{"ok": true, "result": <JSON>}`.
    case resultJSON(Data)
    /// Odpowiedź z błędem mostu.
    case error(BridgeError)
    /// Dowolne bajty odpowiedzi (np. uszkodzony JSON).
    case raw(Data)
    /// Wywołanie nie dochodzi do mostu: transport rzuca ten błąd.
    case transportFailure(BridgeError)

    /// Odpowiedź z wynikiem zbudowanym z typu Swift.
    public static func result<Value: Encodable>(_ value: Value) throws -> MockResponse {
        .resultJSON(try BridgeCoding.makeEncoder().encode(value))
    }
}

/// Bramka wstrzymująca jedno wywołanie atrapy, dopóki test jej nie otworzy.
/// Pozwala deterministycznie ustawić kolejność odpowiedzi (wyścigi, anulowanie).
public actor MockGate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []
    private var arrived = false

    public init() {}

    /// Przepuszcza wstrzymane wywołanie.
    public func open() {
        isOpen = true
        let continuations = waiting
        waiting = []
        continuations.forEach { $0.resume() }
    }

    /// Czeka, aż wywołanie dotrze do bramki.
    public func waitForArrival() async {
        if arrived { return }
        await withCheckedContinuation { continuation in
            arrivalWaiters.append(continuation)
        }
    }

    func pass() async {
        arrived = true
        let waiters = arrivalWaiters
        arrivalWaiters = []
        waiters.forEach { $0.resume() }
        if isOpen { return }
        await withCheckedContinuation { continuation in
            waiting.append(continuation)
        }
    }
}

/// Transport-atrapa zasilany przykładowymi odpowiedziami. Domyślnie dla każdego
/// wywołania wybiera najlepiej pasujący przykład (`FixtureCatalog.bestMatch`);
/// testy mogą ustawić kolejkę odpowiedzi, odpowiedź domyślną metody, opóźnienie,
/// błąd i bramki. Zapisuje wszystkie wywołania z argumentami.
public actor MockTransport: BridgeTransport {
    public struct Call: Sendable, Hashable {
        public let method: String
        public let arguments: JSONValue
    }

    private struct Planned: Sendable {
        var response: MockResponse
        var delay: Duration?
        var gate: MockGate?
    }

    public let catalog: FixtureCatalog
    public private(set) var calls: [Call] = []
    private var queues: [String: [Planned]] = [:]
    private var defaults: [String: MockResponse] = [:]
    private var delays: [String: Duration] = [:]
    private var pendingGates: [String: [MockGate]] = [:]
    /// Opóźnienie każdej odpowiedzi (domyślnie brak).
    private var defaultDelay: Duration = .zero
    /// Uśpienie zamiast `Task.sleep` (testy); `nil` — `Task.sleep`.
    private let sleep: (@Sendable (Duration) async throws -> Void)?

    public init(
        catalog: FixtureCatalog,
        sleep: (@Sendable (Duration) async throws -> Void)? = nil
    ) {
        self.catalog = catalog
        self.sleep = sleep
    }

    // MARK: konfiguracja

    /// Dokłada odpowiedź na koniec kolejki metody; kolejka ma pierwszeństwo przed resztą.
    public func enqueue(_ method: BridgeMethod, _ response: MockResponse, delay: Duration? = nil, gate: MockGate? = nil) {
        queues[method.rawValue, default: []].append(Planned(response: response, delay: delay, gate: gate))
    }

    /// Odpowiedź metody, gdy kolejka jest pusta (zamiast dopasowania przykładu).
    public func setDefault(_ method: BridgeMethod, _ response: MockResponse?) {
        defaults[method.rawValue] = response
    }

    /// Opóźnienie odpowiedzi danej metody.
    public func setDelay(_ delay: Duration?, for method: BridgeMethod) {
        delays[method.rawValue] = delay
    }

    public func setDefaultDelay(_ delay: Duration) {
        defaultDelay = delay
    }

    /// Wstrzymuje następne wywołanie metody na zwróconej bramce.
    public func holdNext(_ method: BridgeMethod) -> MockGate {
        let gate = MockGate()
        pendingGates[method.rawValue, default: []].append(gate)
        return gate
    }

    public func calls(of method: BridgeMethod) -> [Call] {
        calls.filter { $0.method == method.rawValue }
    }

    public func callCount(of method: BridgeMethod) -> Int {
        calls(of: method).count
    }

    public func clearCalls() {
        calls = []
    }

    // MARK: BridgeTransport

    public func call(method: String, arguments: Data) async throws -> Data {
        let parsed = (try? JSONValue(data: arguments)) ?? .null
        calls.append(Call(method: method, arguments: parsed))

        var planned: Planned
        if var queue = queues[method], !queue.isEmpty {
            planned = queue.removeFirst()
            queues[method] = queue
        } else if let response = defaults[method] {
            planned = Planned(response: response)
        } else if let entry = catalog.bestMatch(method: method, arguments: parsed) {
            planned = Planned(response: .fixture(entry.file))
        } else {
            planned = Planned(response: .error(BridgeError(
                code: .unknownMethod, message: "Nieznana metoda mostu: „\(method)”."
            )))
        }
        if planned.gate == nil, var gates = pendingGates[method], !gates.isEmpty {
            planned.gate = gates.removeFirst()
            pendingGates[method] = gates
        }

        // Odpowiedź jest wybrana przed czekaniem, więc kolejność kolejki odpowiada
        // kolejności wywołań, a nie kolejności otwierania bramek.
        if let gate = planned.gate {
            await gate.pass()
        }
        let delay = planned.delay ?? delays[method] ?? defaultDelay
        if delay > .zero {
            // Jak most Pythona: rozpoczętego wywołania nie da się przerwać. `Task.sleep` wprost,
            // nie przez domknięcie domyślne: wywołanie zapisanego domknięcia asynchronicznego
            // w anulowanym zadaniu kończyło się w testach pakietu (Swift 6.3.2) błędem
            // „freed pointer was not the last allocation”, zależnie od układu modułu testów.
            if let sleep {
                try? await sleep(delay)
            } else {
                try? await Task.sleep(for: delay)
            }
        }
        return try render(planned.response, method: method)
    }

    private func render(_ response: MockResponse, method: String) throws -> Data {
        switch response {
        case .fixture(let file):
            guard let entry = catalog.entry(named: file) else {
                throw BridgeError(code: .transport, message: "Brak przykładowej odpowiedzi „\(file)”.")
            }
            return entry.response
        case .resultJSON(let data):
            return BridgeCoding.successResponse(resultJSON: data)
        case .error(let error):
            return try BridgeCoding.errorResponse(error)
        case .raw(let data):
            return data
        case .transportFailure(let error):
            throw error
        }
    }
}

/// Zaplecze-atrapa: typowane metody `Backend` nad `MockTransport`, czyli ten sam kod
/// kodowania i dekodowania co w prawdziwym zapleczu.
public struct MockBackend: TransportBackend {
    public let mock: MockTransport

    public var transport: any BridgeTransport { mock }

    public init(_ mock: MockTransport) {
        self.mock = mock
    }

    public init(
        catalog: FixtureCatalog,
        sleep: (@Sendable (Duration) async throws -> Void)? = nil
    ) {
        self.mock = MockTransport(catalog: catalog, sleep: sleep)
    }
}

extension BridgeCoding {
    /// Cała odpowiedź z wynikiem (do budowania odpowiedzi atrapy).
    public static func successResponse(resultJSON: Data) -> Data {
        Data("{\"ok\":true,\"result\":".utf8) + resultJSON + Data("}".utf8)
    }

    /// Cała odpowiedź z błędem.
    public static func errorResponse(_ error: BridgeError) throws -> Data {
        try makeEncoder().encode(ErrorResponse(ok: false, error: BridgeErrorPayload(error)))
    }

    /// Odpowiedź z polem `result` zmienionym przez `edit`. Bez zmian, gdy odpowiedź nie ma
    /// wyniku albo `edit` zwraca `false`.
    static func editingResult(_ data: Data, _ edit: (inout [String: JSONValue]) -> Bool) -> Data {
        guard let response = try? JSONValue(data: data),
              case .object(var envelope) = response,
              case .object(var result)? = envelope["result"],
              edit(&result)
        else {
            return data
        }
        envelope["result"] = .object(result)
        return (try? JSONValue.object(envelope).data()) ?? data
    }

    private struct ErrorResponse: Encodable {
        let ok: Bool
        let error: BridgeErrorPayload
    }
}
#endif
