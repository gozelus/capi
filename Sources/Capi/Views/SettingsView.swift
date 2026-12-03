import CapiCore
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case generalAndHotkeys
    case appearance
    case clipboardAndPrivacy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .generalAndHotkeys: return "通用与快捷键"
        case .appearance: return "外观材质"
        case .clipboardAndPrivacy: return "剪贴板与隐私"
        }
    }

    var symbolName: String {
        switch self {
        case .generalAndHotkeys: return "command"
        case .appearance: return "paintbrush"
        case .clipboardAndPrivacy: return "lock.shield"
        }
    }
}

/// Native macOS Settings window (`540 × 440pt` default, resizable) using `.formStyle(.grouped)`.
struct SettingsView: View {
    @Bindable var model: CapiAppModel
    var onRecordingHotkey: ((Bool) -> Void)?
    var forcedColorScheme: ColorScheme?
    @State private var selectedTab: SettingsTab = .generalAndHotkeys
    @State private var newExcludedBundleID: String = ""
    @Environment(\.colorScheme) private var systemColorScheme

    private var effectiveColorScheme: ColorScheme {
        if let forcedColorScheme { return forcedColorScheme }
        switch model.preferences.themeMode {
        case .darkInk: return .dark
        case .lightPaper: return .light
        case .system: return systemColorScheme
        }
    }

    private var palette: FlexokiPalette {
        effectiveColorScheme == .dark ? .dark : .light
    }

    var body: some View {
        VStack(spacing: 0) {
            tabBar

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            Group {
                switch selectedTab {
                case .generalAndHotkeys:
                    generalAndHotkeysTab
                case .appearance:
                    appearanceTab
                case .clipboardAndPrivacy:
                    clipboardAndPrivacyTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.ground)
        .frame(minWidth: 520, idealWidth: 540, minHeight: 420, idealHeight: 440)
        .preferredColorScheme(effectiveColorScheme)
        .onAppear {
            model.refreshSystemPermissions()
        }
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(SettingsTab.allCases) { tab in
                let isActive = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbolName)
                            .font(.system(size: 12, weight: .medium))
                        Text(tab.title)
                            .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                    }
                    .foregroundStyle(isActive ? palette.accent : palette.textSecondary)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background {
                        if isActive {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(palette.elevated)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(palette.borderStrong, lineWidth: 1)
                                }
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 8)

            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(palette.accent)
                    .frame(width: 7, height: 7)
                Text("Capi")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.elevated)
    }

    // MARK: - Tab 1: 通用与快捷键

