
import Foundation

enum TerminusStatus: String, Codable {
    case supported
    case unsupported
    case profileMissing
    case backendUnavailable
    case notChecked
}

struct TerminusDeviceProfile: Codable, Identifiable, Hashable {
    var id: String { "\(productType)-\(build)" }

    let productType: String
    let build: String
    let minimumOS: String
    let maximumOS: String
    let architecture: String
    let displayName: String

    static let publishedProfiles: [TerminusDeviceProfile] = [
        .init(
            productType: "iPad16,1",
            build: "24B156",
            minimumOS: "27.0",
            maximumOS: "27.2.1",
            architecture: "arm64",
            displayName: "iPad mini (A17 Pro)"
        ),
        .init(
            productType: "iPhone12,8",
            build: "24B156",
            minimumOS: "27.0",
            maximumOS: "27.2.1",
            architecture: "arm64",
            displayName: "iPhone SE (2nd generation)"
        ),
        .init(
            productType: "iPhone19,2",
            build: "24A446",
            minimumOS: "27.0",
            maximumOS: "27.2.1",
            architecture: "arm64",
            displayName: "iPhone 18 Pro"
        )
    ]
}

struct TerminusDeviceInfo {
    let productType: String
    let build: String
    let osVersion: String
    let architecture: String
    let machineName: String
}

struct TerminusCompatibility {
    let status: TerminusStatus
    let device: TerminusDeviceInfo
    let profile: TerminusDeviceProfile?
    let message: String

    var isProfileSupported: Bool {
        status == .supported
    }
}
