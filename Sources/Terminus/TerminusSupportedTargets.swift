import Foundation

struct TerminusSupportedTarget: Identifiable, Hashable {
    let identifier: String
    let deviceName: String
    let machine: String
    let build: String

    var id: String {
        "\(machine)-\(build)"
    }

    static let all: [TerminusSupportedTarget] = [
        .init(
            identifier: "iphone12,1-24B156",
            deviceName: "iPhone 11",
            machine: "iPhone12,1",
            build: "24B156"
        ),
        .init(
            identifier: "iphone12,3-24B156",
            deviceName: "iPhone 11 Pro",
            machine: "iPhone12,3",
            build: "24B156"
        ),
        .init(
            identifier: "iphone12,8-24B156",
            deviceName: "iPhone SE (2nd generation)",
            machine: "iPhone12,8",
            build: "24B156"
        ),
        .init(
            identifier: "iphone12,8-24A446",
            deviceName: "iPhone SE (2nd generation)",
            machine: "iPhone12,8",
            build: "24A446"
        ),
        .init(
            identifier: "ipad16,1-24B156",
            deviceName: "iPad mini (A17 Pro)",
            machine: "iPad16,1",
            build: "24B156"
        ),
        .init(
            identifier: "iphone19,2-24A446",
            deviceName: "iPhone 18 Pro",
            machine: "iPhone19,2",
            build: "24A446"
        ),
        .init(
            identifier: "iphone19,4-24A94425",
            deviceName: "iPhone Duo",
            machine: "iPhone19,4",
            build: "24A94425"
        ),
        .init(
            identifier: "iphone19,4-24C65",
            deviceName: "iPhone Duo",
            machine: "iPhone19,4",
            build: "24C65"
        )
    ]

    static func find(
        machine: String,
        build: String
    ) -> TerminusSupportedTarget? {
        all.first {
            $0.machine == machine && $0.build == build
        }
    }

    static func supports(
        machine: String,
        build: String
    ) -> Bool {
        find(machine: machine, build: build) != nil
    }
}
