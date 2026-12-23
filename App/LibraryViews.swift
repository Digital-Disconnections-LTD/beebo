import SwiftUI
import UniformTypeIdentifiers

private extension Studio {
    var libraryLocked: Bool { active || importing || reviewing || choosingFiles || choosingApp }
}

private struct LibraryBar: View {
    let symbol: String
    let detail: String
    let action: String
    var prominent = true
    let perform: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.black)
                .frame(width: 40, height: 40)
                .background(Color.honey, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            Text(detail)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if prominent {
                Button(action, action: perform)
                    .buttonStyle(.borderedProminent)
                    .tint(Color.honey)
                    .foregroundStyle(.black)
                    .controlSize(.large)
            } else {
                Button(action, action: perform)
            }
        }
    }
}

private struct LibraryCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(.quaternary) }
    }
}

struct HistoryView: View {
    let studio: Studio
    @State private var query = ""
    @State private var disabling = false
    @State private var clearing = false

    private var history: TranscriptHistory { studio.history }
    private var matches: [TranscriptHistory.Entry] {
        guard !query.isEmpty else { return history.entries }
        return history.entries.filter {
            $0.text.localizedStandardContains(query) || $0.raw.localizedStandardContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            LibraryBar(symbol: "clock.arrow.circlepath",
                       detail: history.enabled
                        ? "Saving up to 100 recent transcripts on this Mac, including the original text."
                        : "Keep recent dictations and imports on this Mac. History saves text only.",
                       action: history.enabled ? "Turn off…" : "Enable history",
                       prominent: !history.enabled) {
                if history.enabled { disabling = true }
                else { history.enabled = true }
            }
            .disabled(studio.libraryLocked)
            .alert("Turn off history and erase all entries?", isPresented: $disabling) {
                Button("Cancel", role: .cancel) {}
                Button("Turn off and erase", role: .destructive) {
                    guard !studio.libraryLocked else { return }
                    query = ""
                    history.enabled = false
                }
            } message: {
                Text("This permanently deletes saved transcripts. Your current draft stays in the editor.")
            }
            if let error = history.error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.primary)
            }
            if !history.entries.isEmpty || history.error != nil {
                HStack {
                    if !history.entries.isEmpty {
                        TextField("Search transcripts and originals", text: $query)
                            .textFieldStyle(.roundedBorder)
                        if !query.isEmpty {
                            Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }
                                .labelStyle(.iconOnly).buttonStyle(.plain)
                        }
                    }
                    Spacer(minLength: 8)
                    Button("Clear all…") { clearing = true }.disabled(studio.libraryLocked)
                }
                .alert("Erase all saved transcripts?", isPresented: $clearing) {
                    Button("Cancel", role: .cancel) {}
                    Button("Erase all", role: .destructive) {
                        guard !studio.libraryLocked else { return }
                        history.clear()
                        query = ""
                    }
                } message: {
                    Text("This includes entries outside the search results. It cannot be undone.")
                }
            }
            let results = matches
            if !history.enabled {
                ContentUnavailableView("History is off", systemImage: "lock",
                                       description: Text("Enable it to revisit future transcripts."))
            } else if results.isEmpty {
                if history.entries.isEmpty {
                    ContentUnavailableView("No transcripts yet", systemImage: "waveform")
                } else {
                    ContentUnavailableView.search(text: query)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(results) { entry in
                            HistoryRow(studio: studio, entry: entry)
                        }
                    }
                }
            }
        }
    }
}

private struct HistoryRow: View {
    let studio: Studio
    let entry: TranscriptHistory.Entry
    @State private var raw = false
    @State private var expanded = false
    @State private var deleting = false
    private var text: String { raw ? entry.raw : entry.text }

