
import Foundation

protocol TerminusBackend: AnyObject {
    var name: String { get }
    var isAvailable: Bool { get }

    func initialize(
        profile: TerminusDeviceProfile
    ) async throws

    func shutdown() async
}

enum TerminusBackendError: LocalizedError {
    case unavailable
    case unsupportedProfile
    case initializationFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "The Terminus backend is not connected."
        case .unsupportedProfile:
            return "The selected device profile is unsupported."
        case .initializationFailed(let reason):
            return reason
        }
    }
}

final class TerminusBackendManager {
    static let shared = TerminusBackendManager()

    private var backend: TerminusBackend?

    private init() {}

    var backendName: String {
        backend?.name ?? "Not connected"
    }

    var isAvailable: Bool {
        backend?.isAvailable ?? false
    }

    func register(_ backend: TerminusBackend) {
        self.backend = backend
    }

    func initialize(
        profile: TerminusDeviceProfile
    ) async throws {
        guard let backend, backend.isAvailable else {
            throw TerminusBackendError.unavailable
        }

        try await backend.initialize(profile: profile)
    }

    func shutdown() async {
        await backend?.shutdown()
    }
}
