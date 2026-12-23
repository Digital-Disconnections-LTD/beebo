import AppKit
import Carbon.HIToolbox

// Compile with App/Shortcuts/*.swift. Pass --carbon for temporary test registrations. No microphone is used.
@main
@MainActor
struct ShortcutChecks {
    private final class TestRegistration: ShortcutRegistering {
        var active: ShortcutChord?
        var conflict: ShortcutChord?
        var send: ((Bool) -> Void)?

        func register(_ chord: ShortcutChord, onChange: @escaping (Bool) -> Void) throws {
            precondition(active == nil)
            if chord == conflict { throw CocoaError(.userCancelled) }
            active = chord
            send = onChange
        }

        func unregister() {
            active = nil
            send = nil
        }
    }

    static func main() throws {
        let suite = "ShortcutChecks.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let registration = TestRegistration()
        let shortcut = GlobalShortcut(defaults: defaults, registration: registration)
        var events: [String] = []
        shortcut.onPress = { events.append("down") }
        shortcut.onRelease = { events.append("up") }
        precondition(shortcut.display == "⌃⌥Space" && shortcut.isEnabled)
        precondition(shortcut.spokenName == "Control Option Space")
        shortcut.start()
        shortcut.start()
        precondition(registration.active == .standard)
        for value in [false, true, true, true, false, false, true] {
            registration.send?(value)
        }
        shortcut.beginRecording()
        precondition(events == ["down", "up", "down", "up"])
        precondition(registration.active == nil)

        let space = UInt16(kVK_Space)
        for flags: NSEvent.ModifierFlags in [[], .shift, .option, .command, [.shift, .option], [.control, .capsLock]] {
            shortcut.record(keyCode: space, flags: flags)
            precondition(shortcut.recordingError != nil && shortcut.isRecording)
        }
        let valid: NSEvent.ModifierFlags = [.control, .command]
        let withFunction = valid.union(.function)
        precondition(ShortcutChord(keyCode: space, flags: withFunction) == nil)
        precondition(ShortcutChord(keyCode: UInt16(kVK_F12), flags: withFunction)?.display == "⌃⌘F12")
        precondition(ShortcutChord(keyCode: UInt16(kVK_ANSI_Keypad2), flags: valid)?.display == "⌃⌘Keypad 2")
        shortcut.record(keyCode: UInt16(kVK_Return), flags: valid)
        precondition(shortcut.isRecording && shortcut.isDefault)
        let custom = ShortcutChord(keyCode: space, flags: valid)!
        registration.conflict = custom
        shortcut.record(keyCode: space, flags: valid)
        precondition(shortcut.isRecording && shortcut.recordingError != nil && shortcut.isDefault)
        shortcut.cancelRecording()
        precondition(registration.active == .standard && shortcut.recordingError == nil)

        registration.conflict = nil
        shortcut.beginRecording()
        shortcut.record(keyCode: space, flags: valid.union(.capsLock))
        precondition(registration.active == custom && shortcut.display == "⌃⌘Space")
        precondition(!shortcut.isRecording && shortcut.error == nil)
        registration.send?(true)
        shortcut.isEnabled = false
        precondition(events.suffix(2) == ["down", "up"] && registration.active == nil)
        shortcut.stop()

        let restored = GlobalShortcut(defaults: defaults, registration: registration)
        restored.start()
        precondition(!restored.isEnabled && restored.display == shortcut.display && registration.active == nil)
        registration.conflict = custom
        restored.isEnabled = true
        precondition(restored.error != nil && registration.active == nil)
        registration.conflict = nil
        restored.start()
        precondition(restored.error == nil && registration.active == custom)
        registration.conflict = .standard
        restored.reset()
        precondition(restored.recordingError != nil && !restored.isDefault)
        restored.cancelRecording()
        precondition(registration.active == custom)
        registration.conflict = nil
        restored.reset()
        precondition(restored.isDefault && registration.active == .standard)
        restored.stop()
        precondition(registration.active == nil)
        precondition(GlobalShortcut(defaults: defaults).isDefault)
        defaults.set(["keyCode": 255, "modifiers": 0], forKey: "shortcut.chord")
        precondition(GlobalShortcut(defaults: defaults).isDefault)
        let f5 = TestRegistration()
        let both = GlobalShortcut(defaults: defaults, registration: registration, f5Registration: f5)
        precondition(!both.f5Enabled && ShortcutChord.f5.display == "F5")
        precondition(ShortcutChord(keyCode: UInt16(kVK_F5), flags: .function) == nil)
        both.onPress = { events.append("down") }
        both.onRelease = { events.append("up") }
        both.start()
        f5.conflict = .f5
        both.f5Enabled = true
        precondition(both.f5Error != nil && both.error == nil && registration.active == .standard)
        f5.conflict = nil
        both.retryF5()
        both.start()
        precondition(f5.active == .f5 && both.f5Error == nil)
        let oldCustom = registration.send!
        let oldF5 = f5.send!
        events.removeAll()
        oldCustom(true)
        oldF5(true)
        oldCustom(false)
        oldF5(true)
        precondition(events == ["down"])
        both.f5Enabled = false
        precondition(events == ["down", "up"] && registration.active == .standard)
        both.f5Enabled = true
        both.beginRecording()
        precondition(registration.active == nil && f5.active == nil)
        both.cancelRecording()
        precondition(registration.active == .standard && f5.active == .f5)
        oldF5(true)
        oldCustom(true)
        precondition(events == ["down", "up"])
        f5.send?(true)
        registration.send?(true)
        oldCustom(false)
        f5.send?(false)
        precondition(events == ["down", "up", "down"])
        both.stop()
        precondition(events.last == "up" && registration.active == nil && f5.active == nil)
        registration.conflict = .standard
        let reloaded = GlobalShortcut(defaults: defaults, registration: registration, f5Registration: f5)
        reloaded.start()
        precondition(reloaded.f5Enabled && f5.active == .f5 && reloaded.error != nil && reloaded.f5Error == nil)
        registration.conflict = nil
        reloaded.start()
        reloaded.beginRecording()
        reloaded.record(keyCode: space, flags: valid)
        precondition(registration.active == custom && f5.active == .f5)
        reloaded.isEnabled = false
        precondition(registration.active == nil && f5.active == .f5)
        reloaded.stop()
        print("Passed chord validation, clashes, persistence, retry, overlap, stale callbacks and restoration.")
        if CommandLine.arguments.contains("--carbon") { try checkCarbon(useDefaults: false) }
        if CommandLine.arguments.contains("--standard-keys") { try checkCarbon(useDefaults: true) }
    }

