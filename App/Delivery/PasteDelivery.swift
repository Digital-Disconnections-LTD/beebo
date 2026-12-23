import AppKit
import Carbon.HIToolbox

/// A one-shot request. The sandbox cannot verify the focused field or confirm
/// insertion. Studio retains the transcript for manual recovery in either case.
@MainActor
final class PasteDelivery: NSObject {
    struct Target: Equatable {
        let pid: pid_t
        // NSRunningApplication equality identifies the process even after PID reuse.
        let identity: NSObject
    }

    struct Environment {
        let notifications: NotificationCenter
        let frontmost: @MainActor () -> Target?
        let permitted: @MainActor () -> Bool
        let secure: @MainActor () -> Bool
        let modifiersHeld: @MainActor () -> Bool
        let preparePaste: @MainActor (pid_t) -> (@MainActor () -> Void)?
    }

    static var authorized: Bool { CGPreflightPostEventAccess() }

    /// Only call from the explicit permission button in Settings.
    static func requestAccess() {
        _ = CGRequestPostEventAccess()
    }

    private let pasteboard: NSPasteboard
    private let environment: Environment
    private var session: (target: Target, count: Int)?
    private var reason: String?

    convenience init(pasteboard: NSPasteboard = .general) {
        self.init(pasteboard: pasteboard, environment: Environment(
            notifications: NSWorkspace.shared.notificationCenter,
            frontmost: {
                guard let app = NSWorkspace.shared.frontmostApplication,
                      app.activationPolicy == .regular, app.isActive, !app.isTerminated,
                      app.processIdentifier > 0, app.processIdentifier != getpid()
                else { return nil }
                return Target(pid: app.processIdentifier, identity: app)
            },
            permitted: { Self.authorized },
            secure: { IsSecureEventInputEnabled() },
            modifiersHeld: {
                let modifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn]
                return !CGEventSource.flagsState(.combinedSessionState).intersection(modifiers).isEmpty
            },
            preparePaste: { Self.prepareEvents(pid: $0) }
        ))
    }

    init(pasteboard: NSPasteboard, environment: Environment) {
        self.pasteboard = pasteboard
        self.environment = environment
        super.init()
    }

    func begin() {
        cancel()
        // An intervening switch invalidates this request even if the user switches back.
        for name in [NSWorkspace.didDeactivateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.willSleepNotification] {
            environment.notifications.addObserver(self, selector: #selector(switched(_:)), name: name, object: nil)
        }
        guard let target = environment.frontmost() else { reason = "No target app"; return }
        guard !environment.secure() else { reason = "Secure input"; return }
        guard environment.permitted() else { reason = "Paste access unavailable"; return }
        session = (target, pasteboard.changeCount)
    }

    @objc private func switched(_ notification: Notification) {
        reason = "App changed"
    }

    func cancel() {
        environment.notifications.removeObserver(self)
        session = nil
        reason = nil
    }

    private func blocked(_ target: Target, count: Int) -> String? {
        if let reason { return reason }
        if environment.frontmost() != target { return "App changed" }
        if environment.secure() { return "Secure input" }
        if !environment.permitted() { return "Paste access unavailable" }
        if environment.modifiersHeld() { return "Modifier held" }
        if pasteboard.changeCount != count { return "Clipboard changed" }
        return nil
    }

    func deliver(_ text: String) -> String {
        defer { cancel() }
        func saved(_ why: String) -> String { "\(why) · Saved in Beebo" }
        guard let session else { return saved(reason ?? "No target app") }
        self.session = nil
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "No speech" }
        if let why = blocked(session.target, count: session.count) { return saved(why) }
        guard let paste = environment.preparePaste(session.target.pid) else { return saved("Paste unavailable") }
        if let why = blocked(session.target, count: session.count) { return saved(why) }

        // Never inspect or restore the old contents. A change of ownership
        // during or after our write must not trigger a paste of unrelated data.
        let count = pasteboard.prepareForNewContents(with: .currentHostOnly)
        guard count == pasteboard.changeCount, pasteboard.setString(text, forType: .string)
        else { return saved("Couldn’t copy") }
        if let why = blocked(session.target, count: count) { return saved(why) }
        paste()
        return "Paste requested"
    }

    private static func prepareEvents(pid: pid_t) -> (@MainActor () -> Void)? {
        // A physical US V can be a different command on e.g. Dvorak. Fail
        // closed when we cannot verify its Command mapping.
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        defer { withExtendedLifetime(source) {} }
        guard let layout = CFDataGetBytePtr(data) else { return nil }
        let key = CGKeyCode(kVK_ANSI_V)
        var state: UInt32 = 0
        var length = 0
        var character: UniChar = 0
        let result = UCKeyTranslate(
            UnsafeRawPointer(layout).assumingMemoryBound(to: UCKeyboardLayout.self),
            key, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysMask), &state, 1, &length, &character
        )
        guard result == noErr, length == 1, character == 118 || character == 86,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false)
        else { return nil }
        down.flags = .maskCommand
        up.flags = .maskCommand
        return {
            down.postToPid(pid)
            up.postToPid(pid)
        }
    }
}
