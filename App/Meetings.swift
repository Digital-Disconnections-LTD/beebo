import SwiftUI

struct MeetingView: View {
    @Bindable var studio: Studio
    @State private var prompt: MeetingPrompt?

    private var hasTranscript: Bool { !studio.meetingCues.isEmpty }
    private var locked: Bool {
        studio.active || studio.inMeeting || studio.importing || studio.choosingFiles || studio.reviewing || studio.choosingApp
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            MeetingControls(studio: studio, prompt: $prompt, locked: locked)
            HStack(spacing: 12) {
                Picker("Language", selection: $studio.language) {
                    ForEach(Studio.languages, id: \.0) { code, title in Text(title).tag(code) }
                }
                .fixedSize().disabled(locked)
                Spacer()
                if !studio.inMeeting {
                    Button("Clear", systemImage: "trash") { prompt = .clear }
                        .disabled(locked || !hasTranscript)
                    Menu("Export", systemImage: "square.and.arrow.up") {
                        ForEach(TranscriptFormat.allCases) { format in
                            Button("\(format.title) (.\(format.fileExtension))") {
                                guard !locked && hasTranscript else { return }
                                studio.saveMeeting(format)
                            }
                        }
                    }
                    .fixedSize().disabled(locked || !hasTranscript)
                } else if studio.importing, let progress = studio.fileProgress {
                    ProgressView(value: progress).tint(Color.honey)
                        .frame(maxWidth: 180).accessibilityLabel("Audio read")
                    Text(progress.formatted(.percent.precision(.fractionLength(0))))
                        .monospacedDigit()
                }
            }
            MeetingTranscript(studio: studio).frame(minHeight: 80, maxHeight: .infinity)
            Label("On this Mac only. Beebo skips history and the clipboard. No audio recording is saved.",
                  systemImage: "lock.shield")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .alert(prompt?.title ?? "", isPresented: Binding(
            get: { prompt != nil }, set: { if !$0 { prompt = nil } }
        ), presenting: prompt) { choice in
            Button(choice.action, role: choice == .start && !hasTranscript ? nil : .destructive) {
                perform(choice)
            }
            Button(choice == .cancel ? "Keep transcribing" : "Go back", role: .cancel) {}
        } message: { choice in
            Text(choice.message(hasTranscript: hasTranscript))
        }
    }

    private func perform(_ choice: MeetingPrompt) {
        if choice == .cancel {
            if studio.inMeeting { studio.cancel() }
            return
        }
        guard !locked else { return }
        switch choice {
        case .start: studio.startMeeting()
        case .replaceImport: studio.choosingFiles = true
        case .clear: studio.clearMeeting()
        case .cancel: break
        }
    }
}

private enum MeetingPrompt {
    case start, replaceImport, cancel, clear

    var title: String {
        switch self {
        case .start: "Does everyone agree to transcription?"
        case .replaceImport: "Replace this meeting transcript?"
        case .cancel: "Cancel transcription?"
        case .clear: "Clear this meeting transcript?"
        }
    }

    var action: String {
        switch self {
        case .start: "Everyone agrees · Start"
        case .replaceImport: "Choose audio…"
        case .cancel: "Cancel transcription"
        case .clear: "Clear transcript"
        }
    }

    func message(hasTranscript: Bool) -> String {
        switch self {
        case .start:
            "Beebo will use the room microphone. Confirm everyone’s permission before starting."
                + (hasTranscript ? "\n\nStarting replaces the current meeting. Export it first to keep a copy." : "")
        case .replaceImport:
            "Importing audio replaces this transcript. Export it first to keep a copy. Only choose audio you have permission to transcribe."
        case .cancel:
            "Any unsaved meeting text may be lost."
        case .clear:
            "This permanently removes the meeting text and timestamps from Beebo. Exported files and your dictation draft stay unchanged."
        }
    }
}

private struct MeetingControls: View {
    let studio: Studio
    @Binding var prompt: MeetingPrompt?
    let locked: Bool

