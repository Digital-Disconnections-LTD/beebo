import SwiftUI
import AppKit

// A test-only app target built by Tests/preview.sh. Input is synthetic speech,
// read from the test bundle. No real microphone or global shortcut is opened.
@main struct Preview {
    @MainActor static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let bundle = Bundle.main.resourceURL!
        let root = URL.applicationSupportDirectory.appending(path: "Previews")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "Beebo.Preview.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        let recorder = Recorder(defaults: defaults)
        let studio = Studio(recorder: recorder, shortcut: GlobalShortcut(defaults: defaults),
                            preferences: defaults, historyDirectory: root)
        func capture<V: View>(_ view: V, _ name: String, dark: Bool = false, w: CGFloat = 1280, h: CGFloat = 800) async throws {
            let bounds = NSRect(x: 0, y: 0, width: w, height: h)
            let window = NSWindow(contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: view.frame(width: w, height: h).preferredColorScheme(dark ? .dark : .light))
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            window.setContentSize(bounds.size)
            window.setFrameOrigin(NSPoint(x: -15000, y: -15000))
            window.orderFrontRegardless()
            try await Task.sleep(for: .milliseconds(340))
            host.layoutSubtreeIfNeeded()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: bounds)!
            host.cacheDisplay(in: bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: root.appending(path: name + ".png"))
            window.orderOut(nil)
            window.contentView = nil
        }
        let view = Workspace(studio: studio)
        try await capture(view, "empty", w: 820, h: 592)
        studio.language = "en"
        let samples = try WhistleAudio.read(bundle.appending(path: "en.wav"))
        let (stream, source) = AsyncThrowingStream<[Float], Error>.makeStream()
        recorder.begin(input: stream)
        source.yield(samples)
        for _ in 0..<250 {
            if recorder.text.contains("dinner") || !studio.active { break }
            try await Task.sleep(for: .milliseconds(60))
        }
        guard recorder.text.contains("dinner") else { throw WhistleError("Live preview failed to transcribe test speech") }
        try await capture(view, "Live")
        source.finish()
        while studio.active { try await Task.sleep(for: .milliseconds(50)) }
        print("Sandboxed English fixture:", recorder.text)
        studio.language = "es"
        studio.importAudio(bundle.appending(path: "es.wav"))
        while studio.active { try await Task.sleep(for: .milliseconds(50)) }
        guard studio.lastRaw.contains("noche") else { throw WhistleError("Spanish import failed") }
        print("Sandboxed Spanish fixture:", studio.lastRaw)
        try await capture(view, "Desk", dark: true)
        try await capture(view, "Readme", w: 1016, h: 670)
        studio.mode = .commands
        studio.rules = [
            PhraseRule(trigger: "bee bow", replacement: "Beebo"),
            PhraseRule(trigger: "core em el", replacement: "Core ML"),
            PhraseRule(trigger: "my project", replacement: "Digital Disconnections"),
            PhraseRule(trigger: "team sign off", replacement: "Thanks for your time!\nThe Beebo team", isSnippet: true),
            PhraseRule(trigger: "follow up", replacement: "Can we pick this up on Friday afternoon?", isSnippet: true),
            PhraseRule(trigger: "despedida", replacement: "¡Hasta pronto! Un abrazo.", isSnippet: true)
        ]
        studio.page = .snippets
        try await capture(view, "Snippets")
        studio.page = .vocabulary
        try await capture(view, "Dictionary", dark: true)
        studio.page = .history
        try await capture(view, "History")
        studio.page = .apps
        try await capture(view, "Apps", w: 820, h: 592)
        try await capture(Preferences(studio: studio), "Settings", w: 528, h: 608)
        studio.language = "en"
        studio.startMeeting(audio: bundle.appending(path: "meeting.wav"))
        while studio.active { try await Task.sleep(for: .milliseconds(50)) }
        guard !studio.meetingCues.isEmpty else { throw WhistleError("No meeting cues") }
        try await capture(view, "Meeting", dark: true)
        try await capture(view, "meetingSmall", w: 820, h: 592)
        defaults.removePersistentDomain(forName: suite)
        studio.terminate()
        print("Preview passed")
        exit(0)
    }
}
