import SwiftUI

/// Transient floating Contextual Actions Popover (`236pt` wide, `10pt` radius) anchored above `操作 ⌘K`.
struct ActionsPopoverView: View {
    let actions: [ContextualAction]
    let selectedIndex: Int
    let palette: FlexokiPalette
    let onSelect: (ContextualAction) -> Void
    let onHover: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                if action.isDestructive && index > 0 && !actions[index - 1].isDestructive {
                    Rectangle()
                        .fill(palette.border)
                        .frame(height: 1)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 3)
                }

                let isSelected = index == selectedIndex
                Button {
                    onSelect(action)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: action.symbolName)
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 16, alignment: .center)
                            .foregroundStyle(action.isDestructive ? palette.danger : palette.textSecondary)

                        Text(action.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(action.isDestructive ? palette.danger : palette.textPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 8)

                        KeycapBadge(text: action.shortcut, palette: palette)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(palette.elevated)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(palette.borderStrong, lineWidth: 1)
                                }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside {
                        onHover(index)
                    }
                }
            }
        }
        .padding(6)
        .frame(width: 236)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(palette.ground)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.borderStrong, lineWidth: 1)
        }
        .shadow(
            color: palette.popoverShadow,
            radius: palette.isDark ? 16 : 14,
            x: 0,
            y: palette.isDark ? 10 : 8
        )
    }
}
