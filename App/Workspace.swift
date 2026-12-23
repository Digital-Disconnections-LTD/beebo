import SwiftUI
import UniformTypeIdentifiers

enum Page: String, CaseIterable, Identifiable {
    case dictate = "Dictate", meetings = "Meetings", history = "History", vocabulary = "Dictionary", snippets = "Snippets", apps = "App modes"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .dictate: "waveform"
        case .meetings: "person.2"
        case .history: "clock.arrow.circlepath"
        case .vocabulary: "book.closed"
        case .snippets: "text.quote"
        case .apps: "square.grid.2x2"
        }
    }
}

struct Workspace: View {
    @Bindable var studio: Studio
    @Environment(\.colorScheme) private var scheme
    @State private var dropping = false

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(.primary.opacity(0.10)).frame(width: 1)
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text(studio.page.rawValue)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if studio.page == .dictate {
                        Button { studio.choosingFiles = true } label: {
                            Label("Import audio", systemImage: "square.and.arrow.down")
                        }
                        .controlSize(.large).disabled(studio.active).help("Import audio files (⌘O)")
                    }
                }
                switch studio.page {
                case .dictate: DictationView(studio: studio)
                case .meetings: MeetingView(studio: studio)
                case .history: HistoryView(studio: studio)
                case .vocabulary: PhraseList(studio: studio, snippets: false)
                case .snippets: PhraseList(studio: studio, snippets: true)
                case .apps: AppModes(studio: studio)
                }
            }
            .padding(.horizontal, 30).padding(.top, 28).padding(.bottom, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(scheme == .dark ? Color(white: 0.115) : Color(red: 0.992, green: 0.988, blue: 0.978))
            .overlay {
                if dropping { RoundedRectangle(cornerRadius: 18).stroke(Color.honey, lineWidth: 3).padding(9) }
            }
            .dropDestination(for: URL.self) { files, _ in
                guard studio.page == .dictate, !studio.active, !files.isEmpty, files.allSatisfy(\.isFileURL) else { return false }
                studio.importFiles(files)
                return true
            } isTargeted: { dropping = $0 }
        }
        .ignoresSafeArea(.container, edges: .top)
        .fileImporter(isPresented: $studio.choosingFiles, allowedContentTypes: [.audio], allowsMultipleSelection: studio.page != .meetings) { result in
            do {
                let files = try result.get()
                if studio.page == .meetings, let url = files.first { studio.startMeeting(audio: url) }
                else { studio.importFiles(files) }
            }
            catch { studio.recorder.error = error.localizedDescription }
        }
        .sheet(isPresented: $studio.reviewing) { WritingSheet(studio: studio) }
        .alert("Beebo", isPresented: Binding(
            get: { studio.recorder.error != nil || studio.history.error != nil },
            set: { if !$0 { studio.recorder.error = nil; studio.history.error = nil } }
        )) { Button("OK") {} } message: { Text(studio.recorder.error ?? studio.history.error ?? "") }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 9) {
                Image("Mascot").resizable().scaledToFit().frame(width: 46, height: 46).accessibilityHidden(true)
                Text("Beebo").font(.system(size: 24, weight: .heavy, design: .rounded)).tracking(-0.5)
            }.padding(.leading, 9).padding(.bottom, 25)
            ForEach(Page.allCases) { item in
                if item == .vocabulary {
                    Text("PERSONALIZE").font(.system(size: 10, weight: .semibold)).tracking(1.1)
                        .foregroundStyle(.secondary).padding(.leading, 12).padding(.top, 22).padding(.bottom, 6)
                }
                Button { studio.page = item } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.symbol).frame(width: 20)
                        Text(item.rawValue).fontWeight(item == studio.page ? .semibold : .medium)
                        Spacer()
                        if item == (studio.inMeeting ? .meetings : .dictate) && studio.active {
                            Circle().fill(Color.red).frame(width: 7, height: 7)
                        }
                    }
                    .font(.system(size: 14))
                    .padding(.horizontal, 12).frame(height: 38)
                    .foregroundStyle(item == studio.page ? Color.ink : Color.primary)
                    .background(item == studio.page ? Color.honey : .clear, in: .rect(cornerRadius: 10))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(studio.inMeeting || studio.choosingFiles)
                .accessibilityAddTraits(item == studio.page ? .isSelected : [])
            }
            Spacer()
            if studio.active && !studio.inMeeting && studio.page != .dictate {
                Button("Return to dictation") { studio.page = .dictate }.padding(.leading, 10)
            }
            SettingsLink {
                Label("Settings", systemImage: "gearshape").font(.system(size: 14, weight: .medium))
            }.buttonStyle(.plain).padding(12)
            Divider().padding(.horizontal, 8)
            HStack(spacing: 10) {
                Image(systemName: "lock.shield.fill").font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("On this Mac").font(.system(size: 12, weight: .semibold))
                    Text("Whistle Core ML").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 12).padding(.top, 14)
        }
        .padding(.top, 45).padding(.horizontal, 14).padding(.bottom, 24)
        .frame(width: 202)
        .background(scheme == .dark ? Color(white: 0.085) : Color(red: 0.953, green: 0.945, blue: 0.924))
    }
}

