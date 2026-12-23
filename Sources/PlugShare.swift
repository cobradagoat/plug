import Foundation
import UIKit

final class PlugSharePresenter {
    static let shared = PlugSharePresenter()
    private init() {}

    @discardableResult
    func present(fileURL: URL) -> Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return false }
        var top = window.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        guard let presenter = top else { return false }
        let activity = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        presenter.present(activity, animated: true)
        return true
    }
}
