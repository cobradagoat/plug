
import Foundation
import UIKit

final class TerminusDeviceDetector {
    static let shared = TerminusDeviceDetector()

    private init() {}

    func detect() -> TerminusDeviceInfo {
        let processInfo = ProcessInfo.processInfo

        let productType = Self.machineIdentifier()
        let build = Self.buildVersion()
        let version = UIDevice.current.systemVersion

        return TerminusDeviceInfo(
            productType: productType,
            build: build,
            osVersion: version,
            architecture: "arm64",
            machineName: UIDevice.current.model
        )
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)

        return withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
    }

    private static func buildVersion() -> String {
        let value = ProcessInfo.processInfo.environment["OS_BUILD_VERSION"]
        if let value, !value.isEmpty {
            return value
        }

        return "Unknown"
    }
}
