import AppKit
import CapiCore
import SwiftUI

/// Exact Flexoki warm ink-and-paper palette defined in DESIGN.md.
struct FlexokiPalette: Sendable {
    let isDark: Bool

    let ground: Color
    let elevated: Color
    let hoverFill: Color
    let border: Color
    let borderStrong: Color

    let textPrimary: Color
    let textSecondary: Color
    /// Reserved strictly for structural dividers or subtle icon strokes — never readable text.
    let faint: Color

    let accent: Color
    let running: Color
    let link: Color
    let media: Color
    let pinned: Color
    let danger: Color

    let popoverShadow: Color
    let caretNSColor: NSColor
    let primaryTextNSColor: NSColor
    let placeholderNSColor: NSColor

    static let light = FlexokiPalette(
        isDark: false,
        ground: Color(hex: 0xFFFCF0),
        elevated: Color(hex: 0xF2F0E5),
        hoverFill: Color(hex: 0xF2F0E5).opacity(0.60),
        border: Color(hex: 0xE6E4D9),
        borderStrong: Color(hex: 0xDAD8CE),
        textPrimary: Color(hex: 0x100F0F),
        textSecondary: Color(hex: 0x6F6E69),
        faint: Color(hex: 0xB7B5AC),
        accent: Color(hex: 0xBC5215),
        running: Color(hex: 0x66800B),
        link: Color(hex: 0x24837B),
        media: Color(hex: 0x205EA6),
        pinned: Color(hex: 0xAD8301),
        danger: Color(hex: 0xAF3029),
        popoverShadow: Color(hex: 0x100F0F).opacity(0.14),
        caretNSColor: NSColor(hex: 0xBC5215),
        primaryTextNSColor: NSColor(hex: 0x100F0F),
        placeholderNSColor: NSColor(hex: 0x6F6E69)
    )

    static let dark = FlexokiPalette(
        isDark: true,
        ground: Color(hex: 0x100F0F),
        elevated: Color(hex: 0x1C1B1A),
        hoverFill: Color(hex: 0x282726).opacity(0.50),
        border: Color(hex: 0x282726),
        borderStrong: Color(hex: 0x343331),
        textPrimary: Color(hex: 0xCECDC3),
        textSecondary: Color(hex: 0x878580),
        faint: Color(hex: 0x575653),
        accent: Color(hex: 0xDA702C),
        running: Color(hex: 0x879A39),
        link: Color(hex: 0x3AA99F),
        media: Color(hex: 0x4385BE),
        pinned: Color(hex: 0xD0A215),
        danger: Color(hex: 0xD14D41),
        popoverShadow: Color(hex: 0x100F0F).opacity(0.36),
        caretNSColor: NSColor(hex: 0xDA702C),
        primaryTextNSColor: NSColor(hex: 0xCECDC3),
        placeholderNSColor: NSColor(hex: 0x878580)
    )

    static func resolve(colorScheme: ColorScheme, themeMode: ThemeMode) -> FlexokiPalette {
        switch themeMode {
        case .darkInk:
            return .dark
        case .lightPaper:
            return .light
        case .system:
            return colorScheme == .dark ? .dark : .light
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

enum CapiMotion {
    static func transition(reduceMotion: Bool) -> Animation {
        if reduceMotion {
            return .easeOut(duration: 0.12)
        }
        return .spring(response: 0.22, dampingFraction: 1.0)
    }
}

/// AppKit backdrop used as macOS 14–15 fallback for Liquid Glass mode.
struct VisualEffectBackdrop: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

/// Applies Solid Ink & Paper (default) or Tinted Liquid Glass (macOS 26+ `.glassEffect`, macOS 14–15 HUD fallback),
/// automatically degrading to opaque Solid Ink & Paper when Reduce Transparency is active.
struct CapiPanelSurfaceModifier: ViewModifier {
    let palette: FlexokiPalette
    let materialStyle: MaterialStyle
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let useGlass = (materialStyle == .liquidGlass) && !reduceTransparency

        if useGlass {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                content
                    .clipShape(shape)
                    .glassEffect(
                        .regular.tint(palette.ground.opacity(0.72)),
                        in: .rect(cornerRadius: cornerRadius)
                    )
                    .overlay {
                        shape
                            .strokeBorder(palette.borderStrong, lineWidth: 1)
                    }
            } else {
                fallbackGlassContent(content, shape: shape)
            }
            #else
            fallbackGlassContent(content, shape: shape)
            #endif
        } else {
            content
                .background {
                    shape
                        .fill(palette.ground.opacity(0.98))
                }
                .clipShape(shape)
                .overlay {
                    shape
                        .strokeBorder(palette.borderStrong, lineWidth: 1)
                }
        }
    }

    @ViewBuilder
    private func fallbackGlassContent(_ content: Content, shape: RoundedRectangle) -> some View {
        content
            .background {
                ZStack {
                    VisualEffectBackdrop(material: .hudWindow, blendingMode: .behindWindow)
                    palette.ground.opacity(0.78)
                }
                .clipShape(shape)
            }
            .clipShape(shape)
            .overlay {
                shape
                    .strokeBorder(palette.borderStrong, lineWidth: 1)
            }
    }
}

extension View {
    func capiPanelSurface(
        palette: FlexokiPalette,
        materialStyle: MaterialStyle,
        cornerRadius: CGFloat = 14
    ) -> some View {
        modifier(
            CapiPanelSurfaceModifier(
                palette: palette,
                materialStyle: materialStyle,
                cornerRadius: cornerRadius
            )
        )
    }
}

/// ScrollView in live mode; top-aligned clipped container in headless `ImageRenderer` snapshot mode
/// (since macOS `ImageRenderer` skips AppKit-backed `NSScrollView`).
struct SnapshotSafeScrollView<Content: View>: View {
    let isSnapshotMode: Bool
    let showsIndicators: Bool
    @ViewBuilder let content: () -> Content

    init(
        isSnapshotMode: Bool,
        showsIndicators: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isSnapshotMode = isSnapshotMode
        self.showsIndicators = showsIndicators
        self.content = content
    }

    var body: some View {
        if isSnapshotMode {
            Color.clear
                .overlay(alignment: .topLeading) {
                    content()
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .clipped()
        } else {
            ScrollView(.vertical, showsIndicators: showsIndicators) {
                content()
            }
        }
    }
}

/// Compact SF Mono keycap pill (`5pt` radius, `19pt` height, `20pt` min width, `1pt` border).
struct KeycapBadge: View {
    let text: String
    let palette: FlexokiPalette
    var emphasized: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(emphasized ? palette.textPrimary : palette.textSecondary)
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 19)
            .background {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(palette.elevated)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(palette.isDark ? palette.borderStrong : palette.border, lineWidth: 1)
            }
    }
}
