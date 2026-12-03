import CapiCore
import SwiftUI

/// Top-level `660pt` panel shell switching smoothly between Root Launcher and Clipboard History,
/// with an anchored `⌘K` Contextual Actions Popover.
struct CapiPanelRootView: View {
    @Bindable var model: CapiAppModel
    var forcedColorScheme: ColorScheme?
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var effectiveColorScheme: ColorScheme {
        if let forcedColorScheme {
            return forcedColorScheme
        }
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
        ZStack(alignment: .bottomTrailing) {
            Group {
                switch model.surfaceMode {
                case .launcher:
                    RootLauncherView(model: model, palette: palette)
                case .clipboard:
                    ClipboardHistoryView(model: model, palette: palette)
                }
            }
            .frame(width: 660, height: model.desiredPanelHeight)
            .capiPanelSurface(
                palette: palette,
                materialStyle: model.preferences.materialStyle,
                cornerRadius: 14
            )
            .animation(CapiMotion.transition(reduceMotion: reduceMotion), value: model.surfaceMode)

            if model.isActionsPopoverOpen {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.isActionsPopoverOpen = false
                    }

                ActionsPopoverView(
                    actions: model.currentContextualActions,
                    selectedIndex: model.selectedActionIndex,
                    palette: palette,
                    onSelect: { action in
                        model.executeContextualAction(action)
                    },
                    onHover: { index in
                        model.selectedActionIndex = index
                    }
                )
                .padding(.trailing, 10)
                .padding(.bottom, 40)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing))
                )
            }
        }
        .frame(width: 660, height: model.desiredPanelHeight)
        .animation(CapiMotion.transition(reduceMotion: reduceMotion), value: model.isActionsPopoverOpen)
        .preferredColorScheme(effectiveColorScheme)
    }
}
