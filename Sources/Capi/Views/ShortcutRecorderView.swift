import AppKit
import CapiCore
import SwiftUI

/// Interactive macOS hotkey recorder supporting both bare modifier double-tap (`⌘⌘`, `⌥⌥`, `⌃⌃`, `⇧⇧`)
/// and standard modifier+key chords (`⇧⌘V`, etc.), with `Esc` cancel and `⌫`/`×` unbind.
struct ShortcutRecorderView: View {
    let title: String
    @Binding var binding: HotkeyBinding
    let palette: FlexokiPalette
    var onRecordingStateChanged: ((Bool) -> Void)?

    @State private var isRecording = false
    @State private var eventMonitor: Any?
    @State private var activeSingleModifier: ModifierTapKey?
    @State private var singleModifierInvalidated = false
    @State private var lastSingleReleaseTime: TimeInterval?
    @State private var lastSingleReleaseKey: ModifierTapKey?

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 6) {
                Button {
                    if isRecording {
                        stopRecording()
                    } else {
                        startRecording()
                    }
                } label: {
                    Text(isRecording ? "连按两次修饰键或按下组合键…" : binding.displayLabel)
                        .font(.system(size: isRecording ? 11.5 : 12, weight: .medium, design: isRecording ? .default : .monospaced))
                        .foregroundStyle(isRecording ? palette.accent : (binding.isDisabled ? palette.textSecondary : palette.textPrimary))
                        .padding(.horizontal, 10)
                        .frame(minWidth: 112, minHeight: 28)
                        .background {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isRecording ? palette.accent.opacity(palette.isDark ? 0.14 : 0.08) : palette.ground)
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(isRecording ? palette.accent : palette.borderStrong, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("录制\(title)快捷键，当前为\(binding.displayLabel)")

                if !binding.isDisabled && !isRecording {
                    Button {
                        binding = .disabled
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清除\(title)快捷键")
                }
            }

            if binding.conflictsWithInputSourceSwitch {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                    Text("可能与 macOS 切换输入法快捷键冲突")
                        .font(.system(size: 11, weight: .regular))
                }
                .foregroundStyle(palette.pinned)
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        isRecording = true
        activeSingleModifier = nil
        singleModifierInvalidated = false
        lastSingleReleaseTime = nil
        lastSingleReleaseKey = nil
        onRecordingStateChanged?(true)

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            handleRecordedEvent(event)
        }
    }

    private func stopRecording() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
        if isRecording {
            isRecording = false
            onRecordingStateChanged?(false)
        }
    }

    private func handleRecordedEvent(_ event: NSEvent) -> NSEvent? {
        guard isRecording else { return event }

        if event.type == .keyDown {
            let keyCode = UInt32(event.keyCode)
            let mods = convertModifiers(event.modifierFlags)

            // Esc cancels recording without modifying binding
            if keyCode == VirtualKeyCode.escape && mods.isEmpty {
                stopRecording()
                return nil
            }
            // Bare Backspace/Delete unbinds
            if (keyCode == VirtualKeyCode.delete || keyCode == 117) && mods.isEmpty {
                binding = .disabled
                stopRecording()
                return nil
            }
            // Standard chord requires at least one modifier (or a Function key F1–F12)
            let isFunctionKey = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111].contains(keyCode)
            if !mods.isEmpty || isFunctionKey {
                binding = .keyChord(keyCode: keyCode, modifiers: mods)
                stopRecording()
                return nil
            }
            return nil
        }

        if event.type == .flagsChanged {
            let tracked = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let now = ProcessInfo.processInfo.systemUptime

            if let single = singleModifierKey(from: tracked) {
                if activeSingleModifier == nil && !singleModifierInvalidated {
                    activeSingleModifier = single
                } else if activeSingleModifier != single {
                    singleModifierInvalidated = true
                }
            } else if tracked.isEmpty {
                defer {
                    activeSingleModifier = nil
                    singleModifierInvalidated = false
                }
                guard let released = activeSingleModifier, !singleModifierInvalidated else {
                    lastSingleReleaseTime = nil
                    lastSingleReleaseKey = nil
                    return nil
                }

                if let prevTime = lastSingleReleaseTime,
                   lastSingleReleaseKey == released,
                   (now - prevTime) <= 0.45
                {
                    binding = .doubleModifier(released)
                    stopRecording()
                } else {
                    lastSingleReleaseTime = now
                    lastSingleReleaseKey = released
                }
            } else {
                activeSingleModifier = nil
                singleModifierInvalidated = true
                lastSingleReleaseTime = nil
                lastSingleReleaseKey = nil
            }
            return nil
        }

        return event
    }

    private func convertModifiers(_ flags: NSEvent.ModifierFlags) -> HotkeyModifiers {
        var result: HotkeyModifiers = []
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.shift) { result.insert(.shift) }
        if flags.contains(.command) { result.insert(.command) }
        return result
    }

    private func singleModifierKey(from flags: NSEvent.ModifierFlags) -> ModifierTapKey? {
        switch flags {
        case .command: return .command
        case .option: return .option
        case .control: return .control
        case .shift: return .shift
        default: return nil
        }
    }
}
