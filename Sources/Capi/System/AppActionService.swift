import AppKit
import CapiCore
import Foundation
import ServiceManagement

/// Executes macOS application lifecycle actions and manages app icon caching and launch-at-login.
@MainActor
enum AppActionService {
    static func openApplication(
        item: LauncherItem,
        frecencyStore: FrecencyStore,
        completion: (@MainActor () -> Void)? = nil
    ) {
        guard let url = item.bundleURL else { return }
        frecencyStore.recordUsage(for: item.id)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            if let completion {
                Task { @MainActor in
                    completion()
                }
            }
        }
    }

    static func revealInFinder(item: LauncherItem) {
        guard let url = item.bundleURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func copyPath(item: LauncherItem, monitor: ClipboardMonitor?) {
        guard let path = item.bundleURL?.path else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(path, forType: .string)
        monitor?.markSelfWrite()
    }

    static func quitApplication(item: LauncherItem, force: Bool) {
        guard let running = findRunningApplication(for: item) else { return }
        if force {
            running.forceTerminate()
        } else {
            running.terminate()
        }
    }

    static func findRunningApplication(for item: LauncherItem) -> NSRunningApplication? {
        let running = NSWorkspace.shared.runningApplications
        if let bundleID = item.bundleIdentifier, !bundleID.isEmpty,
           let match = running.first(where: { $0.bundleIdentifier == bundleID })
        {
            return match
        }
        if let url = item.bundleURL?.standardizedFileURL,
           let match = running.first(where: { $0.bundleURL?.standardizedFileURL == url })
        {
            return match
        }
        return nil
    }

    // MARK: - Launch at Login (`SMAppService.mainApp`)

    static var isLaunchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    static func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}

/// Lightweight in-memory icon cache so SwiftUI rows never hit LaunchServices on every scroll frame.
@MainActor
final class AppIconCache {
    static let shared = AppIconCache()
    private var pathCache: [String: NSImage] = [:]
    private var bundleIDCache: [String: NSImage] = [:]

    func icon(forBundleURL url: URL) -> NSImage {
        let key = url.path
        if let cached = pathCache[key] {
            return cached
        }
        let image = NSWorkspace.shared.icon(forFile: key)
        image.size = NSSize(width: 32, height: 32)
        pathCache[key] = image
        return image
    }

    func icon(forBundleIdentifier bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if let cached = bundleIDCache[bundleID] {
            return cached
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let image = icon(forBundleURL: url)
        bundleIDCache[bundleID] = image
        return image
    }
}
