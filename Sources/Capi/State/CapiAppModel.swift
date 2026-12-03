import AppKit
import CapiCore
import Foundation
import Observation

enum SurfaceMode: Equatable {
    case launcher
    case clipboard
}

struct ContextualAction: Identifiable, Equatable {
    let id: String
    let title: String
    let symbolName: String
    let shortcut: String
    let isDestructive: Bool
}

struct LauncherSection: Identifiable, Equatable {
    let id: String
    let title: String
    let rows: [RankedLauncherItem]
}

/// Central `@Observable @MainActor` state container driving Capi's Launcher, Clipboard History,
/// Contextual Actions Popover, and Settings surfaces.
@Observable
@MainActor
final class CapiAppModel {
    // Dependencies
    let preferencesStore: PreferencesStore
    let frecencyStore: FrecencyStore
    let clipboardStore: ClipboardStore
    let appScanner: AppScanner
    var clipboardMonitor: ClipboardMonitor?

    // Callbacks wired by AppDelegate
    var onDismissPanel: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onPreferencesChanged: ((CapiPreferences) -> Void)?
    var onPanelHeightNeeded: ((CGFloat) -> Void)?

    // Snapshot testing flag (renders pure SwiftUI caret text inside ImageRenderer)
    var isSnapshotMode = false

    // Preferences
    var preferences: CapiPreferences

    // Surface state
    var surfaceMode: SurfaceMode = .launcher
    var openedClipboardFromLauncher: Bool = false
    var launcherQuery: String = "" {
        didSet {
            if launcherQuery != oldValue {
                recomputeLauncherResults()
            }
        }
    }
    var clipboardQuery: String = "" {
        didSet {
            if clipboardQuery != oldValue {
                recomputeClipboardEntries()
            }
        }
    }
    var clipboardFilter: ClipboardFilterCategory = .all {
        didSet {
            if clipboardFilter != oldValue {
                recomputeClipboardEntries()
            }
        }
    }

    // Focus trigger incremented whenever the panel is summoned or mode switches
    var searchFocusTrigger: Int = 0

    // Discovered items & filtered results
    var allLauncherItems: [LauncherItem] = []
    var rankedLauncherItems: [RankedLauncherItem] = []
    var launcherSections: [LauncherSection] = []
    var selectedLauncherIndex: Int = 0
    var hoveredLauncherID: String?

    var filteredClipboardEntries: [ClipboardEntry] = []
    var selectedClipboardID: UUID?
    var hoveredClipboardID: UUID?
    var totalClipboardCount: Int = 0

    // Contextual Actions Popover (`⌘K`)
    var isActionsPopoverOpen: Bool = false
    var selectedActionIndex: Int = 0

    // Transient Moss Green footer feedback (e.g. "已复制", "已固定")
    var statusMessage: String?
    private var statusClearTask: Task<Void, Never>?

    // Frontmost app captured right before summoning the panel
    weak var previousFrontmostApp: NSRunningApplication?

    // Accessibility & launch-at-login cached flags for Settings UI
    var isAccessibilityTrusted: Bool = PasteService.isAccessibilityTrusted
    var isLaunchAtLoginEnabled: Bool = AppActionService.isLaunchAtLoginEnabled

    init(
        preferencesStore: PreferencesStore = PreferencesStore(),
        frecencyStore: FrecencyStore = FrecencyStore(),
        clipboardStore: ClipboardStore? = nil,
        appScanner: AppScanner = AppScanner()
    ) {
        self.preferencesStore = preferencesStore
        self.frecencyStore = frecencyStore
        let loadedPrefs = preferencesStore.load()
        self.preferences = loadedPrefs
        self.clipboardStore = clipboardStore ?? ClipboardStore(
            maxItems: loadedPrefs.maxClipboardItems,
            privacyFilter: loadedPrefs.clipboardPrivacyFilter
        )
        self.appScanner = appScanner
        recomputeClipboardEntries()
    }

    // MARK: - Panel Lifecycle

