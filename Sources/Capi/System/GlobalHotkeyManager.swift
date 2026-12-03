import AppKit
import CapiCore
import Carbon.HIToolbox
import Foundation

/// Registers user-configured global hotkeys using Carbon `RegisterEventHotKey` for chords
/// and bare-tap `flagsChanged` monitors with `CGEventSource` key-down guards for modifier double-taps.
@MainActor
final class GlobalHotkeyManager {
    enum Action: UInt32 {
        case launcher = 1
        case clipboard = 2
    }

    private final class DoubleModifierDetector {
        let targetKey: ModifierTapKey
        let action: Action
        let onTrigger: @MainActor () -> Void

        private var activePressUptime: TimeInterval?
        private var pressInvalidated = false
        private var lastValidReleaseUptime: TimeInterval?
        private var lastHandledEventTimestamp: TimeInterval = -1

        private static let trackedMask: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
        private static let maxBareTapDuration: TimeInterval = 0.28
        private static let maxDoubleTapGap: TimeInterval = 0.36

        init(targetKey: ModifierTapKey, action: Action, onTrigger: @escaping @MainActor () -> Void) {
            self.targetKey = targetKey
            self.action = action
            self.onTrigger = onTrigger
        }

        private var targetFlag: NSEvent.ModifierFlags {
            switch targetKey {
            case .command: return .command
            case .option: return .option
            case .control: return .control
            case .shift: return .shift
            }
        }

        @MainActor
        func handleFlagsChanged(_ event: NSEvent) {
            if abs(event.timestamp - lastHandledEventTimestamp) < 0.0005 {
                return
            }
            lastHandledEventTimestamp = event.timestamp

            let relevant = event.modifierFlags.intersection(Self.trackedMask)
            let now = ProcessInfo.processInfo.systemUptime

            if relevant == targetFlag {
                if activePressUptime == nil && !pressInvalidated {
                    activePressUptime = now
                }
            } else if relevant.isEmpty {
                defer {
                    activePressUptime = nil
                    pressInvalidated = false
                }
                guard let pressStart = activePressUptime, !pressInvalidated else {
                    lastValidReleaseUptime = nil
                    return
                }
                let heldDuration = now - pressStart
                let secondsSinceKeyDown = CGEventSource.secondsSinceLastEventType(
                    .combinedSessionState,
                    eventType: .keyDown
                )
                let isValidBareTap = heldDuration <= Self.maxBareTapDuration
                    && secondsSinceKeyDown > (heldDuration + 0.01)

                guard isValidBareTap else {
                    lastValidReleaseUptime = nil
                    return
                }

                if let prevRelease = lastValidReleaseUptime,
                   (now - prevRelease) <= Self.maxDoubleTapGap
                {
                    lastValidReleaseUptime = nil
                    onTrigger()
                } else {
                    lastValidReleaseUptime = now
                }
            } else {
                // Another modifier was pressed alongside the target -> chord, not bare tap.
                activePressUptime = nil
                pressInvalidated = true
                lastValidReleaseUptime = nil
            }
        }
    }

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [Action: EventHotKeyRef] = [:]
    private var doubleTapDetectors: [DoubleModifierDetector] = []
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?

    private var onLauncherTriggered: (@MainActor () -> Void)?
    private var onClipboardTriggered: (@MainActor () -> Void)?
    private var isPaused = false

    private static let hotKeySignature: OSType = 0x4341_5049 // 'CAPI'

    init() {
        installCarbonHandler()
    }

    deinit {
        // Explicit unregister is invoked during app termination on MainActor.
    }

    func configure(
        launcher: HotkeyBinding,
        clipboard: HotkeyBinding,
        onLauncher: @escaping @MainActor () -> Void,
        onClipboard: @escaping @MainActor () -> Void
    ) {
        self.onLauncherTriggered = onLauncher
        self.onClipboardTriggered = onClipboard
        applyBindings(launcher: launcher, clipboard: clipboard)
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
    }

    func teardown() {
        clearAllBindings()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func applyBindings(launcher: HotkeyBinding, clipboard: HotkeyBinding) {
        clearAllBindings()
        register(binding: launcher, for: .launcher)
        register(binding: clipboard, for: .clipboard)
        installFlagsMonitorsIfNeeded()
    }

    private func clearAllBindings() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        doubleTapDetectors.removeAll()
        removeFlagsMonitors()
    }

    private func register(binding: HotkeyBinding, for action: Action) {
        switch binding {
        case .disabled:
            return
        case .keyChord(let keyCode, let modifiers):
            let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: action.rawValue)
            var hotKeyRef: EventHotKeyRef?
            let status = RegisterEventHotKey(
                keyCode,
                modifiers.carbonModifierFlags,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &hotKeyRef
            )
            if status == noErr, let ref = hotKeyRef {
                hotKeyRefs[action] = ref
            }
        case .doubleModifier(let tapKey):
            let detector = DoubleModifierDetector(targetKey: tapKey, action: action) { [weak self] in
                guard let self, !self.isPaused else { return }
                self.dispatch(action: action)
            }
            doubleTapDetectors.append(detector)
        }
    }

    private func installFlagsMonitorsIfNeeded() {
        guard !doubleTapDetectors.isEmpty else { return }

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleFlagsChanged(event)
            }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleFlagsChanged(event)
            }
            return event
        }
    }

    private func removeFlagsMonitors() {
        if let monitor = globalFlagsMonitor {
            NSEvent.removeMonitor(monitor)
            globalFlagsMonitor = nil
        }
        if let monitor = localFlagsMonitor {
            NSEvent.removeMonitor(monitor)
            localFlagsMonitor = nil
        }
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        guard !isPaused else { return }
        for detector in doubleTapDetectors {
            detector.handleFlagsChanged(event)
        }
    }

    private func dispatch(action: Action) {
        switch action {
        case .launcher:
            onLauncherTriggered?()
        case .clipboard:
            onClipboardTriggered?()
        }
    }

    private func installCarbonHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, eventRef, userData in
            guard let eventRef, let userData else { return noErr }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, hotKeyID.signature == GlobalHotkeyManager.hotKeySignature else {
                return noErr
            }
            let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            let rawID = hotKeyID.id
            MainActor.assumeIsolated {
                guard !manager.isPaused, let action = Action(rawValue: rawID) else { return }
                manager.dispatch(action: action)
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            selfPointer,
            &eventHandlerRef
        )
    }
}
