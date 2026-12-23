import SwiftUI

/// Re-run deterministic phrase rules only on explicit request.
struct WritingSheet: View {
    let studio: Studio
    @Environment(\.dismiss) private var dismiss
    @State private var mode: WritingMode
    @State private var result = ""
    private let original: String

    init(studio: Studio) {
        self.studio = studio
        original = studio.recorder.text
        _mode = State(initialValue: studio.mode == .verbatim ? .clean : studio.mode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Format this draft").font(.system(size: 22, weight: .bold, design: .rounded))
            Text("Review changes to the whole editor before applying your dictionary, snippets and spoken commands. These rules work in English and Spanish.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("Format", selection: $mode) {
                ForEach([WritingMode.clean, .commands, .code]) { option in Text(option.title).tag(option) }
            }.pickerStyle(.segmented).labelsHidden()
            ScrollView {
                Text(verbatim: result).textSelection(.enabled).font(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            }.background(.background, in: .rect(cornerRadius: 12))
            HStack {
                if result == original { Text("No changes").foregroundStyle(.secondary) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply") {
                    guard studio.recorder.text == original, !studio.active else { return }
                    studio.replaceDraft(result)
                    dismiss()
                }.keyboardShortcut(.defaultAction)
                    .disabled(studio.active || result.isEmpty || result == original || studio.recorder.text != original)
            }
        }
        .padding(24).frame(width: 550, height: 440)
        .task(id: mode) {
            result = ""
            let selected = mode, language = studio.language, rules = studio.rules
            let draft = await Task.detached { [original] in
                TextTools.render(original, mode: selected, language: language, rules: rules)
            }.value
            if !Task.isCancelled { result = draft }
        }
    }
}
