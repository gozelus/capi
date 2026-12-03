import AppKit
import CapiCore
import SwiftUI

/// Split-pane Clipboard History workstation (`660 × 468pt`, `46%` feed / `54%` specimen preview).
struct ClipboardHistoryView: View {
    @Bindable var model: CapiAppModel
    let palette: FlexokiPalette
    @State private var lastTapEntryID: UUID?
    @State private var lastTapUptime: TimeInterval = 0

    var body: some View {
        VStack(spacing: 0) {
            searchHeader

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            filterStrip

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            splitWorkspace
                .frame(height: 344)

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            footerBar
        }
    }

    // MARK: - Search Header (`52pt`)

    private var searchHeader: some View {
        HStack(spacing: 10) {
            Button {
                model.returnToLauncher()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Esc")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                }
                .foregroundStyle(palette.textSecondary)
                .padding(.horizontal, 7)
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
            .accessibilityLabel("返回应用启动器")

            SearchTextField(
                text: $model.clipboardQuery,
                placeholder: "筛选剪贴板历史…",
                palette: palette,
                focusTrigger: model.searchFocusTrigger,
                isSnapshotMode: model.isSnapshotMode,
                onMoveUp: { model.moveSelection(delta: -1) },
                onMoveDown: { model.moveSelection(delta: 1) },
                onReturn: { cmd in model.handleReturn(commandModifier: cmd) },
                onTab: { shift in model.cycleClipboardFilter(backward: shift) },
                onEscape: { model.handleEscape() }
            )

            Text("\(model.filteredClipboardEntries.count) 条")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(palette.textSecondary)
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(palette.elevated)
                }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    // MARK: - Filter Strip (`36pt`, `Tab`-cycleable)

    private var filterStrip: some View {
        HStack(spacing: 6) {
            ForEach(ClipboardFilterCategory.allCases, id: \.self) { category in
                let isActive = model.clipboardFilter == category
                Button {
                    model.clipboardFilter = category
                } label: {
                    Text(category.displayName)
                        .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                        .foregroundStyle(isActive ? palette.accent : palette.textSecondary)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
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

            HStack(spacing: 4) {
                Text("切换")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(palette.textSecondary)
                KeycapBadge(text: "Tab", palette: palette)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
    }

    // MARK: - Split Workspace (`46%` feed / `54%` preview)

    private var splitWorkspace: some View {
        HStack(spacing: 0) {
            leftFeedPane
                .frame(width: 304)

            Rectangle()
                .fill(palette.border)
                .frame(width: 1)

            rightPreviewPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.elevated)
        }
    }

    private var leftFeedPane: some View {
        Group {
            if model.filteredClipboardEntries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(palette.textSecondary)
                    Text(model.clipboardQuery.isEmpty ? "暂无剪贴板记录" : "未找到匹配的记录")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Text(model.clipboardQuery.isEmpty ? "复制文本、颜色、图片或文件后将自动记录" : "尝试其他关键词或切换顶部分类")
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(palette.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    SnapshotSafeScrollView(isSnapshotMode: model.isSnapshotMode, showsIndicators: false) {
                        VStack(spacing: 2) {
                            ForEach(model.filteredClipboardEntries) { entry in
                                let isSelected = entry.id == model.selectedClipboardEntry?.id
                                let isHovered = !isSelected && model.hoveredClipboardID == entry.id

                                ClipboardFeedRowView(
                                    entry: entry,
                                    store: model.clipboardStore,
                                    isSelected: isSelected,
                                    isHovered: isHovered,
                                    palette: palette
                                )
                                .id(entry.id)
                                .onTapGesture {
                                    let now = ProcessInfo.processInfo.systemUptime
                                    model.selectedClipboardID = entry.id
                                    if lastTapEntryID == entry.id,
                                       (now - lastTapUptime) <= NSEvent.doubleClickInterval
                                    {
                                        lastTapEntryID = nil
                                        lastTapUptime = 0
                                        model.pasteClipboardEntry(entry)
                                    } else {
                                        lastTapEntryID = entry.id
                                        lastTapUptime = now
                                    }
                                }
                                .onHover { inside in
                                    if inside {
                                        model.hoveredClipboardID = entry.id
                                    } else if model.hoveredClipboardID == entry.id {
                                        model.hoveredClipboardID = nil
                                    }
                                }
                                .contextMenu {
                                    Button("粘贴到当前应用") {
                                        model.pasteClipboardEntry(entry)
                                    }
                                    Button("仅复制到剪贴板") {
                                        model.copyClipboardEntryOnly(entry)
                                    }
                                    Button(entry.isPinned ? "取消固定" : "固定") {
                                        model.togglePinClipboardEntry(entry)
                                    }
                                    Divider()
                                    Button("删除此条", role: .destructive) {
                                        model.deleteClipboardEntry(entry)
                                    }
                                }
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: model.selectedClipboardID) { _, newID in
                        if let newID {
                            proxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var rightPreviewPane: some View {
        if let entry = model.selectedClipboardEntry {
            VStack(spacing: 0) {
                previewContent(for: entry)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle()
                    .fill(palette.border)
                    .frame(height: 1)

                metadataTable(for: entry)
            }
        } else {
            VStack(spacing: 6) {
                Text("选择一条记录以预览")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func previewContent(for entry: ClipboardEntry) -> some View {
        switch entry.content {
        case .text(let value):
            SnapshotSafeScrollView(isSnapshotMode: model.isSnapshotMode, showsIndicators: true) {
                Text(value)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .lineSpacing(5)
                    .foregroundStyle(palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(14)
            }

        case .url(let urlString):
            SnapshotSafeScrollView(isSnapshotMode: model.isSnapshotMode, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "link")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.link)
                        Text("链接地址")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.link)
                    }

                    Text(urlString)
                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                        .lineSpacing(5)
                        .foregroundStyle(palette.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(14)
            }

        case .color(let color):
            VStack(alignment: .leading, spacing: 14) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(.sRGB, red: color.r, green: color.g, blue: color.b, opacity: color.a))
                    .frame(maxWidth: .infinity)
                    .frame(height: 92)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(palette.borderStrong, lineWidth: 1)
                    }

                VStack(alignment: .leading, spacing: 8) {
                    colorValueRow(label: "HEX", value: color.hexWithAlpha)
                    colorValueRow(
                        label: "RGB",
                        value: "rgb(\(Int((color.r * 255).rounded())), \(Int((color.g * 255).rounded())), \(Int((color.b * 255).rounded())))"
                    )
                    if color.a < 0.999 {
                        colorValueRow(label: "ALPHA", value: "\(Int((color.a * 100).rounded()))%")
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(14)

        case .image(let metadata):
            let url = model.clipboardStore.imageURL(for: metadata)
            VStack {
                if let nsImage = NSImage(contentsOf: url) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 205)
                        .padding(8)
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(palette.ground)
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(palette.border, lineWidth: 1)
                        }
                } else {
                    Text("无法读取图片文件")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .filePaths(let paths):
            SnapshotSafeScrollView(isSnapshotMode: model.isSnapshotMode, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(paths, id: \.self) { path in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "doc")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(palette.link)
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(URL(fileURLWithPath: path).lastPathComponent)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(palette.textPrimary)
                                Text(path)
                                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                                    .foregroundStyle(palette.textSecondary)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
        }
    }

    private func colorValueRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.textPrimary)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(palette.ground)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        }
    }

    private func metadataTable(for entry: ClipboardEntry) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text("来源应用")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(palette.textSecondary)
                Spacer()
                HStack(spacing: 5) {
                    if let icon = AppIconCache.shared.icon(forBundleIdentifier: entry.sourceBundleID) {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 14, height: 14)
                    }
                    Text(entry.sourceAppName ?? "未知应用")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                }
            }

            HStack {
                Text("类型与大小")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(palette.textSecondary)
                Spacer()
                Text(typeAndSizeDescription(for: entry))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.textPrimary)
            }

            HStack {
                Text("复制时间")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(palette.textSecondary)
                Spacer()
                Text(Self.exactTimeFormatter.string(from: entry.copiedAt))
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func typeAndSizeDescription(for entry: ClipboardEntry) -> String {
        switch entry.content {
        case .text:
            return "文本 · \(entry.characterCount ?? 0) 字符"
        case .url:
            return "链接 · \(entry.characterCount ?? 0) 字符"
        case .color(let color):
            return "颜色 · \(color.hex)"
        case .image(let meta):
            let kb = max(1, meta.byteSize / 1024)
            return "图片 · \(meta.pixelWidth)×\(meta.pixelHeight) · \(kb) KB"
        case .filePaths(let paths):
            return "文件 · \(paths.count) 项"
        }
    }

    private static let exactTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "MM-dd HH:mm:ss"
        return df
    }()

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
                    Text("剪贴板历史")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    Text(model.preferences.autoPasteOnReturn ? "粘贴" : "复制")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    KeycapBadge(text: "↵", palette: palette, emphasized: true)
                }

                HStack(spacing: 5) {
                    Text("固定")
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(palette.textSecondary)
                    KeycapBadge(text: "⌘P", palette: palette)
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
                .accessibilityLabel("更多剪贴板操作")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
        .background(palette.elevated)
    }
}

/// Compact `36pt` Clipboard feed row.
private struct ClipboardFeedRowView: View {
    let entry: ClipboardEntry
    let store: ClipboardStore
    let isSelected: Bool
    let isHovered: Bool
    let palette: FlexokiPalette

    var body: some View {
        HStack(spacing: 8) {
            semanticBadge

            Text(entry.displaySummary)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 6)

            if entry.isPinned {
                Image(systemName: "star.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.pinned)
                    .accessibilityLabel("已固定")
            }

            Text(relativeTimestamp(for: entry.copiedAt))
                .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(palette.textSecondary)
        }
        .padding(.horizontal, 8)
        .frame(height: 36)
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

    @ViewBuilder
    private var semanticBadge: some View {
        switch entry.content {
        case .text:
            Image(systemName: "doc.text")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.textSecondary)
                .frame(width: 18, height: 18)

        case .url:
            Image(systemName: "link")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.link)
                .frame(width: 18, height: 18)

        case .color(let color):
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color(.sRGB, red: color.r, green: color.g, blue: color.b, opacity: color.a))
                .frame(width: 16, height: 16)
                .overlay {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(palette.borderStrong, lineWidth: 1)
                }
                .frame(width: 18, height: 18)

        case .image(let meta):
            let url = store.imageURL(for: meta)
            if let nsImage = NSImage(contentsOf: url) {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(palette.borderStrong, lineWidth: 1)
                    }
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.media)
                    .frame(width: 18, height: 18)
            }

        case .filePaths:
            Image(systemName: "folder")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.link)
                .frame(width: 18, height: 18)
        }
    }

    private func relativeTimestamp(for date: Date) -> String {
        let elapsed = max(0, Date().timeIntervalSince(date))
        if elapsed < 60 { return "刚刚" }
        if elapsed < 3600 { return "\(Int(elapsed / 60))m" }
        if elapsed < 86_400 { return "\(Int(elapsed / 3600))h" }
        if elapsed < 172_800 { return "昨天" }
        return "\(Int(elapsed / 86_400))d"
    }
}
