import AppKit
import Observation
import UniformTypeIdentifiers

enum Delivery: String, CaseIterable, Identifiable {
    case editor = "Keep in Beebo", copy = "Copy to clipboard", paste = "Paste into starting app"
    var id: Self { self }
}

struct AppMode: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    var mode: WritingMode
}

@MainActor @Observable
final class Studio {
    static let languages = [("auto", "Automatic"), ("en", "English"), ("es", "Español"),
                            ("de", "Deutsch"), ("fr", "Français"), ("it", "Italiano"),
                            ("nl", "Nederlands"), ("pl", "Polski")]
    let recorder: Recorder
    let shortcut: GlobalShortcut
    let history: TranscriptHistory
    private let preferences: UserDefaults
    private let pasteboard: NSPasteboard
    private let delivery: PasteDelivery
    private let overlay = DictationPanel()
    private var beganWhileHeld = false
    private var wantsPaste = false
    private var sessionMode: WritingMode?
    private var before: String?
    private var importID: UUID?
    private var queue = ArraySlice<URL>()
    private var started = false
    @ObservationIgnored private var resetNotice: Task<Void, Never>?

    var page = Page.dictate
    var choosingFiles = false
    var choosingApp = false
    var reviewing = false
    private(set) var inMeeting = false
    private var savedMeeting: [CaptionCue] = []
    var meetingCues: [CaptionCue] { inMeeting ? recorder.cues : savedMeeting }
    var meetingElapsed: TimeInterval { inMeeting ? recorder.elapsed : (savedMeeting.last?.end ?? 0) }
    var holdToTalk: Bool { didSet { preferences.set(holdToTalk, forKey: "hold") } }
    var output: Delivery { didSet { preferences.set(output.rawValue, forKey: "output") } }
    var showPanel: Bool { didSet { preferences.set(showPanel, forKey: "panel") } }
    var mode: WritingMode { didSet { preferences.set(mode.rawValue, forKey: "mode") } }
    var rules: [PhraseRule] { didSet { preferences.set(try? JSONEncoder().encode(rules), forKey: "rules") } }
    var profiles: [AppMode] { didSet { preferences.set(try? JSONEncoder().encode(profiles), forKey: "profiles") } }
    var language: String {
        didSet {
            preferences.set(language, forKey: "language")
            recorder.language = language
        }
    }
    var width: Int {
        didSet {
            preferences.set(width, forKey: "quality")
            recorder.finalWidth = width
        }
    }
    private(set) var fileProgress: Double?
    private(set) var fileName = ""
    private(set) var notice: String?
    private(set) var lastRaw = ""
    private(set) var lastCues = [CaptionCue]()
    private(set) var previousDraft: String?
    var active: Bool { recorder.isRecording || recorder.isBusy }
    var importing: Bool { importID != nil }
    var remaining: Int { queue.count }
    var wordCount: Int { recorder.text.split(whereSeparator: \.isWhitespace).count }
    var actionTitle: String {
        if importing { return "Cancel import" }
        if recorder.isRecording { return "Stop dictation" }
        return recorder.isBusy ? recorder.status : "Start dictation"
    }

