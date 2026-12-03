import AppKit
import CapiCore
import SwiftUI

/// Root App Launcher surface (`660pt` wide, dynamic height up to `440pt`).
struct RootLauncherView: View {
    @Bindable var model: CapiAppModel
    let palette: FlexokiPalette

    var body: some View {
        VStack(spacing: 0) {
            searchHeader

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            resultListArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            footerBar
        }
    }

    // MARK: - Search Bar (`52pt` height, `16pt` horizontal padding)

    private var searchHeader: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(palette.textSecondary)
                .accessibilityHidden(true)

            SearchTextField(
                text: $model.launcherQuery,
                placeholder: "搜索应用、拼音或命令…",
                palette: palette,
                focusTrigger: model.searchFocusTrigger,
                isSnapshotMode: model.isSnapshotMode,
                onMoveUp: { model.moveSelection(delta: -1) },
                onMoveDown: { model.moveSelection(delta: 1) },
                onReturn: { cmd in model.handleReturn(commandModifier: cmd) },
                onTab: { _ in },
                onEscape: { model.handleEscape() }
            )

            if !model.preferences.clipboardHotkey.isDisabled {
                Button {
                    model.enterClipboardHistory()
                } label: {
                    HStack(spacing: 6) {
                        Text(model.preferences.clipboardHotkey.compactLabel)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.textPrimary)
                        Text("剪贴板")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.elevated)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(palette.borderStrong, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开剪贴板历史")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    // MARK: - Results List

    private var resultListArea: some View {
        Group {
            if model.rankedLauncherItems.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(palette.textSecondary)
                    Text("未找到匹配的应用或命令")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text("试试拼音首字母（如 wx、yy）或英文原名")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(palette.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    SnapshotSafeScrollView(isSnapshotMode: model.isSnapshotMode, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(model.launcherSections) { section in
                                Text(section.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .tracking(0.22)
                                    .foregroundStyle(palette.textSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.top, section.id == model.launcherSections.first?.id ? 6 : 10)
                                    .padding(.bottom, 3)

                                ForEach(section.rows) { ranked in
                                    let rowIndex = model.globalIndex(for: ranked.id) ?? 0
                                    let isSelected = rowIndex == model.selectedLauncherIndex
                                    let isHovered = !isSelected && model.hoveredLauncherID == ranked.id

                                    LauncherRowView(
                                        ranked: ranked,
                                        rowIndex: rowIndex,
                                        isSelected: isSelected,
                                        isHovered: isHovered,
                                        clipboardShortcutLabel: model.preferences.clipboardHotkey.compactLabel,
                                        palette: palette
                                    )
                                    .id(ranked.id)
                                    .onTapGesture {
                                        model.selectedLauncherIndex = rowIndex
                                        model.activateLauncherItem(ranked.item)
                                    }
                                    .onHover { hovering in
                                        if hovering {
                                            model.hoveredLauncherID = ranked.id
                                        } else if model.hoveredLauncherID == ranked.id {
                                            model.hoveredLauncherID = nil
                                        }
                                    }
                                    .contextMenu {
                                        contextMenuButtons(for: ranked.item)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                    }
                    .onChange(of: model.selectedLauncherIndex) { _, newIdx in
                        if model.rankedLauncherItems.indices.contains(newIdx) {
                            let targetID = model.rankedLauncherItems[newIdx].id
                            proxy.scrollTo(targetID, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func contextMenuButtons(for item: LauncherItem) -> some View {
        Button("打开") {
            model.activateLauncherItem(item)
        }
        if !item.isBuiltIn {
            Button("在访达中显示") {
                model.revealLauncherItem(item)
            }
            Button("复制路径") {
                model.copyLauncherItemPath(item)
            }
            if item.isRunning {
                Divider()
                Button("退出应用", role: .destructive) {
                    model.quitLauncherItem(item, force: false)
                }
                Button("强制退出", role: .destructive) {
                    model.quitLauncherItem(item, force: true)
                }
            }
        }
    }

    // MARK: - Footer Bar (`34pt`)

    private var footerBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(model.statusMessage != nil ? palette.running : palette.accent)
                    .frame(width: 7, height: 7)

                if let status = model.statusMessage {
                    Text(status)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.running)
                } else {
                    Text("Capi")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    Text("打开")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    KeycapBadge(text: "↵", palette: palette, emphasized: true)
                }

                if let selected = model.selectedLauncherItem, !selected.item.isBuiltIn {
                    HStack(spacing: 5) {
                        Text("访达")
                            .font(.system(size: 11.5, weight: .regular))
                            .foregroundStyle(palette.textSecondary)
                        KeycapBadge(text: "⌘↵", palette: palette)
                    }
                }

                Button {
                    model.toggleActionsPopover()
                } label: {
                    HStack(spacing: 5) {
                        Text("操作")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(model.isActionsPopoverOpen ? palette.accent : palette.textSecondary)
                        KeycapBadge(text: "⌘K", palette: palette, emphasized: model.isActionsPopoverOpen)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("更多操作")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
        .background(palette.elevated)
    }
}

/// Single `42pt` Launcher result row with full tonal selection fill + full `1pt` border (no one-sided bar).
private struct LauncherRowView: View {
    let ranked: RankedLauncherItem
    let rowIndex: Int
    let isSelected: Bool
    let isHovered: Bool
    let clipboardShortcutLabel: String
    let palette: FlexokiPalette

    var body: some View {
        HStack(spacing: 10) {
            iconSlot

            HStack(spacing: 8) {
                HighlightedTextView(
                    text: ranked.item.displayName,
                    matchedOffsets: ranked.match?.matchedCharacterOffsets ?? IndexSet(),
                    palette: palette,
                    fontSize: 13.5
                )

                if let proof = ranked.match?.pinyinProof, !proof.isEmpty {
                    Text(proof)
                        .font(.system(size: 11, weight: .medium, design: proof.allSatisfy(\.isASCII) ? .monospaced : .default))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 5)
                        .frame(height: 18)
                        .background {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(palette.accent.opacity(palette.isDark ? 0.14 : 0.10))
                        }
                        .lineLimit(1)
                }

                if let subtitle = secondarySubtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Text(ranked.item.categoryLabel)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(palette.textSecondary)

                if let badgeText = trailingKeycap {
                    KeycapBadge(text: badgeText, palette: palette, emphasized: isSelected)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 42)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.elevated)
            } else if isHovered {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.hoverFill)
            }
        }
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.borderStrong, lineWidth: 1)
            }
        }
        .contentShape(Rectangle())
    }

    private var iconSlot: some View {
        ZStack(alignment: .bottom) {
            Group {
                if let url = ranked.item.bundleURL {
                    Image(nsImage: AppIconCache.shared.icon(forBundleURL: url))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 24, height: 24)
                } else if let command = ranked.item.builtInCommand {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.elevated)
                            .overlay {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(palette.borderStrong, lineWidth: 1)
                            }
                        Image(systemName: command.symbolName)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(palette.accent)
                    }
                    .frame(width: 24, height: 24)
                }
            }
            .offset(y: ranked.item.isRunning ? -2 : 0)

            if ranked.item.isRunning {
                Circle()
                    .fill(palette.running)
                    .frame(width: 4, height: 4)
                    .offset(y: 3)
            }
        }
        .frame(width: 26, height: 30)
    }

    private var secondarySubtitle: String? {
        if let alt = ranked.item.alternateNames.first,
           alt.caseInsensitiveCompare(ranked.match?.pinyinProof ?? "") != .orderedSame
        {
            if ranked.item.isRunning {
                return "\(alt) · 运行中"
            }
            return alt
        }
        if ranked.item.isRunning {
            return "运行中"
        }
        return nil
    }

    private var trailingKeycap: String? {
        if ranked.item.builtInCommand == .clipboardHistory && !clipboardShortcutLabel.isEmpty {
            return clipboardShortcutLabel
        }
        if rowIndex < 9 {
            return "⌘\(rowIndex + 1)"
        }
        return nil
    }
}