    func prepareForSummon(mode: SurfaceMode, previousApp: NSRunningApplication?) {
        self.previousFrontmostApp = previousApp
        self.isActionsPopoverOpen = false
        self.selectedActionIndex = 0
        self.statusMessage = nil
        self.hoveredLauncherID = nil
        self.hoveredClipboardID = nil
        self.openedClipboardFromLauncher = false
        self.surfaceMode = mode

        if mode == .launcher {
            self.launcherQuery = ""
            refreshRunningStatus()
            recomputeLauncherResults()
        } else {
            self.clipboardQuery = ""
            self.clipboardFilter = .all
            recomputeClipboardEntries()
        }

        searchFocusTrigger += 1
        notifyDesiredPanelHeight()
    }

    func enterClipboardHistory() {
        isActionsPopoverOpen = false
        selectedActionIndex = 0
        openedClipboardFromLauncher = true
        surfaceMode = .clipboard
        clipboardQuery = ""
        clipboardFilter = .all
        recomputeClipboardEntries()
        searchFocusTrigger += 1
        notifyDesiredPanelHeight()
    }

    func returnToLauncher() {
        isActionsPopoverOpen = false
        selectedActionIndex = 0
        openedClipboardFromLauncher = false
        surfaceMode = .launcher
        recomputeLauncherResults()
        searchFocusTrigger += 1
        notifyDesiredPanelHeight()
    }

    /// Computes desired panel height according to DESIGN.md:
    /// - Clipboard History: fixed `468pt`
    /// - Root Launcher: dynamic up to `440pt` (52pt search + list + 34pt footer)
    var desiredPanelHeight: CGFloat {
        switch surfaceMode {
        case .clipboard:
            return 468
        case .launcher:
            if rankedLauncherItems.isEmpty {
                return 220
            }
            let rowCount = min(rankedLauncherItems.count, 8)
            let sectionHeadersCount = min(launcherSections.count, 3)
            let listContent = CGFloat(rowCount) * 44.0 + CGFloat(sectionHeadersCount) * 24.0 + 18.0
            let total = 52.0 + 1.0 + listContent + 1.0 + 34.0
            return min(440.0, max(220.0, total))
        }
    }

    func notifyDesiredPanelHeight() {
        onPanelHeightNeeded?(desiredPanelHeight)
    }

    // MARK: - App Discovery

    func scanApplications() {
        let items = appScanner.scan()
        self.allLauncherItems = items
        recomputeLauncherResults()
    }

    func refreshRunningStatus() {
        guard !allLauncherItems.isEmpty else { return }
        let running = AppScanner.currentRunningApplications()
        var changed = false
        var updated = allLauncherItems
        for idx in updated.indices {
            guard !updated[idx].isBuiltIn else { continue }
            let isNowRunning = (updated[idx].bundleIdentifier.map { running.bundleIDs.contains($0) } ?? false)
                || (updated[idx].bundleURL.map { running.bundleURLs.contains($0.standardizedFileURL) } ?? false)
            if updated[idx].isRunning != isNowRunning {
                updated[idx].isRunning = isNowRunning
                changed = true
            }
        }
        if changed {
            allLauncherItems = updated
        }
    }

    // MARK: - Launcher Ranking & Selection

    func recomputeLauncherResults() {
        let ranked = SearchMatcher.rank(
            items: allLauncherItems,
            query: launcherQuery,
            frecencyStore: frecencyStore
        )
        self.rankedLauncherItems = ranked
        self.launcherSections = buildLauncherSections(from: ranked, query: launcherQuery)
        if ranked.isEmpty {
            selectedLauncherIndex = 0
        } else {
            selectedLauncherIndex = min(selectedLauncherIndex, ranked.count - 1)
            if !launcherQuery.isEmpty {
                selectedLauncherIndex = 0
            }
        }
        if surfaceMode == .launcher {
            notifyDesiredPanelHeight()
        }
    }

