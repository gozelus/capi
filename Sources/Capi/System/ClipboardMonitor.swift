import AppKit
import CapiCore
import Foundation

/// Lightweight background pasteboard observer (`0.35s` timer with `0.1s` tolerance) capturing
/// files, images (PNG/TIFF), and text into `ClipboardStore` while skipping Capi's own writes.
@MainActor
final class ClipboardMonitor {
    private let store: ClipboardStore
    private let onCapture: @MainActor () -> Void
    private var timer: Timer?
    private var lastObservedChangeCount: Int
    private var ignoredChangeCount: Int?

    init(store: ClipboardStore, onCapture: @escaping @MainActor () -> Void) {
        self.store = store
        self.onCapture = onCapture
        self.lastObservedChangeCount = NSPasteboard.general.changeCount
    }

    func start() {
        guard timer == nil else { return }
        lastObservedChangeCount = NSPasteboard.general.changeCount
        let newTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollPasteboard()
            }
        }
        newTimer.tolerance = 0.1
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Marks the current `NSPasteboard.general.changeCount` as written by Capi itself so it is not re-captured.
    func markSelfWrite() {
        let current = NSPasteboard.general.changeCount
        ignoredChangeCount = current
        lastObservedChangeCount = current
    }

    private func pollPasteboard() {
        let pb = NSPasteboard.general
        let currentChangeCount = pb.changeCount
        guard currentChangeCount != lastObservedChangeCount else { return }
        lastObservedChangeCount = currentChangeCount

        if ignoredChangeCount == currentChangeCount {
            ignoredChangeCount = nil
            return
        }

        let types = (pb.types ?? []).map(\.rawValue)
        let frontmost = NSWorkspace.shared.frontmostApplication
        let sourceAppName = frontmost?.localizedName
        let sourceBundleID = frontmost?.bundleIdentifier

        // 1. File URLs
        if let urls = pb.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL], !urls.isEmpty {
            let paths = urls.map(\.path)
            if store.addFilePaths(
                paths,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                pasteboardTypes: types
            ) != nil {
                onCapture()
            }
            return
        }

        // 2. Images (PNG or TIFF)
        if let pngData = pb.data(forType: .png) {
            if store.addImageData(
                pngData,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                pasteboardTypes: types
            ) != nil {
                onCapture()
            }
            return
        }
        if let tiffData = pb.data(forType: .tiff) {
            if store.addImageData(
                tiffData,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                pasteboardTypes: types
            ) != nil {
                onCapture()
            }
            return
        }

        // 3. Plain text (classified into color / URL / text inside ClipboardStore)
        if let text = pb.string(forType: .string), !text.isEmpty {
            if store.addText(
                text,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                pasteboardTypes: types
            ) != nil {
                onCapture()
            }
        }
    }
}