private struct DictationView: View {
    @Bindable var studio: Studio
    @State private var confirmingClear = false
    @Environment(\.colorScheme) private var scheme
    private var recorder: Recorder { studio.recorder }

    var body: some View {
        VStack(spacing: 18) {
            RecorderCard(studio: studio)
            HStack(spacing: 12) {
                Picker("Language", selection: $studio.language) {
                    ForEach(Studio.languages, id: \.0) { tag, name in Text(name).tag(tag) }
                }.fixedSize()
                Spacer()
                Picker("Mode", selection: $studio.mode) {
                    ForEach(WritingMode.allCases) { mode in Text(mode.title).tag(mode) }
                }.fixedSize()
                ModeHelp()
            }
            .disabled(studio.active)
            editor
            actions
        }
        .confirmationDialog("Clear this transcript?", isPresented: $confirmingClear) {
            Button("Clear", role: .destructive, action: studio.clear)
        } message: { Text("Unsaved edits and the latest caption timings will be removed. Saved history is managed separately.") }
    }

    private var editor: some View {
        @Bindable var recorder = studio.recorder
        return VStack(spacing: 12) {
            HStack {
                Text("Transcript").font(.headline)
                Spacer()
                if let text = studio.notice { Text(text).lineLimit(1).foregroundStyle(.secondary) }
                if !studio.active {
                    Text("\(studio.wordCount) \(studio.wordCount == 1 ? "word" : "words")")
                        .font(.callout).foregroundStyle(.secondary)
                    Button { confirmingClear = true } label: { Image(systemName: "trash") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help("Clear transcript")
                        .accessibilityLabel("Clear transcript").disabled(recorder.text.isEmpty && studio.lastRaw.isEmpty)
                }
            }
            Divider()
            if studio.active {
                LiveText(recorder: recorder)
            } else {
                ZStack(alignment: .topLeading) {
                    if recorder.text.isEmpty {
                        Text("Start speaking, drop an audio file here, or type a note…")
                            .foregroundStyle(.secondary).padding(.horizontal, 5).allowsHitTesting(false)
                    }
                    TextEditor(text: $recorder.text)
                        .scrollContentBackground(.hidden)
                        .autocorrectionDisabled()
                        .writingToolsBehavior(.disabled)
                        .accessibilityLabel("Editable transcript")
                }
                .font(.system(size: 17))
                .lineSpacing(5)
            }
        }
        .padding(18)
        .background(scheme == .dark ? Color(white: 0.155) : .white, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.primary.opacity(0.12)))
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button { studio.reviewing = true } label: {
                Label("Format text", systemImage: "textformat")
            }.disabled(recorder.text.isEmpty)
            if let previous = studio.previousDraft {
                Button { studio.replaceDraft(previous) } label: { Image(systemName: "arrow.uturn.backward") }
                    .help("Swap with previous draft").accessibilityLabel("Swap with previous draft")
            }
            Spacer()
            Menu {
                Button("Plain text") { studio.save() }.disabled(recorder.text.isEmpty)
                Button("Markdown") { studio.save(.markdown) }.disabled(recorder.text.isEmpty)
                Section("Latest recording · original words and estimated timing") {
                    Button("Copy original words") { studio.copy(studio.lastRaw) }.disabled(studio.lastRaw.isEmpty)
                    Button("SubRip (.srt)") { studio.save(.srt) }.disabled(studio.lastCues.isEmpty)
                    Button("WebVTT (.vtt)") { studio.save(.vtt) }.disabled(studio.lastCues.isEmpty)
                }
            } label: { Label("Export", systemImage: "square.and.arrow.up") }
                .fixedSize().disabled(recorder.text.isEmpty && studio.lastCues.isEmpty)
            Button { studio.copy(recorder.text) } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }.disabled(recorder.text.isEmpty)
        }
        .controlSize(.large)
        .disabled(studio.active)
    }
}