    init(recorder: Recorder = Recorder(), shortcut: GlobalShortcut = GlobalShortcut(),
         preferences: UserDefaults = .standard, pasteboard: NSPasteboard = .general,
         historyDirectory: URL? = nil) {
        self.recorder = recorder
        self.shortcut = shortcut
        self.preferences = preferences
        self.pasteboard = pasteboard
        delivery = PasteDelivery(pasteboard: pasteboard)
        history = TranscriptHistory(defaults: preferences, directory: historyDirectory)
        preferences.register(defaults: ["panel": true, "language": "auto", "quality": 3])
        holdToTalk = preferences.bool(forKey: "hold")
        output = Delivery(rawValue: preferences.string(forKey: "output") ?? "") ?? .editor
        mode = WritingMode(rawValue: preferences.string(forKey: "mode") ?? "") ?? .verbatim
        rules = (try? JSONDecoder().decode([PhraseRule].self, from: preferences.data(forKey: "rules") ?? Data())) ?? []
        profiles = (try? JSONDecoder().decode([AppMode].self, from: preferences.data(forKey: "profiles") ?? Data())) ?? []
        showPanel = preferences.bool(forKey: "panel")
        let lang = preferences.string(forKey: "language") ?? "auto"
        language = Self.languages.contains(where: { $0.0 == lang }) ? lang : "auto"
        let savedWidth = preferences.integer(forKey: "quality")
        width = [1, 3, 5].contains(savedWidth) ? savedWidth : 3
        recorder.language = language
        recorder.finalWidth = width
        recorder.onEnd = { [weak self] in self?.ended($0) }
        shortcut.onPress = { [weak self] in self?.pressed() }
        shortcut.onRelease = { [weak self] in self?.released() }
    }

    func launch() {
        guard !started else { return }
        started = true
        shortcut.start()

    }

    func terminate() {
        cancel()
        shortcut.stop()
        resetNotice?.cancel()
        overlay.hide()
    }

    func pressed() {
        guard !inMeeting, !importing, !reviewing, !choosingFiles, !choosingApp else { return }
        if holdToTalk {
            guard !active else { return }
            beganWhileHeld = true
            toggle(fromOtherApp: true)
        } else if recorder.isBusy {
            if recorder.status == "Preparing…" { cancel() }
        } else {
            toggle(fromOtherApp: true)
        }
    }

    func released() {
        guard beganWhileHeld else { return }
        beganWhileHeld = false
        if recorder.isRecording { recorder.toggle() }
        else if recorder.isBusy { cancel() }
    }

    func effectiveMode(for bundle: String?) -> WritingMode {
        profiles.first { $0.id == bundle }?.mode ?? mode
    }

    func toggle(fromOtherApp: Bool = false) {
        guard !inMeeting else { return }
        guard !importing else { cancel(); return }
        guard !recorder.isBusy, !reviewing, !choosingFiles, !choosingApp else { return }
        if !active {
            if page == .meetings { page = .dictate }
            dismissNotice()
            before = recorder.text
            let target = fromOtherApp && !profiles.isEmpty ? NSWorkspace.shared.frontmostApplication?.bundleIdentifier : nil
            sessionMode = effectiveMode(for: target)
            wantsPaste = fromOtherApp && output == .paste
            if wantsPaste { delivery.begin() }
            if fromOtherApp && showPanel { overlay.show(self) }
        }
        recorder.toggle()
    }

    func cancel() {
        queue = []
        beganWhileHeld = false
        recorder.cancel()
    }

    private func ended(_ added: String?) {
        beganWhileHeld = false
        let file = importing
        importID = nil
        fileProgress = nil
        fileName = ""
        if inMeeting {
            if recorder.error != nil {
                if !recorder.cues.isEmpty { savedMeeting = recorder.cues }
            } else if added != nil {
                savedMeeting = recorder.cues
            }
            recorder.discardCues()
            inMeeting = false
            return
        }
        let prefix = before
        let style = sessionMode ?? mode
        before = nil
        sessionMode = nil
        defer {
            delivery.cancel()
            wantsPaste = false
        }
        if let error = recorder.error {
            queue = []
            message(error, seconds: 6)
            return
        }
        guard let added else { message("Cancelled"); return }
        if !added.isEmpty {
            let final = TextTools.render(added, mode: style, language: language, rules: rules)
            let original = prefix ?? String(recorder.text.dropLast(added.count))
            let space = original.isEmpty || final.isEmpty ? "" : file ? "\n\n" : original.last?.isWhitespace == true ? "" : " "
            recorder.text = original + space + final
            lastRaw = added
            lastCues = recorder.cues
            previousDraft = nil
            history.add(text: final, raw: added, source: file ? "Audio file" : "Dictation")
            if !file && wantsPaste { message(delivery.deliver(final), seconds: 4) }
            else if !file && output == .copy { copy(final) }
            else { message(file ? "Import complete" : "Dictation complete") }
        } else { message("No speech detected") }
        if file, !queue.isEmpty { startNext() }
    }

