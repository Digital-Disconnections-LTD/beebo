import AppKit
import Observation

@MainActor
@Observable
final class GlobalShortcut {
    private let defaults: UserDefaults
    private let registration: any ShortcutRegistering
    private var started = false
    private let f5Registration: any ShortcutRegistering
    private enum Source { case custom, f5 }
    private var generations: [Source: UUID] = [:]
    private var held: Set<Source> = []
    private(set) var f5Error: String?
    private(set) var chord: ShortcutChord
    private(set) var error: String?
    private(set) var recordingError: String?
    private(set) var isRecording = false
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?

    var display: String { chord.display }
    var spokenName: String { chord.spokenName }
    var isDefault: Bool { chord == .standard }
    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: "shortcut.enabled")
            if !isEnabled { deactivate(.custom) }
            if isRecording { cancelRecording() }
            else if isEnabled { activate() }
        }
    }

    var f5Enabled: Bool {
        didSet {
            guard f5Enabled != oldValue else { return }
            defaults.set(f5Enabled, forKey: "shortcut.f5Enabled")
            if f5Enabled { retryF5() } else { deactivate(.f5) }
        }
    }

    init(defaults: UserDefaults = .standard,
         registration: any ShortcutRegistering = CarbonShortcut(),
         f5Registration: any ShortcutRegistering = CarbonShortcut()) {
        self.f5Registration = f5Registration
        f5Enabled = defaults.bool(forKey: "shortcut.f5Enabled")
        self.defaults = defaults
        self.registration = registration
        isEnabled = defaults.object(forKey: "shortcut.enabled") as? Bool ?? true
        let saved = defaults.dictionary(forKey: "shortcut.chord") as? [String: UInt32]
        if let key = saved?["keyCode"], let modifiers = saved?["modifiers"],
           let value = ShortcutChord(validating: key, modifiers: modifiers) {
            chord = value
        } else {
            chord = .standard
        }
    }

    func start() {
        started = true
        activate()
        retryF5()
    }

    func stop() {
        started = false
        isRecording = false
        recordingError = nil
        deactivate(.custom)
        deactivate(.f5)
    }

    func beginRecording() {
        guard started, isEnabled, !isRecording else { return }
        isRecording = true
        recordingError = nil
        deactivate(.custom)
        deactivate(.f5)
    }

    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
        recordingError = nil
        activate()
        retryF5()
    }

    func record(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        guard isRecording else { return }
        guard let candidate = ShortcutChord(keyCode: keyCode, flags: flags) else {
            recordingError = ShortcutChord.instructions
            return
        }
        apply(candidate)
    }

    func reset() {
        beginRecording()
        apply(.standard)
    }

    private func apply(_ candidate: ShortcutChord) {
        guard isRecording else { return }
        // Only persist a replacement once macOS accepts it. Cancel always
        // restores the last accepted chord, even after several failed attempts.
        do {
            try register(candidate, source: .custom)
            chord = candidate
            defaults.set(["keyCode": chord.keyCode, "modifiers": chord.modifiers], forKey: "shortcut.chord")
            isRecording = false
            recordingError = nil
            retryF5()
        } catch {
            recordingError = error.localizedDescription
        }
    }

    func retryF5() {
        guard started, f5Enabled, !isRecording, generations[.f5] == nil else { return }
        do {
            try register(.f5, source: .f5)
            f5Error = nil
        } catch {
            f5Error = error.localizedDescription
        }
    }

    private func register(_ shortcut: ShortcutChord, source: Source) throws {
        let generation = UUID()
        let registrar = source == .custom ? registration : f5Registration
        try registrar.register(shortcut) { [weak self] pressed in
            guard let self, self.generations[source] == generation else { return }
            self.setHeld(source, pressed)
        }
        generations[source] = generation
    }

    private func activate() {
        guard started, isEnabled, !isRecording, generations[.custom] == nil else { return }
        do {
            try register(chord, source: .custom)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func deactivate(_ source: Source) {
        generations[source] = nil
        switch source {
        case .custom:
            registration.unregister()
            error = nil
        case .f5:
            f5Registration.unregister()
            f5Error = nil
        }
        setHeld(source, false)
    }

    // Both keys drive the same hold/toggle action. Ignore auto-repeat and
    // release only after the last key lifts, including when a key is disabled.
    private func setHeld(_ source: Source, _ pressed: Bool) {
        if pressed {
            if held.insert(source).inserted && held.count == 1 { onPress?() }
        } else if held.remove(source) != nil && held.isEmpty {
            onRelease?()
        }
    }
}