    private func buildLauncherSections(from ranked: [RankedLauncherItem], query: String) -> [LauncherSection] {
        guard !ranked.isEmpty else { return [] }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        if !trimmed.isEmpty {
            return [LauncherSection(id: "best-matches", title: "最佳匹配", rows: ranked)]
        }

        let frequentRows = ranked.filter { $0.totalScore >= 0.05 }
        let frequentIDs = Set(frequentRows.prefix(6).map(\.id))
        let topFrequent = Array(frequentRows.prefix(6))
        let builtIns = ranked.filter { $0.item.isBuiltIn && !frequentIDs.contains($0.id) }
        let apps = ranked.filter { !$0.item.isBuiltIn && !frequentIDs.contains($0.id) }

        var sections: [LauncherSection] = []
        if !topFrequent.isEmpty {
            sections.append(LauncherSection(id: "frequent", title: "常用", rows: topFrequent))
        }
        if !builtIns.isEmpty {
            sections.append(LauncherSection(id: "builtin", title: "内建", rows: builtIns))
        }
        if !apps.isEmpty {
            sections.append(LauncherSection(id: "apps", title: "应用", rows: apps))
        }
        // Re-align flat `rankedLauncherItems` order to match visual section order so ↑/↓ & ⌘1-9 never disagree!
        let flattened = sections.flatMap(\.rows)
        if flattened.map(\.id) != rankedLauncherItems.map(\.id) {
            rankedLauncherItems = flattened
        }
        return sections
    }

    var selectedLauncherItem: RankedLauncherItem? {
        guard rankedLauncherItems.indices.contains(selectedLauncherIndex) else { return nil }
        return rankedLauncherItems[selectedLauncherIndex]
    }

    func globalIndex(for itemID: String) -> Int? {
        rankedLauncherItems.firstIndex { $0.id == itemID }
    }

    // MARK: - Clipboard Querying & Selection

    func recomputeClipboardEntries() {
        let allEntries = clipboardStore.entries
        self.totalClipboardCount = allEntries.count
        let filtered = clipboardStore.filteredEntries(category: clipboardFilter, query: clipboardQuery)
        self.filteredClipboardEntries = filtered

        if let currentID = selectedClipboardID,
           filtered.contains(where: { $0.id == currentID })
        {
            return
        }
        selectedClipboardID = filtered.first?.id
    }

    var selectedClipboardEntry: ClipboardEntry? {
        guard let id = selectedClipboardID else { return filteredClipboardEntries.first }
        return filteredClipboardEntries.first { $0.id == id }
    }

    // MARK: - Keyboard Navigation

    func moveSelection(delta: Int) {
        if isActionsPopoverOpen {
            let actions = currentContextualActions
            guard !actions.isEmpty else { return }
            selectedActionIndex = (selectedActionIndex + delta + actions.count) % actions.count
            return
        }

        switch surfaceMode {
        case .launcher:
            guard !rankedLauncherItems.isEmpty else { return }
            let next = selectedLauncherIndex + delta
            selectedLauncherIndex = max(0, min(rankedLauncherItems.count - 1, next))
        case .clipboard:
            guard !filteredClipboardEntries.isEmpty else { return }
            let currentIdx = filteredClipboardEntries.firstIndex { $0.id == selectedClipboardID } ?? 0
            let nextIdx = max(0, min(filteredClipboardEntries.count - 1, currentIdx + delta))
            selectedClipboardID = filteredClipboardEntries[nextIdx].id
        }
    }

    func cycleClipboardFilter(backward: Bool = false) {
        guard surfaceMode == .clipboard else { return }
        clipboardFilter = backward ? clipboardFilter.previous() : clipboardFilter.next()
    }

    func handleEscape() {
        if isActionsPopoverOpen {
            isActionsPopoverOpen = false
            return
        }
        if surfaceMode == .clipboard {
            if !clipboardQuery.isEmpty {
                clipboardQuery = ""
            } else if openedClipboardFromLauncher {
                returnToLauncher()
            } else {
                onDismissPanel?()
            }
            return
        }
        if !launcherQuery.isEmpty {
            launcherQuery = ""
            return
        }
        onDismissPanel?()
    }

    func handleReturn(commandModifier: Bool) {
        if isActionsPopoverOpen {
            let actions = currentContextualActions
            if actions.indices.contains(selectedActionIndex) {
                executeContextualAction(actions[selectedActionIndex])
            }
            return
        }

        switch surfaceMode {
        case .launcher:
            guard let ranked = selectedLauncherItem else { return }
            if commandModifier {
                if !ranked.item.isBuiltIn {
                    revealLauncherItem(ranked.item)
                } else {
                    activateLauncherItem(ranked.item)
                }
            } else {
                activateLauncherItem(ranked.item)
            }
        case .clipboard:
            guard let entry = selectedClipboardEntry else { return }
            if commandModifier {
                copyClipboardEntryOnly(entry)
            } else {
                pasteClipboardEntry(entry)
            }
        }
    }