    // Meeting sessions share the speech model, never the draft or delivery path.
    func startMeeting(audio: URL? = nil) {
        guard !active, !inMeeting, !reviewing else { return }
        dismissNotice()
        page = .meetings
        inMeeting = true
        if let audio {
            let id = UUID()
            importID = id
            fileProgress = 0
            recorder.begin(input: AudioFileStream.open(audio) { [weak self] progress in
                Task { @MainActor in
                    guard let self, self.importID == id else { return }
                    self.fileProgress = progress
                }
            }, previews: false, captionsOnly: true)
        } else {
            recorder.begin(input: nil, captionsOnly: true)
        }
    }

    func finishMeeting() {
        guard inMeeting, !importing, recorder.isRecording else { return }
        recorder.toggle()
    }

    func clearMeeting() {
        guard !active else { return }
        savedMeeting = []
    }

    func saveMeeting(_ format: TranscriptFormat) {
        guard !active, !savedMeeting.isEmpty else { return }
        let lines = savedMeeting.map { cue in
            let time = Duration.seconds(cue.start).formatted(.time(pattern: .hourMinuteSecond))
            return time + "   " + cue.text
        }
        export(format, title: "Beebo meeting", text: lines.joined(separator: "\n\n"), cues: savedMeeting)
    }

    func importAudio(_ url: URL) { importFiles([url]) }

    func importFiles(_ files: [URL]) {
        guard !active, !reviewing, !files.isEmpty, files.allSatisfy(\.isFileURL) else { return }
        page = .dictate
        queue = files[...]
        startNext()
    }

    private func startNext() {
        guard let url = queue.popFirst() else { return }
        dismissNotice()
        let id = UUID()
        before = recorder.text
        sessionMode = mode
        importID = id
        fileProgress = 0
        fileName = url.lastPathComponent
        recorder.begin(input: AudioFileStream.open(url) { [weak self] progress in
            Task { @MainActor in
                guard let self, self.importID == id else { return }
                self.fileProgress = progress
            }
        }, previews: false)
    }

    func copy(_ text: String) {
        guard !text.isEmpty, !active else { return }
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        if pasteboard.setString(text, forType: .string) { message("Copied on this Mac") }
        else { message("Clipboard unavailable") }
    }

    func clear() {
        guard !active else { return }
        recorder.clearDraft()
        lastCues = []
        lastRaw = ""
        previousDraft = nil
    }

    func replaceDraft(_ replacement: String) {
        guard !active else { return }
        previousDraft = recorder.text
        recorder.text = replacement
    }

    func save(_ format: TranscriptFormat = .txt) {
        guard !active, format.needsTiming ? !lastCues.isEmpty : !recorder.text.isEmpty else { return }
        export(format, title: "Beebo transcript", text: recorder.text, cues: lastCues)
    }

    private func export(_ format: TranscriptFormat, title: String, text: String, cues: [CaptionCue]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: format.fileExtension) ?? .plainText]
        panel.nameFieldStringValue = title + "." + format.fileExtension
        let body = format.render(text: text, cues: cues)
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try body.write(to: url, atomically: true, encoding: .utf8)
                self?.message("Transcript saved")
            } catch { self?.recorder.error = error.localizedDescription }
        }
    }

    private func dismissNotice() {
        resetNotice?.cancel()
        notice = nil
        overlay.hide()
    }

    private func message(_ text: String, seconds: Int = 2) {
        notice = text
        resetNotice?.cancel()
        resetNotice = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            self?.notice = nil
            self?.overlay.hide()
        }
    }
}