    // Temporary F5 and Control–Option–Space registration is opt-in. Events stay app-local.
    private static func checkCarbon(useDefaults: Bool) throws {
        _ = NSApplication.shared
        let first = CarbonShortcut()
        let second = CarbonShortcut()
        defer { first.unregister(); second.unregister() }
        let flags: NSEvent.ModifierFlags = [.control, .option, .command, .shift]
        let a = useDefaults ? .f5 : ShortcutChord(keyCode: UInt16(kVK_F18), flags: flags)!
        let b = useDefaults ? .standard : ShortcutChord(keyCode: UInt16(kVK_F19), flags: flags)!
        var events: [String] = []
        try first.register(a) { events.append("A \($0)") }
        try second.register(b) { events.append("B \($0)") }
        let duplicate = CarbonShortcut()
        do {
            try duplicate.register(a) { _ in }
            duplicate.unregister()
            preconditionFailure("Carbon accepted a duplicate exclusive registration")
        } catch {
            precondition(error.localizedDescription.contains("already in use"))
        }
        let oldID = first.identifier
        precondition(oldID != second.identifier)
        func deliver(_ identifier: UInt32, _ kind: Int) {
            var event: EventRef?
            precondition(CreateEvent(nil, UInt32(kEventClassKeyboard), UInt32(kind),
                                     GetCurrentEventTime(), 0, &event) == noErr)
            defer { ReleaseEvent(event) }
            var id = EventHotKeyID(signature: CarbonShortcut.signature, id: identifier)
            precondition(SetEventParameter(event, UInt32(kEventParamDirectObject), UInt32(typeEventHotKeyID),
                                           MemoryLayout<EventHotKeyID>.size, &id) == noErr)
            SendEventToEventTarget(event, GetApplicationEventTarget())
        }
        deliver(oldID, kEventHotKeyPressed)
        deliver(second.identifier, kEventHotKeyPressed)
        first.unregister()
        try first.register(a) { events.append("new \($0)") }
        deliver(oldID, kEventHotKeyReleased)
        deliver(second.identifier, kEventHotKeyReleased)
        deliver(first.identifier, kEventHotKeyPressed)
        precondition(events == ["A true", "B true", "B false", "new true"])
        print("Passed two live Carbon registrations, exclusive conflict, app-local routing and stale ID rejection.")
    }
}