    func triggerQuickSelect(digit: Int) {
        guard surfaceMode == .launcher, !isActionsPopoverOpen else { return }
        let idx = digit - 1
        guard rankedLauncherItems.indices.contains(idx) else { return }
        selectedLauncherIndex = idx
        activateLauncherItem(rankedLauncherItems[idx].item)
    }

    // MARK: - Launcher Actions

    func activateLauncherItem(_ item: LauncherItem) {
        isActionsPopoverOpen = false
        switch item.kind {
        case .builtIn(let command):
            frecencyStore.recordUsage(for: item.id)
            switch command {
            case .clipboardHistory:
                enterClipboardHistory()
            case .settings:
                onDismissPanel?()
                onOpenSettings?()
            }
        case .application:
            onDismissPanel?()
            AppActionService.openApplication(item: item, frecencyStore: frecencyStore)
        }
    }

    func revealLauncherItem(_ item: LauncherItem) {
        guard !item.isBuiltIn else { return }
        isActionsPopoverOpen = false
        onDismissPanel?()
        AppActionService.revealInFinder(item: item)
    }

    func copyLauncherItemPath(_ item: LauncherItem) {
        guard !item.isBuiltIn else { return }
        isActionsPopoverOpen = false
        AppActionService.copyPath(item: item, monitor: clipboardMonitor)
        showTransientStatus("已复制路径")
    }

