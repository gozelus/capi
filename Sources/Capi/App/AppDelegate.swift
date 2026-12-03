import AppKit
import CapiCore
import SwiftUI

/// Owns the application lifecycle, `LauncherPanel`, Settings window, `NSStatusItem`, main Edit menu,
/// `GlobalHotkeyManager`, `ClipboardMonitor`, and local keyboard shortcut dispatch.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = CapiAppModel()
    private var panel: LauncherPanel?
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private let hotkeyManager = GlobalHotkeyManager()
    private var clipboardMonitor: ClipboardMonitor?
    private var localKeyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupMainMenu()
        setupStatusBarItem()
        setupPanel()
        setupClipboardMonitor()
        wireModelCallbacks()

        // Discover installed macOS apps
        model.scanApplications()

        // Register user-configured global hotkeys (zero hardcoded bindings)
        applyHotkeys(from: model.preferences)
        installLocalKeyMonitor()
        observeWorkspaceNotifications()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager.teardown()
        clipboardMonitor?.stop()
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
    }

    // MARK: - Panel Summon / Dismiss

    func togglePanel(mode: SurfaceMode) {
        guard let panel else { return }
        if panel.isVisible && model.surfaceMode == mode {
            dismissPanel()
            return
        }
        showPanel(mode: mode)
    }

    func showPanel(mode: SurfaceMode) {
        guard let panel else { return }
        let currentFrontmost = NSWorkspace.shared.frontmostApplication
        let targetApp = (currentFrontmost?.bundleIdentifier == Bundle.main.bundleIdentifier)
            ? model.previousFrontmostApp
            : currentFrontmost

        model.prepareForSummon(mode: mode, previousApp: targetApp)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.presentAtCursorScreen(height: model.desiredPanelHeight, reduceMotion: reduceMotion)
    }

    func dismissPanel() {
        panel?.dismiss()
    }

    func windowDidResignKey(_ notification: Notification) {
        if let resignedWindow = notification.object as? NSWindow, resignedWindow === panel {
            dismissPanel()
        }
    }

    // MARK: - Settings Window (`540 × 440pt`, resizable, standard traffic lights)

    @objc func openSettings() {
        dismissPanel()

        if let existing = settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let settingsView = SettingsView(
            model: model,
            onRecordingHotkey: { [weak self] isRecording in
                self?.hotkeyManager.setPaused(isRecording)
            }
        )
        let hostingController = NSHostingController(rootView: settingsView)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 440),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Capi 设置"
        window.minSize = NSSize(width: 500, height: 400)
        window.contentViewController = hostingController
        window.center()
        window.isReleasedWhenClosed = false
        self.settingsWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - Setup Helpers

    private func setupPanel() {
        let rootView = CapiPanelRootView(model: model)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.translatesAutoresizingMaskIntoConstraints = true
        let launcherPanel = LauncherPanel(contentView: hostingView)
        launcherPanel.delegate = self
        self.panel = launcherPanel
    }

    private func setupClipboardMonitor() {
        let monitor = ClipboardMonitor(store: model.clipboardStore) { [weak self] in
            self?.model.recomputeClipboardEntries()
        }
        model.clipboardMonitor = monitor
        self.clipboardMonitor = monitor
        monitor.start()
    }

    private func wireModelCallbacks() {
        model.onDismissPanel = { [weak self] in
            self?.dismissPanel()
        }
        model.onOpenSettings = { [weak self] in
            self?.openSettings()
        }
        model.onPreferencesChanged = { [weak self] prefs in
            self?.applyHotkeys(from: prefs)
            self?.refreshStatusBarMenu()
        }
        model.onPanelHeightNeeded = { [weak self] newHeight in
            guard let panel = self?.panel, panel.isVisible else { return }
            panel.updateHeightKeepingTopEdge(newHeight)
        }
    }

    private func applyHotkeys(from prefs: CapiPreferences) {
        hotkeyManager.configure(
            launcher: prefs.launcherHotkey,
            clipboard: prefs.clipboardHotkey,
            onLauncher: { [weak self] in
                self?.togglePanel(mode: .launcher)
            },
            onClipboard: { [weak self] in
                self?.togglePanel(mode: .clipboard)
            }
        )
    }

    // MARK: - AppKit Main Menu (enables standard ⌘A / ⌘C / ⌘V / ⌘X / Undo / Redo inside NSTextField)

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Capi")
        appMenu.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 Capi", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit menu (critical so ⌘A / ⌘C / ⌘V / ⌘X / ⌘Z work natively in borderless NSPanel text fields)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        // Help menu
        let helpMenuItem = NSMenuItem()
        let helpMenu = NSMenu(title: "帮助")
        helpMenuItem.submenu = helpMenu
        mainMenu.addItem(helpMenuItem)

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Menu Bar `NSStatusItem`

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .semibold)
            let image = NSImage(systemSymbolName: "command.square.fill", accessibilityDescription: "Capi")?
                .withSymbolConfiguration(symbolConfig)
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Capi"
        }
        self.statusItem = item
        refreshStatusBarMenu()
    }

    private func refreshStatusBarMenu() {
        guard let statusItem else { return }
        let menu = NSMenu()

        let launcherLabel = model.preferences.launcherHotkey.isDisabled
            ? "呼出启动器"
            : "呼出启动器 (\(model.preferences.launcherHotkey.compactLabel))"
        let openLauncher = NSMenuItem(title: launcherLabel, action: #selector(menuShowLauncher), keyEquivalent: "")
        openLauncher.target = self
        menu.addItem(openLauncher)

        let clipboardLabel = model.preferences.clipboardHotkey.isDisabled
            ? "打开剪贴板历史"
            : "打开剪贴板历史 (\(model.preferences.clipboardHotkey.compactLabel))"
        let openClipboard = NSMenuItem(title: clipboardLabel, action: #selector(menuShowClipboard), keyEquivalent: "")
        openClipboard.target = self
        menu.addItem(openClipboard)

        menu.addItem(.separator())

        let rescan = NSMenuItem(title: "重新扫描应用", action: #selector(menuRescanApps), keyEquivalent: "")
        rescan.target = self
        menu.addItem(rescan)

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 Capi", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func menuShowLauncher() {
        showPanel(mode: .launcher)
    }

    @objc private func menuShowClipboard() {
        showPanel(mode: .clipboard)
    }

    @objc private func menuRescanApps() {
        model.scanApplications()
    }

    // MARK: - Panel Local Keyboard Shortcuts (`⌘1–9`, `⌘K`, `⌘P`, `⌘,`, `⌃P/⌃N`, `⌘Q`, `⌥⌘Q`, `⇧⌘C`, `⇧⌘⌫`, `⌘⌫`)

    private func installLocalKeyMonitor() {
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                guard let self else { return false }
                return self.handleLocalKeyDown(event)
            }
            return consumed ? nil : event
        }
    }

    /// Returns `true` when the key event was handled and should not propagate further.
    private func handleLocalKeyDown(_ event: NSEvent) -> Bool {
        guard let panel, panel.isVisible, panel.isKeyWindow else {
            return false
        }

        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // ⌃P / ⌃N navigation parity
        if mods == .control {
            if chars == "p" {
                model.moveSelection(delta: -1)
                return true
            }
            if chars == "n" {
                model.moveSelection(delta: 1)
                return true
            }
        }

        // ⌘↵ ("在访达中显示" in Launcher / "仅复制到剪贴板" in Clipboard)
        // Intercept here because macOS treats ⌘+Return as a key equivalent rather than routing to doCommandBy.
        if mods == .command && (event.keyCode == 36 || event.keyCode == 76) {
            model.handleReturn(commandModifier: true)
            return true
        }

        // ⌘, opens Settings
        if mods == .command && chars == "," {
            openSettings()
            return true
        }

        // ⌘K toggles Contextual Actions Popover
        if mods == .command && chars == "k" {
            model.toggleActionsPopover()
            return true
        }

        // Launcher-specific shortcuts
        if model.surfaceMode == .launcher {
            // ⌘1–⌘9 quick select
            if mods == .command, let digit = Int(chars), (1...9).contains(digit) {
                model.triggerQuickSelect(digit: digit)
                return true
            }
            // ⇧⌘C copy app path
            if mods == [.command, .shift] && chars == "c", let selected = model.selectedLauncherItem?.item, !selected.isBuiltIn {
                model.copyLauncherItemPath(selected)
                return true
            }
            // ⌘Q quit running app (never quits Capi itself while panel is focused on a running app)
            if mods == .command && chars == "q", let selected = model.selectedLauncherItem?.item, !selected.isBuiltIn, selected.isRunning {
                model.quitLauncherItem(selected, force: false)
                return true
            }
            // ⌥⌘Q force quit running app
            if mods == [.command, .option] && chars == "q", let selected = model.selectedLauncherItem?.item, !selected.isBuiltIn, selected.isRunning {
                model.quitLauncherItem(selected, force: true)
                return true
            }
        }

        // Clipboard-specific shortcuts
        if model.surfaceMode == .clipboard {
            // ⌘P pin / unpin selected entry
            if mods == .command && chars == "p" {
                model.togglePinSelectedClipboard()
                return true
            }
            // ⇧⌘⌫ clear unpinned history
            if mods == [.command, .shift] && event.keyCode == UInt16(VirtualKeyCode.delete) {
                model.clearUnpinnedClipboard()
                return true
            }
            // ⌘⌫ delete selected entry (or bare ⌫ when search query is empty)
            if event.keyCode == UInt16(VirtualKeyCode.delete) {
                if mods == .command || (mods.isEmpty && model.clipboardQuery.isEmpty) {
                    model.deleteSelectedClipboard()
                    return true
                }
            }
        }

        return false
    }

    private func observeWorkspaceNotifications() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.model.refreshRunningStatus()
            }
        }
        nc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.model.refreshRunningStatus()
            }
        }
    }
}
