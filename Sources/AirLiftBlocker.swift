import UIKit

struct AirLiftBlocker {
    static func isBlocked() -> Bool {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        if v.majorVersion > 27 { return true }
        if v.majorVersion == 27 && v.minorVersion >= 2 { return true }
        if v.majorVersion == 26 && v.minorVersion >= 7 && v.patchVersion >= 3 { return true }
        return false
    }

    static func blockMessage() -> String {
        return "AirLift tweaks do not work on iOS 27.2 or 27.2.1. This exploit was patched in iOS 27.2 beta 3."
    }

    static func checkAndAlert(from vc: UIViewController) -> Bool {
        if isBlocked() {
            let alert = UIAlertController(title: "Unsupported iOS Version",
                                          message: blockMessage(),
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            vc.present(alert, animated: true)
            return true
        }
        return false
    }
}
