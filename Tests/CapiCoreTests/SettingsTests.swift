import CapiCore
import XCTest

final class SettingsTests: XCTestCase {
    func testDefaultHotkeyBindingsAndFormatting() {
        let prefs = CapiPreferences.default
        XCTAssertEqual(prefs.launcherHotkey, .doubleModifier(.command))
        XCTAssertEqual(prefs.launcherHotkey.displayLabel, "⌘⌘ 双击")
        XCTAssertEqual(prefs.launcherHotkey.compactLabel, "⌘⌘")

        XCTAssertEqual(prefs.clipboardHotkey, .keyChord(keyCode: 9, modifiers: [.shift, .command]))
        XCTAssertEqual(prefs.clipboardHotkey.displayLabel, "⇧ ⌘ V")
        XCTAssertEqual(prefs.clipboardHotkey.compactLabel, "⇧⌘V")

        XCTAssertEqual(HotkeyBinding.doubleModifier(.option).displayLabel, "⌥⌥ 双击")
        XCTAssertEqual(HotkeyBinding.doubleModifier(.option).compactLabel, "⌥⌥")
        XCTAssertEqual(HotkeyBinding.doubleModifier(.control).displayLabel, "⌃⌃ 双击")
        XCTAssertEqual(HotkeyBinding.doubleModifier(.shift).displayLabel, "⇧⇧ 双击")

        XCTAssertEqual(HotkeyBinding.disabled.displayLabel, "未绑定")
        XCTAssertEqual(HotkeyBinding.disabled.compactLabel, "")
        XCTAssertTrue(HotkeyBinding.disabled.isDisabled)
    }

    func testInputSourceSwitchConflictDetection() {
        let optionSpace = HotkeyBinding.keyChord(keyCode: 49, modifiers: [.option])
        let controlSpace = HotkeyBinding.keyChord(keyCode: 49, modifiers: [.control])
        let commandSpace = HotkeyBinding.keyChord(keyCode: 49, modifiers: [.command])
        let shiftCommandV = HotkeyBinding.keyChord(keyCode: 9, modifiers: [.shift, .command])

        XCTAssertTrue(optionSpace.conflictsWithInputSourceSwitch)
        XCTAssertTrue(controlSpace.conflictsWithInputSourceSwitch)
        XCTAssertFalse(commandSpace.conflictsWithInputSourceSwitch)
        XCTAssertFalse(shiftCommandV.conflictsWithInputSourceSwitch)
        XCTAssertFalse(HotkeyBinding.doubleModifier(.command).conflictsWithInputSourceSwitch)
        XCTAssertFalse(HotkeyBinding.disabled.conflictsWithInputSourceSwitch)
    }

    func testPreferencesCodableAndUserDefaultsRoundTrip() throws {
        let custom = CapiPreferences(
            launcherHotkey: .keyChord(keyCode: 49, modifiers: [.option]),
            clipboardHotkey: .doubleModifier(.shift),
            themeMode: .darkInk,
            materialStyle: .liquidGlass,
            autoPasteOnReturn: false,
            ignoreConcealedAndPasswordApps: true,
            excludedBundleIDs: ["com.example.private"],
            maxClipboardItems: 500
        )

        let data = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(CapiPreferences.self, from: data)
        XCTAssertEqual(decoded, custom)

        let suiteName = "com.capi.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = PreferencesStore(userDefaults: defaults)
        XCTAssertEqual(store.load(), .default)

        store.save(custom)
        XCTAssertEqual(store.load(), custom)

        store.reset()
        XCTAssertEqual(store.load(), .default)
    }
}
