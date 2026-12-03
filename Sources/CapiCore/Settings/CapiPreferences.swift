import Foundation
import os

/// Appearance theme mode for Capi's Flexoki ink-and-paper surfaces.
public enum ThemeMode: String, CaseIterable, Codable, Hashable, Sendable {
    case system
    case darkInk
    case lightPaper

    public var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .darkInk: return "深色墨韵"
        case .lightPaper: return "浅色宣纸"
        }
    }
}

/// Panel surface material style.
public enum MaterialStyle: String, CaseIterable, Codable, Hashable, Sendable {
    case solidInkPaper
    case liquidGlass

    public var displayName: String {
        switch self {
        case .solidInkPaper: return "纯色纸墨"
        case .liquidGlass: return "液态玻璃"
        }
    }
}

/// Complete user preference model for Capi.
public struct CapiPreferences: Codable, Equatable, Hashable, Sendable {
    public var launcherHotkey: HotkeyBinding
    public var clipboardHotkey: HotkeyBinding
    public var themeMode: ThemeMode
    public var materialStyle: MaterialStyle
    public var autoPasteOnReturn: Bool
    public var ignoreConcealedAndPasswordApps: Bool
    public var excludedBundleIDs: [String]
    public var maxClipboardItems: Int

    public static let `default` = CapiPreferences()

    public init(
        launcherHotkey: HotkeyBinding = .defaultLauncher,
        clipboardHotkey: HotkeyBinding = .defaultClipboard,
        themeMode: ThemeMode = .system,
        materialStyle: MaterialStyle = .solidInkPaper,
        autoPasteOnReturn: Bool = true,
        ignoreConcealedAndPasswordApps: Bool = true,
        excludedBundleIDs: [String] = [],
        maxClipboardItems: Int = 200
    ) {
        self.launcherHotkey = launcherHotkey
        self.clipboardHotkey = clipboardHotkey
        self.themeMode = themeMode
        self.materialStyle = materialStyle
        self.autoPasteOnReturn = autoPasteOnReturn
        self.ignoreConcealedAndPasswordApps = ignoreConcealedAndPasswordApps
        self.excludedBundleIDs = excludedBundleIDs
        self.maxClipboardItems = max(1, maxClipboardItems)
    }

    /// Derives an active `ClipboardPrivacyFilter` from these preferences.
    public var clipboardPrivacyFilter: ClipboardPrivacyFilter {
        ClipboardPrivacyFilter(
            ignoreConcealedAndPasswordApps: ignoreConcealedAndPasswordApps,
            excludedBundleIDs: Set(excludedBundleIDs)
        )
    }
}

/// Thread-safe `UserDefaults` persistence helper for `CapiPreferences` with injectable suite support for testing.
public final class PreferencesStore: @unchecked Sendable {
    public static let defaultStorageKey = "com.capi.preferences.v1"

    private let lock = OSAllocatedUnfairLock()
    private let userDefaults: UserDefaults
    public let storageKey: String

    public init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = PreferencesStore.defaultStorageKey
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
    }

    /// Convenience initializer targeting a named `UserDefaults` suite (ideal for isolated unit tests).
    public convenience init?(
        suiteName: String,
        storageKey: String = PreferencesStore.defaultStorageKey
    ) {
        guard let defaults = UserDefaults(suiteName: suiteName) else { return nil }
        self.init(userDefaults: defaults, storageKey: storageKey)
    }

    public func load() -> CapiPreferences {
        lock.withLock {
            guard let data = userDefaults.data(forKey: storageKey),
                  let decoded = try? JSONDecoder().decode(CapiPreferences.self, from: data)
            else {
                return .default
            }
            return decoded
        }
    }

    public func save(_ preferences: CapiPreferences) {
        lock.withLock {
            guard let data = try? JSONEncoder().encode(preferences) else { return }
            userDefaults.set(data, forKey: storageKey)
        }
    }

    public func reset() {
        lock.withLock {
            userDefaults.removeObject(forKey: storageKey)
        }
    }
}