    var body: some View {
        LibraryCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(entry.source).font(.headline)
                    Text(entry.date, format: .dateTime.month().day().year().hour().minute())
                        .foregroundStyle(.secondary)
                    Spacer()
                    if entry.raw != entry.text {
                        Picker("Transcript version", selection: $raw) {
                            Text("Final").tag(false)
                            Text("Original").tag(true)
                        }
                        .labelsHidden().pickerStyle(.segmented).fixedSize()
                    }
                }
                Text(verbatim: text)
                    .textSelection(.enabled)
                    .lineLimit(expanded ? nil : 4)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(expanded ? "Show less" : "Show all") { expanded.toggle() }
                        .buttonStyle(.link)
                    Spacer()
                    Button("Copy", systemImage: "doc.on.doc") { studio.copy(text) }
                    Button("Append to editor", systemImage: "text.append", action: append)
                    Button("Delete entry", systemImage: "trash", role: .destructive) { deleting = true }
                        .labelStyle(.iconOnly).help("Delete entry")
                }
                .disabled(studio.libraryLocked)
                .alert("Delete this transcript?", isPresented: $deleting) {
                    Button("Cancel", role: .cancel) {}
                    Button("Delete", role: .destructive) {
                        if !studio.libraryLocked { studio.history.delete(entry.id) }
                    }
                } message: { Text("This removes both the final and original text.") }
            }
        }
    }

    private func append() {
        guard !studio.libraryLocked else { return }
        let draft = studio.recorder.text
        studio.replaceDraft(draft.isEmpty ? text : draft + "\n\n" + text)
        studio.page = .dictate
    }
}

struct PhraseList: View {
    let studio: Studio
    let snippets: Bool
    @State private var editing: PhraseRule?
    @State private var deleting: PhraseRule?

    var body: some View {
        let rules = studio.rules.filter { $0.isSnippet == snippets }
        VStack(alignment: .leading, spacing: 16) {
            LibraryBar(symbol: snippets ? "text.quote" : "character.book.closed",
                       detail: snippets
                        ? "Expand a short spoken phrase into a longer passage, such as an email signature."
                        : "Replace a phrase after transcription to correct names, spellings or technical terms.",
                       action: snippets ? "Add snippet" : "Add word") {
                editing = PhraseRule(trigger: "", replacement: "", isSnippet: snippets)
            }
            .disabled(studio.libraryLocked)
            Label("Verbatim skips these rules. Other modes apply them with Automatic, English or Español.",
                  systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if rules.isEmpty {
                ContentUnavailableView(snippets ? "No snippets yet" : "No vocabulary yet",
                                       systemImage: snippets ? "text.badge.plus" : "book",
                                       description: Text(snippets ? "Try “my sign off” → “Best wishes, Sam”" : "Try “bee bow” → “Beebo”"))
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(rules) { rule in
                            LibraryCard {
                                HStack(spacing: 12) {
                                    Text(rule.trigger).font(.headline).lineLimit(2)
                                        .frame(maxWidth: 170, alignment: .leading)
                                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                                    Text(rule.replacement).lineLimit(3)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Button("Edit") { editing = rule }
                                    Button("Delete rule", systemImage: "trash", role: .destructive) { deleting = rule }
                                        .labelStyle(.iconOnly).help("Delete rule")
                                }
                            }
                            .disabled(studio.libraryLocked)
                        }
                    }
                }
            }
        }
        .sheet(item: $editing) { rule in RuleEditor(studio: studio, rule: rule) }
        .alert("Delete this rule?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { rule in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if !studio.libraryLocked { studio.rules.removeAll { $0.id == rule.id } }
            }
        } message: { rule in Text("Beebo will stop replacing “\(rule.trigger)”.") }
    }
}

private struct RuleEditor: View {
    let studio: Studio
    @State var rule: PhraseRule
    @Environment(\.dismiss) private var dismiss

