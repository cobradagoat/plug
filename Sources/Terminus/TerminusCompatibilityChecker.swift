
import Foundation

struct TerminusCompatibilityChecker {
    func check(
        device: TerminusDeviceInfo,
        profiles: [TerminusDeviceProfile] = TerminusDeviceProfile.publishedProfiles
    ) -> TerminusCompatibility {

        let exactProfile = profiles.first(where: {
            $0.productType == device.productType &&
            $0.build == device.build
        })
        let is27Window = version(device.osVersion, isBetween: "27.0", and: "27.2.1") &&
            (device.build.hasPrefix("24A") || device.build.hasPrefix("24B"))
        guard let profile = exactProfile else {
            if is27Window {
                return TerminusCompatibility(
                    status: .supported,
                    device: device,
                    profile: nil,
                    message: "No static profile; KPF derives an exact profile and offsets from this device's kernelcache."
                )
            }
            return TerminusCompatibility(
                status: .profileMissing,
                device: device,
                profile: nil,
                message: "No exact device and build profile is available. Terminus initialization is disabled."
            )
        }

        guard device.architecture == profile.architecture else {
            return TerminusCompatibility(
                status: .unsupported,
                device: device,
                profile: profile,
                message: "The device architecture does not match the profile."
            )
        }

        guard version(device.osVersion, isBetween: profile.minimumOS, and: profile.maximumOS) else {
            return TerminusCompatibility(
                status: .unsupported,
                device: device,
                profile: profile,
                message: "The installed OS version is outside the profile's supported range."
            )
        }

        return TerminusCompatibility(
            status: .supported,
            device: device,
            profile: profile,
            message: "An exact device/build profile was found."
        )
    }

    private func version(
        _ value: String,
        isBetween minimum: String,
        and maximum: String
    ) -> Bool {
        let installed = value.split(separator: ".").compactMap { Int($0) }
        let lower = minimum.split(separator: ".").compactMap { Int($0) }
        let upper = maximum.split(separator: ".").compactMap { Int($0) }

        return compare(installed, lower) != .orderedAscending &&
               compare(installed, upper) != .orderedDescending
    }

    private func compare(
        _ lhs: [Int],
        _ rhs: [Int]
    ) -> ComparisonResult {
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0

            if left < right { return .orderedAscending }
            if left > right { return .orderedDescending }
        }

        return .orderedSame
    }
}
