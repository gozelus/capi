import AppKit
import SwiftUI

/// Borderless, non-activating floating `NSPanel` anchored horizontally centered at `22%` from the top
/// of the screen currently containing the mouse cursor.
@MainActor
final class LauncherPanel: NSPanel {
    static let panelWidth: CGFloat = 660

    var onResignKeyDismiss: (() -> Void)?

    init(contentView: NSView) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: 440),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        self.isFloatingPanel = true
        self.level = .statusBar
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.isMovableByWindowBackground = false
        self.hidesOnDeactivate = false
        self.hasShadow = true
        self.isOpaque = false
        self.backgroundColor = .clear
        self.animationBehavior = .none
        self.contentView = contentView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Positions the panel on the screen currently containing `NSEvent.mouseLocation`,
    /// horizontally centered with top edge anchored at `22%` from the top of `visibleFrame`.
    func presentAtCursorScreen(height: CGFloat, reduceMotion: Bool) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMakeRect($0.frame.origin.x, $0.frame.origin.y, $0.frame.width, $0.frame.height).contains(mouseLocation) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let originX = (visible.midX - Self.panelWidth / 2.0).rounded()
        let topY = (visible.maxY - visible.height * 0.22).rounded()
        let originY = max(visible.minY + 24, topY - height)
        let targetFrame = NSRect(x: originX, y: originY, width: Self.panelWidth, height: height)

        setFrame(targetFrame, display: true)

        if reduceMotion {
            alphaValue = 1.0
            makeKeyAndOrderFront(nil)
        } else {
            alphaValue = 0.0
            makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.09
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().alphaValue = 1.0
            }
        }
    }

    /// Updates panel height keeping the top edge pinned in place so Launcher ↔ Clipboard morph expands downward cleanly.
    func updateHeightKeepingTopEdge(_ newHeight: CGFloat) {
        guard abs(frame.height - newHeight) > 0.5 else { return }
        let topY = frame.maxY
        let nextFrame = NSRect(
            x: frame.origin.x,
            y: topY - newHeight,
            width: Self.panelWidth,
            height: newHeight
        )
        setFrame(nextFrame, display: true)
    }

    func dismiss() {
        orderOut(nil)
    }
}
