#if DEBUG
import Foundation

/// Planista zadań w tle w pamięci: testy i atrapa interfejsu.
public actor InMemoryBackgroundRefreshScheduler: BackgroundRefreshScheduling {
    /// Bieżące żądanie (jedno na identyfikator, jak w systemie).
    public private(set) var pending: [String: BackgroundRefreshRequest] = [:]
    public private(set) var cancelCount = 0

    public init() {}

    public func submit(_ request: BackgroundRefreshRequest) async throws {
        pending[request.identifier] = request
    }

    public func cancel(identifier: String) async {
        cancelCount += 1
        pending[identifier] = nil
    }

    public var current: BackgroundRefreshRequest? { pending[BackgroundRefreshIdentifiers.task] }
}
#endif
