import Foundation

enum StartupPreparation {
    /// Synchronous disk/GPU preparation must not occupy AppKit's main actor.
    /// Cancellation prevents callers from wiring services after early quit.
    static func run(_ operation: @escaping @Sendable () -> Void) async throws {
        try Task.checkCancellation()
        await Task.detached(priority: .userInitiated, operation: operation).value
        try Task.checkCancellation()
    }
}
