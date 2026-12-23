import AppKit
import SwiftUI

@main struct StudioChecks {
    @MainActor static func main() async throws {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let args = CommandLine.arguments
        guard args.count == 4 else { throw WhistleError("Use StudioChecks MODEL_DIRECTORY ENGLISH_WAV SPANISH_WAV") }
        let suite = "Beebo.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        let pasteboard = NSPasteboard.withUniqueName()
        defer {
            defaults.removePersistentDomain(forName: suite)
            pasteboard.releaseGlobally()
        }
        let recorder = Recorder(directory: URL(fileURLWithPath: args[1]))
        let sandbox = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let keys = GlobalShortcut(defaults: defaults)
        let studio = Studio(recorder: recorder, shortcut: keys, preferences: defaults, pasteboard: pasteboard, historyDirectory: sandbox)
        let audio = URL(fileURLWithPath: args[2])
        let sample = try WhistleAudio.read(audio)
        let deadline = ContinuousClock.now + .seconds(70)
        func awaitChange() async throws {
            guard ContinuousClock.now < deadline else { throw WhistleError("Operation timed out") }
            try await Task.sleep(for: .milliseconds(25))
        }
        precondition(studio.output == .editor && studio.showPanel && studio.width == 3)
        studio.language = "en"
        studio.output = .copy
        recorder.text = "First note."
        let (stream, feed) = AsyncThrowingStream<[Float], Error>.makeStream()
        recorder.begin(input: stream)
        feed.yield(sample)
        while recorder.pending.isEmpty && studio.active { try await awaitChange() }
        precondition(!recorder.pending.isEmpty && recorder.text.hasPrefix("First note."))
        precondition(pasteboard.string(forType: .string) == nil)
        feed.finish()
        while studio.active { try await awaitChange() }
        let result = recorder.text
        guard result.localizedCaseInsensitiveContains("dinner"),
              let copy = pasteboard.string(forType: .string),
              !copy.contains("First note"), copy.contains("dinner") else {
            throw WhistleError("Recording or local clipboard behavior changed")
        }
        pasteboard.clearContents()
        studio.importAudio(audio)
        precondition(studio.importing)
        while studio.active { try await awaitChange() }
        precondition(recorder.text.count > result.count && pasteboard.string(forType: .string) == nil)
        let imported = recorder.text
        studio.importAudio(audio)
        studio.cancel()
        try await Task.sleep(for: .milliseconds(300))
        precondition(!studio.active && !studio.importing && recorder.text == imported)
        studio.importAudio(audio.deletingLastPathComponent().appendingPathComponent(UUID().uuidString))
        while studio.active { try await awaitChange() }
        precondition(recorder.error != nil && recorder.text == imported)
        precondition(Recorder.unsettled(previous: "Say hello to", current: "Say hello there") == "there")
        precondition(Recorder.unsettled(previous: "one two", current: "one two") == "")
        precondition(Recorder.unsettled(previous: "one two", current: "three") == "three")
        precondition(!studio.history.enabled && studio.history.entries.isEmpty && studio.output == .copy)
        precondition(!FileManager.default.fileExists(atPath: sandbox.path))
        studio.clear()
        precondition(studio.lastCues.isEmpty && studio.lastRaw.isEmpty && recorder.text.isEmpty)
        studio.output = .editor
        studio.history.enabled = true
        studio.rules = [PhraseRule(trigger: "dinner", replacement: "DINNER-TIME")]
        studio.profiles = [AppMode(id: "org.example.notes", name: "Notes", mode: .commands)]
        studio.mode = .clean
        precondition(studio.effectiveMode(for: "org.example.notes") == .commands)
        precondition(studio.effectiveMode(for: nil) == .clean)
        studio.importFiles([audio, audio])
        while studio.active { try await awaitChange() }
        precondition(studio.history.entries.count == 2 && recorder.text.components(separatedBy: "DINNER-TIME").count == 3)
        precondition(studio.lastRaw.contains("dinner") && !studio.lastCues.isEmpty)
        precondition(studio.lastCues.last!.end <= Double(sample.count) / 16000.0 + 0.001)
        precondition(TranscriptFormat.srt.render(text: "", cues: studio.lastCues).contains("dinner"))
        let batch = recorder.text
        studio.language = "es"
        studio.importAudio(URL(fileURLWithPath: args[3]))
        while studio.active { try await awaitChange() }
        print("Spanish:", studio.lastRaw)
        precondition(studio.lastRaw.localizedCaseInsensitiveContains("noche") && recorder.text.hasPrefix(batch))
        precondition(studio.history.entries.count == 3 && pasteboard.string(forType: .string) == nil)
        studio.history.enabled = false
        precondition(studio.history.entries.isEmpty)
        studio.language = "en"
        studio.mode = .verbatim
        studio.clear()
        let (longStream, source) = AsyncThrowingStream<[Float], Error>.makeStream()
        recorder.begin(input: longStream, previews: false)
        for _ in 0..<3 {
            source.yield(Array(repeating: 0, count: 16000))
            source.yield(sample)
        }
        source.finish()
        while studio.active { try await awaitChange() }
        precondition(studio.lastCues.count >= 3 && studio.lastCues[0].start > 0.60)
        for (first, second) in zip(studio.lastCues, studio.lastCues.dropFirst()) {
            precondition(first.end <= second.start && second.end > second.start)
        }
        precondition(studio.lastRaw.components(separatedBy: "dinner").count == 4)
        studio.clear()
        print("Batch, history, modes, English and Spanish, cue timing, silence and multi-window checks passed")
        recorder.text = "Private draft"
        studio.output = .copy
        studio.history.enabled = true
        studio.startMeeting(audio: audio)
        precondition(studio.inMeeting && studio.importing && recorder.text == "Private draft")
        while studio.active { try await awaitChange() }
        let saved = studio.meetingCues
        precondition(saved.contains { $0.text.contains("dinner") })
        precondition(recorder.text == "Private draft" && studio.lastRaw.isEmpty && studio.lastCues.isEmpty)
        precondition(studio.history.entries.isEmpty && pasteboard.string(forType: .string) == nil)
        studio.startMeeting(audio: audio)
        studio.cancel()
        precondition(studio.meetingCues == saved && !studio.inMeeting && !studio.importing)
        studio.clearMeeting()
        precondition(studio.meetingCues.isEmpty && recorder.cues.isEmpty && recorder.text == "Private draft")
        print("Meeting captions, cancellation rollback and draft, history and clipboard isolation passed")
        studio.terminate()
        print("Preview, two-pass agreement, final-only copy, import, cancellation and error recovery passed")
    }
}
