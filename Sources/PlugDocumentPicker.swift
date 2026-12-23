import Foundation
import UIKit
import UniformTypeIdentifiers

final class PlugDocumentPicker: NSObject, UIDocumentPickerDelegate {
    static let shared = PlugDocumentPicker()
    private var completion: (([URL]) -> Void)?

    @discardableResult
    func present(contentTypes: [UTType] = [.item, .data],
                 allowsMultiple: Bool = true,
                 completion: @escaping ([URL]) -> Void) -> Bool {
        guard let top = Self.topViewController() else { return false }
        self.completion = completion
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = allowsMultiple
        picker.modalPresentationStyle = .formSheet
        top.present(picker, animated: true)
        return true
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let callback = completion
        completion = nil
        callback?(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        completion = nil
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return nil }
        var top = window.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
