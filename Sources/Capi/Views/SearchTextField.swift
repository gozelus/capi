import AppKit
import SwiftUI

/// Borderless native `NSTextField` wrapper providing Burnt Orange insertion caret, instant focus on summon,
/// `0ms` debounce text updates, and clean interception of Launcher/Clipboard navigation keys without beeping.
struct SearchTextField: View {
    @Binding var text: String
    let placeholder: String
    let palette: FlexokiPalette
    let focusTrigger: Int
    let isSnapshotMode: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onReturn: (_ commandPressed: Bool) -> Void
    let onTab: (_ shiftPressed: Bool) -> Void
    let onEscape: () -> Void

    var body: some View {
        if isSnapshotMode {
            // Pure SwiftUI representation used exclusively during headless ImageRenderer snapshots
            HStack(spacing: 1) {
                if text.isEmpty {
                    Rectangle()
                        .fill(palette.accent)
                        .frame(width: 1.5, height: 19)
                    Text(placeholder)
                        .font(.system(size: 16, weight: .regular))
                        .tracking(-0.16)
                        .foregroundStyle(palette.textSecondary)
                } else {
                    Text(text)
                        .font(.system(size: 16, weight: .regular))
                        .tracking(-0.16)
                        .foregroundStyle(palette.textPrimary)
                    Rectangle()
                        .fill(palette.accent)
                        .frame(width: 1.5, height: 19)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            AppKitSearchFieldRepresentable(
                text: $text,
                placeholder: placeholder,
                palette: palette,
                focusTrigger: focusTrigger,
                onMoveUp: onMoveUp,
                onMoveDown: onMoveDown,
                onReturn: onReturn,
                onTab: onTab,
                onEscape: onEscape
            )
            .frame(height: 24)
        }
    }
}

private struct AppKitSearchFieldRepresentable: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let palette: FlexokiPalette
    let focusTrigger: Int
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onReturn: (_ commandPressed: Bool) -> Void
    let onTab: (_ shiftPressed: Bool) -> Void
    let onEscape: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> CapiNativeTextField {
        let field = CapiNativeTextField()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 16, weight: .regular)
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = context.coordinator
        applyPalette(to: field)
        field.stringValue = text
        return field
    }

    func updateNSView(_ nsView: CapiNativeTextField, context: Context) {
        context.coordinator.parent = self
        applyPalette(to: nsView)

        if nsView.stringValue != text {
            nsView.stringValue = text
        }

        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            DispatchQueue.main.async {
                guard let window = nsView.window else { return }
                window.makeFirstResponder(nsView)
                if let editor = nsView.currentEditor() as? NSTextView {
                    editor.insertionPointColor = palette.caretNSColor
                    editor.selectedRange = NSRange(location: nsView.stringValue.utf16.count, length: 0)
                }
            }
        } else if let editor = nsView.currentEditor() as? NSTextView {
            editor.insertionPointColor = palette.caretNSColor
        }
    }

    private func applyPalette(to field: CapiNativeTextField) {
        field.textColor = palette.primaryTextNSColor
        field.caretColor = palette.caretNSColor
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .font: NSFont.systemFont(ofSize: 16, weight: .regular),
                .foregroundColor: palette.placeholderNSColor,
                .kern: -0.16,
                .paragraphStyle: paragraph
            ]
        )
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: AppKitSearchFieldRepresentable
        var lastFocusTrigger: Int = -1

        init(_ parent: AppKitSearchFieldRepresentable) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            let value = field.stringValue
            if parent.text != value {
                parent.text = value
            }
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            // Respect active IME composition (e.g., Chinese Pinyin input candidate window)
            if textView.hasMarkedText() {
                return false
            }

            switch commandSelector {
            case #selector(NSResponder.moveUp(_:)):
                parent.onMoveUp()
                return true
            case #selector(NSResponder.moveDown(_:)):
                parent.onMoveDown()
                return true
            case #selector(NSResponder.insertNewline(_:)),
                 #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
                let flags = NSApp.currentEvent?.modifierFlags ?? []
                parent.onReturn(flags.contains(.command))
                return true
            case #selector(NSResponder.insertTab(_:)):
                parent.onTab(false)
                return true
            case #selector(NSResponder.insertBacktab(_:)):
                parent.onTab(true)
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onEscape()
                return true
            default:
                return false
            }
        }
    }
}

/// Subclass ensuring Burnt Orange caret color is applied on focus and standard editing shortcuts
/// (`⌘A`, `⌘C`, `⌘V`, `⌘X`, `⌘Z`, `⇧⌘Z`) work reliably inside a `.nonactivatingPanel`.
final class CapiNativeTextField: NSTextField {
    var caretColor: NSColor = NSColor(hex: 0xDA702C)

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if let editor = currentEditor() as? NSTextView {
            editor.insertionPointColor = caretColor
        }
        return result
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown,
              let editor = currentEditor(),
              window?.firstResponder === editor
        else {
            return super.performKeyEquivalent(with: event)
        }

        let mods = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if mods == .command {
            switch key {
            case "a":
                editor.selectAll(nil)
                return true
            case "c":
                editor.copy(nil)
                return true
            case "v":
                editor.paste(nil)
                return true
            case "x":
                editor.cut(nil)
                return true
            case "z":
                editor.undoManager?.undo()
                return true
            default:
                break
            }
        } else if mods == [.command, .shift], key == "z" {
            editor.undoManager?.redo()
            return true
        }

        return super.performKeyEquivalent(with: event)
    }
}
