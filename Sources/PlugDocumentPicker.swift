import Foundation
import UIKit
import UniformTypeIdentifiers

final class PlugDocumentPicker: NSObject, UIDocumentPickerDelegate {
    static let shared = PlugDocumentPicker()
    private var completion: (([URL]) -> Void)?
    private var activePicker: UIDocumentPickerViewController?
    @discardableResult
    func present(contentTypes: [UTType] = [.item, .data],
                 allowsMultiple: Bool = true,
                 completion: @escaping ([URL]) -> Void) -> Bool {
        guard activePicker == nil, let top = Self.topViewController() else { return false }
        self.completion = completion
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = allowsMultiple
        picker.modalPresentationStyle = .formSheet
        activePicker = picker
        top.present(picker, animated: true)
        return true
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let callback = completion
        completion = nil
        activePicker = nil
        // The picker's copies/security scopes are ephemeral. Snapshot every
        // selection into our own inbox synchronously before async import starts,
        // so an archive can never vanish halfway through reading.
        let stable = Self.snapshot(urls)
        callback?(stable)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        completion = nil
        activePicker = nil
    }

    private static func snapshot(_ urls: [URL]) -> [URL] {
        let fm = FileManager.default
        let run = fm.temporaryDirectory
            .appendingPathComponent("PlugImports", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try fm.createDirectory(at: run, withIntermediateDirectories: true)
        } catch {
            return urls
        }
        var result: [URL] = []
        for (index, url) in urls.enumerated() {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let slot = run.appendingPathComponent("\(index)", isDirectory: true)
            do {
                try fm.createDirectory(at: slot, withIntermediateDirectories: true)
            } catch {
                continue
            }
            var name = url.lastPathComponent
            if name.isEmpty || name == "/" { name = "import-\(index)" }
            let dest = slot.appendingPathComponent(name)
            do {
                try fm.copyItem(at: url, to: dest)
                result.append(dest)
            } catch {
                if let data = try? Data(contentsOf: url) {
                    do {
                        try data.write(to: dest, options: .atomic)
                        result.append(dest)
                    } catch { continue }
                }
            }
        }
        return result.isEmpty ? urls : result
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