    func quitLauncherItem(_ item: LauncherItem, force: Bool) {
        guard !item.isBuiltIn, item.isRunning else { return }
        isActionsPopoverOpen = false
        AppActionService.quitApplication(item: item, force: force)
        showTransientStatus(force ? "已强制退出" : "已发送退出请求")
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            self?.refreshRunningStatus()
            self?.recomputeLauncherResults()
        }
    }

    // MARK: - Clipboard Actions

    func pasteClipboardEntry(_ entry: ClipboardEntry) {
        isActionsPopoverOpen = false
        let pasted = PasteService.paste(
            entry: entry,
            store: clipboardStore,
            monitor: clipboardMonitor,
            targetApp: previousFrontmostApp,
            autoPaste: preferences.autoPasteOnReturn,
            hidePanel: { [weak self] in
                self?.onDismissPanel?()
            }
        )
        if !pasted {
            showTransientStatus("已复制到剪贴板")
        }
    }

    func copyClipboardEntryOnly(_ entry: ClipboardEntry) {
        isActionsPopoverOpen = false
        if PasteService.writeToPasteboard(entry: entry, store: clipboardStore, monitor: clipboardMonitor) {
            showTransientStatus("已复制")
        }
    }

    func togglePinSelectedClipboard() {
        guard let entry = selectedClipboardEntry else { return }
        togglePinClipboardEntry(entry)
    }

    func togglePinClipboardEntry(_ entry: ClipboardEntry) {
        let willBePinned = !entry.isPinned
        clipboardStore.togglePin(id: entry.id)
        recomputeClipboardEntries()
        isActionsPopoverOpen = false
        showTransientStatus(willBePinned ? "已固定" : "已取消固定")
    }

    func deleteSelectedClipboard() {
        guard let entry = selectedClipboardEntry else { return }
        deleteClipboardEntry(entry)
    }

    func deleteClipboardEntry(_ entry: ClipboardEntry) {
        let currentIndex = filteredClipboardEntries.firstIndex { $0.id == entry.id }
        clipboardStore.delete(id: entry.id)
        recomputeClipboardEntries()
        if let idx = currentIndex, !filteredClipboardEntries.isEmpty {
            let nextIdx = min(idx, filteredClipboardEntries.count - 1)
            selectedClipboardID = filteredClipboardEntries[nextIdx].id
        }
        isActionsPopoverOpen = false
        showTransientStatus("已删除")
    }

    func clearUnpinnedClipboard() {
        clipboardStore.clearUnpinned()
        recomputeClipboardEntries()
        isActionsPopoverOpen = false
        showTransientStatus("已清空未固定记录")
    }

    // MARK: - Contextual Actions (`⌘K`)

    func toggleActionsPopover() {
        guard !currentContextualActions.isEmpty else { return }
        isActionsPopoverOpen.toggle()
        selectedActionIndex = 0
    }

    var currentContextualActions: [ContextualAction] {
        switch surfaceMode {
        case .launcher:
            guard let item = selectedLauncherItem?.item else { return [] }
            if item.isBuiltIn {
                return [
                    ContextualAction(id: "open", title: "打开", symbolName: "arrow.up.right.square", shortcut: "↵", isDestructive: false)
                ]
            }
            var actions: [ContextualAction] = [
                ContextualAction(id: "open", title: "打开", symbolName: "arrow.up.right.square", shortcut: "↵", isDestructive: false),
                ContextualAction(id: "reveal", title: "在访达中显示", symbolName: "folder", shortcut: "⌘↵", isDestructive: false),
                ContextualAction(id: "copyPath", title: "复制路径", symbolName: "doc.on.doc", shortcut: "⇧⌘C", isDestructive: false)
            ]
            if item.isRunning {
                actions.append(
                    ContextualAction(id: "quit", title: "退出应用", symbolName: "xmark.circle", shortcut: "⌘Q", isDestructive: true)
                )
                actions.append(
                    ContextualAction(id: "forceQuit", title: "强制退出", symbolName: "exclamationmark.octagon", shortcut: "⌥⌘Q", isDestructive: true)
                )
            }
            return actions

        case .clipboard:
            guard let entry = selectedClipboardEntry else { return [] }
            return [
                ContextualAction(id: "paste", title: "粘贴到当前应用", symbolName: "doc.on.clipboard", shortcut: "↵", isDestructive: false),
                ContextualAction(id: "copyOnly", title: "仅复制到剪贴板", symbolName: "doc.on.doc", shortcut: "⌘↵", isDestructive: false),
                ContextualAction(
                    id: "togglePin",
                    title: entry.isPinned ? "取消固定" : "固定",
                    symbolName: entry.isPinned ? "star.slash" : "star",
                    shortcut: "⌘P",
                    isDestructive: false
                ),
                ContextualAction(id: "delete", title: "删除此条", symbolName: "trash", shortcut: "⌫", isDestructive: true),
                ContextualAction(id: "clearUnpinned", title: "清空未固定历史", symbolName: "trash.slash", shortcut: "⇧⌘⌫", isDestructive: true)
            ]
        }
    }

    func executeContextualAction(_ action: ContextualAction) {
        switch surfaceMode {
        case .launcher:
            guard let item = selectedLauncherItem?.item else { return }
            switch action.id {
            case "open": activateLauncherItem(item)
            case "reveal": revealLauncherItem(item)
            case "copyPath": copyLauncherItemPath(item)
            case "quit": quitLauncherItem(item, force: false)
            case "forceQuit": quitLauncherItem(item, force: true)
            default: break
            }
        case .clipboard:
            guard let entry = selectedClipboardEntry else { return }
            switch action.id {
            case "paste": pasteClipboardEntry(entry)
            case "copyOnly": copyClipboardEntryOnly(entry)
            case "togglePin": togglePinClipboardEntry(entry)
            case "delete": deleteClipboardEntry(entry)
            case "clearUnpinned": clearUnpinnedClipboard()
            default: break
            }
        }
    }

    // MARK: - Preferences Updates

    func updatePreferences(_ mutate: (inout CapiPreferences) -> Void) {
        var next = preferences
        mutate(&next)
        guard next != preferences else { return }
        preferences = next
        preferencesStore.save(next)
        clipboardStore.maxItems = next.maxClipboardItems
        clipboardStore.privacyFilter = next.clipboardPrivacyFilter
        recomputeClipboardEntries()
        onPreferencesChanged?(next)
    }

    func refreshSystemPermissions() {
        isAccessibilityTrusted = PasteService.isAccessibilityTrusted
        isLaunchAtLoginEnabled = AppActionService.isLaunchAtLoginEnabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        _ = AppActionService.setLaunchAtLogin(enabled)
        isLaunchAtLoginEnabled = AppActionService.isLaunchAtLoginEnabled
    }

    // MARK: - Status Toast

    func showTransientStatus(_ text: String) {
        statusClearTask?.cancel()
        statusMessage = text
        statusClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            self?.statusMessage = nil
        }
    }
}
