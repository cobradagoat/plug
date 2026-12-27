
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
        .init(productType: "iPad16,1", build: "24B156", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPad mini (A17 Pro)"),
        .init(productType: "iPhone12,1", build: "24B156", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPhone 11"),
        .init(productType: "iPhone12,3", build: "24B156", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPhone 11 Pro"),
        .init(productType: "iPhone12,8", build: "24A446", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPhone SE (2nd generation)"),
        .init(productType: "iPhone12,8", build: "24B156", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPhone SE (2nd generation)"),
        .init(productType: "iPhone17,5", build: "24A446", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPhone 16e"),
        .init(productType: "iPhone19,2", build: "24A446", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPhone 18 Pro"),
        .init(productType: "iPhone19,4", build: "24A94425", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPhone Duo"),
        .init(productType: "iPhone19,4", build: "24C65", minimumOS: "27.0", maximumOS: "27.2.1", architecture: "arm64", displayName: "iPhone Duo")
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