    private var live: Bool { studio.inMeeting && !studio.importing && studio.recorder.isRecording }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                if studio.inMeeting {
                    Text(studio.importing ? "Transcribing audio" : live ? "Listening" : studio.recorder.status)
                        .font(.headline)
                    Text(meetingTime(studio.meetingElapsed))
                        .font(.system(.title, design: .rounded, weight: .semibold)).monospacedDigit()
                } else {
                    Text("Room microphone")
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                    Text("Get everyone’s permission first. No system audio or automatic speaker labels.")
                        .foregroundStyle(.white.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if studio.inMeeting {
                if live {
                    Waveform(level: studio.recorder.level, active: true)
                        .frame(maxWidth: 180, maxHeight: 56)
                        .accessibilityHidden(true)
                    Button("Finish", systemImage: "stop.fill", action: studio.finishMeeting)
                        .buttonStyle(.plain).foregroundStyle(Color.ink)
                    .padding(.horizontal, 14).frame(height: 30)
                    .background(Color.honey, in: Capsule())
                }
                Button("Cancel") {
                    if studio.meetingCues.isEmpty && studio.recorder.pending.isEmpty {
                        studio.cancel()
                    } else { prompt = .cancel }
                }
            } else {
                VStack(spacing: 8) {
                    Button { prompt = .start } label: {
                        Label("Start meeting", systemImage: "mic.fill").frame(minWidth: 124)
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.ink)
                    .padding(.horizontal, 14).frame(height: 30)
                    .background(Color.honey, in: Capsule())
                    Button {
                        if studio.meetingCues.isEmpty { studio.choosingFiles = true }
                        else { prompt = .replaceImport }
                    } label: {
                        Label("Import audio", systemImage: "square.and.arrow.down").frame(minWidth: 124)
                    }
                }
                .disabled(locked)
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 22).padding(.vertical, 16)
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [.ink, Color(red: 0.21, green: 0.18, blue: 0.2)],
                                   startPoint: .leading, endPoint: .trailing), in: .rect(cornerRadius: 18))
        .environment(\.colorScheme, .dark)
    }
}

private struct MeetingTranscript: View {
    let studio: Studio
    @Environment(\.colorScheme) private var scheme
    @State private var follow = true
    private var pending: String { studio.inMeeting ? studio.recorder.pending : "" }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Transcript").font(.headline)
                Spacer()
                if studio.inMeeting {
                    Toggle("Follow latest", isOn: $follow).toggleStyle(.checkbox)
                } else if let end = studio.meetingCues.last?.end {
                    Text(meetingTime(end)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            Divider()
            if studio.meetingCues.isEmpty && pending.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "text.bubble").font(.title).accessibilityHidden(true)
                    Text(studio.inMeeting ? "Waiting for speech…" : "Meeting text will appear here with timestamps.")
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            let cues = studio.meetingCues
                            ForEach(cues.indices, id: \.self) { index in
                                let cue = cues[index]
                                MeetingLine(time: meetingTime(cue.start), text: cue.text)
                            }
                            if !pending.isEmpty {
                                MeetingLine(time: "Draft", text: pending).foregroundStyle(.secondary)
                            }
                            Color.clear.frame(height: 1).id("latest")
                        }
                        .textSelection(.enabled)
                        .padding(.trailing, 8)
                    }
                    .onAppear { if follow && studio.inMeeting { scroll.scrollTo("latest", anchor: .bottom) } }
                    .onChange(of: studio.meetingCues.count) { if follow { scroll.scrollTo("latest", anchor: .bottom) } }
                    .onChange(of: pending) { if follow { scroll.scrollTo("latest", anchor: .bottom) } }
                    .onChange(of: follow) { if follow { scroll.scrollTo("latest", anchor: .bottom) } }
                }
            }
        }
        .padding(16)
        .background(scheme == .dark ? Color(white: 0.155) : .white, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.primary.opacity(0.12)))
        .onChange(of: studio.inMeeting) { if studio.inMeeting { follow = true } }
    }
}

private struct MeetingLine: View {
    let time: String
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(time).font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary).frame(minWidth: 66, alignment: .leading)
            Text(verbatim: text).font(.system(size: 16)).lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

private func meetingTime(_ seconds: TimeInterval) -> String {
    Duration.seconds(seconds).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
}