    private func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private var problem: String? {
        let trigger = normalized(rule.trigger).lowercased()
        if trigger.isEmpty { return "Enter the phrase you say." }
        if rule.replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter the text to insert."
        }
        if let duplicate = studio.rules.first(where: {
            $0.id != rule.id && normalized($0.trigger).lowercased() == trigger
        }) {
            return duplicate.isSnippet ? "A snippet already uses this phrase." : "Vocabulary already uses this phrase."
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("When I say").font(.headline)
            TextField("Spoken phrase", text: $rule.trigger)
                .disabled(studio.libraryLocked)
            Text("Write").font(.headline)
            TextField("Replacement text", text: $rule.replacement, axis: .vertical)
                .lineLimit(rule.isSnippet ? 5...10 : 2...5)
                .disabled(studio.libraryLocked)
            Text(problem ?? "Matching ignores capitalization. Longer phrases take priority.")
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(problem != nil || studio.libraryLocked)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 440)
        .interactiveDismissDisabled()
    }

    private func save() {
        guard problem == nil, !studio.libraryLocked else { return }
        rule.trigger = normalized(rule.trigger)
        if let index = studio.rules.firstIndex(where: { $0.id == rule.id }) {
            studio.rules[index] = rule
        } else {
            studio.rules.append(rule)
        }
        dismiss()
    }
}

struct AppModes: View {
    let studio: Studio
    @State private var error: String?
    @State private var removing: AppMode?

    var body: some View {
        VStack(spacing: 16) {
            LibraryBar(symbol: "macwindow",
                       detail: "Use a different writing mode when you start dictation with the global shortcut in a specific app.",
                       action: "Add app", perform: chooseApp)
                .disabled(studio.libraryLocked)
            if let error {
                Label(error, systemImage: "info.circle").foregroundStyle(.secondary)
            }
            if studio.profiles.isEmpty {
                ContentUnavailableView("All apps use \(studio.mode.title)", systemImage: "square.grid.2x2",
                                       description: Text("Choose an app to give it its own writing mode."))
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(studio.profiles) { profile in
                            LibraryCard {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(profile.name).font(.headline)
                                        Text(profile.id).font(.caption).foregroundStyle(.secondary)
                                    }
                                    .lineLimit(1)
                                    Spacer()
                                    Picker("Mode for \(profile.name)", selection: mode(for: profile)) {
                                        ForEach(WritingMode.allCases) { Text($0.title).tag($0) }
                                    }
                                    .labelsHidden().frame(width: 140)
                                    Button("Remove app", systemImage: "minus.circle") { removing = profile }
                                        .labelStyle(.iconOnly).help("Use the default mode")
                                }
                            }
                            .disabled(studio.libraryLocked)
                        }
                    }
                }
            }
        }
        .alert("Remove this app’s mode?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { profile in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                if !studio.libraryLocked {
                    studio.profiles.removeAll { $0.id == profile.id }
                    error = nil
                }
            }
        } message: { profile in Text("\(profile.name) will use the default writing mode.") }
    }

    private func mode(for profile: AppMode) -> Binding<WritingMode> {
        Binding(get: { studio.effectiveMode(for: profile.id) }, set: { mode in
            guard !studio.libraryLocked,
                  let index = studio.profiles.firstIndex(where: { $0.id == profile.id }) else { return }
            studio.profiles[index].mode = mode
        })
    }

    private func chooseApp() {
        guard !studio.libraryLocked else { return }
        error = nil
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications", directoryHint: .isDirectory)
        panel.prompt = "Add"
        studio.choosingApp = true
        panel.begin { response in
            studio.choosingApp = false
            guard response == .OK, let url = panel.url, !studio.libraryLocked else { return }
            guard let id = Bundle(url: url)?.bundleIdentifier, !id.isEmpty else {
                error = "Choose an app with a bundle identifier."
                return
            }
            guard !studio.profiles.contains(where: { $0.id == id }) else {
                error = "This app already has a mode. Change it in the list below."
                return
            }
            let name = url.deletingPathExtension().lastPathComponent
            studio.profiles.insert(AppMode(id: id, name: name, mode: studio.mode), at: 0)
        }
    }
}