private struct ModeHelp: View {
    @State private var showing = false
    var body: some View {
        Button { showing.toggle() } label: { Image(systemName: "questionmark.circle") }
            .buttonStyle(.plain).accessibilityLabel("About writing modes")
            .popover(isPresented: $showing) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Writing modes").font(.headline)
                    Text("Verbatim keeps the recognized words. Clean removes fillers and applies your dictionary and snippets.")
                    Text("Commands also handles phrases like “new paragraph” and “nueva línea”. Code adds symbols like “underscore” and “guion bajo”.")
                    Text("Formatting applies to new dictation and imported audio in Automatic, English and Spanish.")
                }.frame(width: 290).padding()
            }
    }
}

private struct LiveText: View {
    let recorder: Recorder
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                let stable = recorder.text.dropLast(recorder.pending.count)
                let preview = Text(recorder.pending).foregroundStyle(.secondary)
                Text("\(Text(stable))\(preview)")
                    .font(.system(size: 17)).lineSpacing(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(height: 1).id("end")
            }
            .onChange(of: recorder.text) { scroll.scrollTo("end") }
        }
    }
}

private struct RecorderCard: View {
    let studio: Studio
    private var recorder: Recorder { studio.recorder }

    var body: some View {
        HStack(spacing: 20) {
            Button { studio.toggle() } label: {
                Image(systemName: studio.importing ? "xmark" : recorder.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .frame(width: 68, height: 68)
                    .background(recorder.isRecording && !studio.importing ? Color.coral : Color.honey, in: .circle)
                    .overlay(Circle().stroke(.white.opacity(0.27), lineWidth: 1))
            }
            .buttonStyle(.plain).accessibilityLabel(studio.actionTitle).help(studio.actionTitle + " (⌘R)")
            .disabled(recorder.isBusy && !studio.importing)
            VStack(alignment: .leading, spacing: 9) {
                Text(studio.importing ? "Transcribing" : studio.active ? recorder.status : "Start dictation")
                    .lineLimit(2).font(.system(size: 19, weight: .semibold, design: .rounded))
                if studio.importing {
                    Text(studio.fileName).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).frame(maxWidth: 150, alignment: .leading)
                } else if studio.active {
                    Button("Cancel", action: studio.cancel).buttonStyle(.borderless)
                } else {
                    let custom = studio.shortcut.isEnabled && studio.shortcut.error == nil
                    let f5 = studio.shortcut.f5Enabled && studio.shortcut.f5Error == nil
                    HStack(spacing: 5) {
                        Text(studio.holdToTalk && (custom || f5) ? "Hold" : "Press")
                        Text(custom ? studio.shortcut.display : f5 ? "F5" : "⌘R").fontWeight(.medium)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(.white.opacity(0.12), in: .rect(cornerRadius: 6))
                    }.font(.callout).foregroundStyle(.white.opacity(0.83))
                }
            }.layoutPriority(1)
            if let progress = studio.fileProgress {
                VStack {
                    ProgressView(value: progress).tint(Color.honey)
                    Text("\(progress.formatted(.percent.precision(.fractionLength(0)))) read · \(studio.remaining) queued")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Waveform(level: recorder.level, active: recorder.isRecording).frame(height: 96)
            }
            Text(Duration.seconds(recorder.elapsed).formatted(.time(pattern: .minuteSecond)))
                .font(.system(size: 15, weight: .medium, design: .monospaced)).foregroundStyle(.white.opacity(0.9))
        }
        .padding(.horizontal, 25).frame(height: 140)
        .foregroundStyle(.white)
        .background {
            LinearGradient(colors: [Color.ink, Color(red: 0.21, green: 0.18, blue: 0.2)], startPoint: .leading, endPoint: .trailing)
                .overlay(RadialGradient(colors: [Color.honey.opacity(0.12), .clear], center: .bottomTrailing, startRadius: 2, endRadius: 300))
        }
        .clipShape(.rect(cornerRadius: 20))
        .environment(\.colorScheme, .dark)
    }
}