    @ViewBuilder
    private var generalAndHotkeysTab: some View {
        if model.isSnapshotMode {
            VStack(alignment: .leading, spacing: 14) {
                snapshotGroupedCard(title: "全局快捷键") {
                    launcherHotkeyRow
                    Divider().overlay(palette.border)
                    clipboardHotkeyRow
                }

                snapshotGroupedCard(title: "行为与系统权限") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("按 ↵ 自动粘贴到当前应用")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(palette.textPrimary)
                            Text("关闭时仅写入系统剪贴板（按 ⌘↵ 始终仅复制）")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.textSecondary)
                        }
                        Spacer()
                        snapshotSwitchPill(isOn: model.preferences.autoPasteOnReturn)
                    }
                    Divider().overlay(palette.border)
                    HStack {
                        Text("登录 macOS 时自动启动 Capi")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Spacer()
                        snapshotSwitchPill(isOn: model.isLaunchAtLoginEnabled)
                    }
                    Divider().overlay(palette.border)
                    accessibilityRow
                }
                Spacer(minLength: 0)
            }
            .padding(16)
        } else {
            Form {
                Section("全局快捷键") {
                    launcherHotkeyRow
                    clipboardHotkeyRow

                    HStack {
                        Spacer()
                        Button("恢复默认快捷键") {
                            model.updatePreferences {
                                $0.launcherHotkey = .defaultLauncher
                                $0.clipboardHotkey = .defaultClipboard
                            }
                        }
                        .controlSize(.small)
                    }
                }

                Section("行为与系统权限") {
                    Toggle(isOn: Binding(
                        get: { model.preferences.autoPasteOnReturn },
                        set: { value in model.updatePreferences { $0.autoPasteOnReturn = value } }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("按 ↵ 自动粘贴到当前应用")
                                .foregroundStyle(palette.textPrimary)
                            Text("关闭时仅写入系统剪贴板（按 ⌘↵ 始终仅复制）")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.textSecondary)
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { model.isLaunchAtLoginEnabled },
                        set: { value in model.setLaunchAtLogin(value) }
                    )) {
                        Text("登录 macOS 时自动启动 Capi")
                            .foregroundStyle(palette.textPrimary)
                    }

                    accessibilityRow
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
    }

    private var launcherHotkeyRow: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("呼出启动器")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                Text("支持连按两次修饰键（如 ⌘⌘）或常规组合键")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.textSecondary)
            }
            Spacer()
            ShortcutRecorderView(
                title: "呼出启动器",
                binding: Binding(
                    get: { model.preferences.launcherHotkey },
                    set: { newBinding in
                        model.updatePreferences { $0.launcherHotkey = newBinding }
                    }
                ),
                palette: palette,
                onRecordingStateChanged: onRecordingHotkey
            )
        }
    }

    private var clipboardHotkeyRow: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("直达剪贴板历史")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                Text("动态同步至启动器搜索栏右侧提示徽章")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.textSecondary)
            }
            Spacer()
            ShortcutRecorderView(
                title: "直达剪贴板历史",
                binding: Binding(
                    get: { model.preferences.clipboardHotkey },
                    set: { newBinding in
                        model.updatePreferences { $0.clipboardHotkey = newBinding }
                    }
                ),
                palette: palette,
                onRecordingStateChanged: onRecordingHotkey
            )
        }
    }

    private var accessibilityRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.isAccessibilityTrusted ? palette.running : palette.pinned)
                        .frame(width: 7, height: 7)
                    Text(model.isAccessibilityTrusted ? "辅助功能权限已开启" : "辅助功能权限未开启")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                }
                Text("用于按 ↵ 直接将剪贴板内容粘贴回前一个应用")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.textSecondary)
            }
            Spacer()
            if !model.isAccessibilityTrusted {
                Button {
                    _ = PasteService.requestAccessibilityPermission()
                    PasteService.openAccessibilitySettings()
                } label: {
                    Text("授权辅助功能")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(palette.ground)
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(palette.borderStrong, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
            }
            Button {
                model.refreshSystemPermissions()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 26, height: 26)
                    .background {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.ground)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(palette.borderStrong, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("刷新辅助功能权限状态")
        }
    }

    private func snapshotGroupedCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.textSecondary)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(palette.elevated)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(palette.borderStrong, lineWidth: 1)
            }
        }
    }

    private func snapshotSwitchPill(isOn: Bool) -> some View {
        Capsule(style: .continuous)
            .fill(isOn ? palette.accent : palette.borderStrong)
            .frame(width: 32, height: 18)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(FlexokiPalette.light.ground)
                    .frame(width: 14, height: 14)
                    .padding(2)
            }
    }

    // MARK: - Tab 2: 外观材质

    private var appearanceTab: some View {
        Form {
            Section("色彩主题") {
                Picker("主题模式", selection: Binding(
                    get: { model.preferences.themeMode },
                    set: { mode in model.updatePreferences { $0.themeMode = mode } }
                )) {
                    ForEach(ThemeMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 12) {
                    themeSwatchCard(
                        title: "宣纸浅色",
                        ground: FlexokiPalette.light.ground,
                        elevated: FlexokiPalette.light.elevated,
                        accent: FlexokiPalette.light.accent,
                        ink: FlexokiPalette.light.textPrimary,
                        isSelected: model.preferences.themeMode == .lightPaper
                    )
                    themeSwatchCard(
                        title: "墨韵深色",
                        ground: FlexokiPalette.dark.ground,
                        elevated: FlexokiPalette.dark.elevated,
                        accent: FlexokiPalette.dark.accent,
                        ink: FlexokiPalette.dark.textPrimary,
                        isSelected: model.preferences.themeMode == .darkInk
                    )
                }
                .padding(.vertical, 4)
            }

            Section("面板材质") {
                Picker("背景材质", selection: Binding(
                    get: { model.preferences.materialStyle },
                    set: { style in model.updatePreferences { $0.materialStyle = style } }
                )) {
                    ForEach(MaterialStyle.allCases, id: \.self) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.radioGroup)

                Text("默认纯色纸墨提供最高扫视对比度；液态玻璃在 macOS 26+ 使用原生 Liquid Glass，开启系统「降低透明度」时自动退回纯色纸墨。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func themeSwatchCard(
        title: String,
        ground: Color,
        elevated: Color,
        accent: Color,
        ink: Color,
        isSelected: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accent)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ink)
            }
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(elevated)
                .frame(height: 16)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(ground)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? palette.accent : palette.borderStrong, lineWidth: isSelected ? 1.5 : 1)
        }
    }

    // MARK: - Tab 3: 剪贴板与隐私

    private var clipboardAndPrivacyTab: some View {
        Form {
            Section("隐私保护") {
                Toggle(isOn: Binding(
                    get: { model.preferences.ignoreConcealedAndPasswordApps },
                    set: { value in model.updatePreferences { $0.ignoreConcealedAndPasswordApps = value } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动忽略密码管理器与机密剪贴板内容")
                            .foregroundStyle(palette.textPrimary)
                        Text("默认排除 1Password、Apple 密码、Bitwarden、Dashlane、KeePassXC 及 Concealed/Transient 标记")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.textSecondary)
                    }
                }

                Picker("历史保留上限", selection: Binding(
                    get: { model.preferences.maxClipboardItems },
                    set: { value in model.updatePreferences { $0.maxClipboardItems = value } }
                )) {
                    Text("100 条").tag(100)
                    Text("200 条（默认）").tag(200)
                    Text("500 条").tag(500)
                    Text("1000 条").tag(1000)
                }
            }

            Section("自定义排除应用（Bundle ID）") {
                HStack(spacing: 8) {
                    TextField("例如 com.example.vault", text: $newExcludedBundleID)
                        .font(.system(size: 12, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                    Button("添加") {
                        let trimmed = newExcludedBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        model.updatePreferences { prefs in
                            if !prefs.excludedBundleIDs.contains(trimmed) {
                                prefs.excludedBundleIDs.append(trimmed)
                            }
                        }
                        newExcludedBundleID = ""
                    }
                    .disabled(newExcludedBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if model.preferences.excludedBundleIDs.isEmpty {
                    Text("暂无额外排除的 Bundle ID")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                } else {
                    ForEach(model.preferences.excludedBundleIDs, id: \.self) { bundleID in
                        HStack {
                            Text(bundleID)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(palette.textPrimary)
                            Spacer()
                            Button {
                                model.updatePreferences { prefs in
                                    prefs.excludedBundleIDs.removeAll { $0 == bundleID }
                                }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(palette.danger)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("移除 \(bundleID)")
                        }
                    }
                }
            }

            Section("存储维护") {
                HStack {
                    Text("当前已存储 \(model.totalClipboardCount) 条记录")
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.textSecondary)
                    Spacer()
                    Button("清空未固定历史", role: .destructive) {
                        model.clearUnpinnedClipboard()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }
}
