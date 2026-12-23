import SwiftUI
import ServiceManagement

struct Preferences: View {
    @Bindable var studio: Studio
    @State private var granted = PasteDelivery.authorized
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginMessage: String?
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        Form {
            Section("Shortcuts") {
                ShortcutSettingsView(shortcut: studio.shortcut)
                Picker("Activation", selection: $studio.holdToTalk) {
                    Text("Press to start and stop").tag(false)
                    Text("Hold to talk").tag(true)
                }
                Toggle("Show floating transcript", isOn: $studio.showPanel)
            }.disabled(studio.active)

            Section("After dictation") {
                Picker("Send text to", selection: $studio.output) {
                    ForEach(Delivery.allCases) { choice in Text(choice.rawValue).tag(choice) }
                }
                if studio.output == .paste {
                    Text("Start from another app with a shortcut. Keep the intended field focused and release modifier keys to finish. Beebo requests Paste once. It can’t verify the field or confirm insertion.")
                    if granted {
                        Label("Event posting allowed", systemImage: "checkmark.circle")
                    } else {
                        Button("Request Paste Access…") {
                            PasteDelivery.requestAccess()
                            granted = PasteDelivery.authorized
                        }
                        Text("If macOS blocks event posting, choose Copy and use ⌘V.")
                    }
                }
                if studio.output != .editor {
                    Text("Replaces this Mac’s clipboard. Other apps can read it. Imported audio stays in Beebo.")
                }
            }.disabled(studio.active)

            Section("Audio") {
                MicrophonePicker(recorder: studio.recorder)
                Picker("Recognition language", selection: $studio.language) {
                    ForEach(Studio.languages, id: \.0) { tag, title in Text(title).tag(tag) }
                }
                Picker("Final transcript", selection: $studio.width) {
                    Text("Fast · 1 candidate").tag(1)
                    Text("Balanced · 3 candidates").tag(3)
                    Text("Extended · 5 candidates").tag(5)
                }
                Text("Live previews use one candidate. Comparing more can change the wording and takes longer.")
                    .foregroundStyle(.secondary)
            }.disabled(studio.active)

            Section("General") {
                Toggle("Open Beebo at login", isOn: Binding(get: { login }, set: { enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                        loginMessage = SMAppService.mainApp.status == .requiresApproval ? "Approve Beebo in Login Items." : nil
                    } catch { loginMessage = error.localizedDescription }
                    login = SMAppService.mainApp.status == .enabled
                }))
                if let loginMessage { Text(loginMessage) }
                Text("Recognition runs on this Mac. Beebo doesn’t save recordings. Your editor clears on quit. Manage saved transcripts in History.")
                Link("Privacy policy", destination: URL(string: "https://github.com/Digital-Disconnections-LTD/beebo/blob/main/PRIVACY.md")!)
                Link("Beebo source and support", destination: URL(string: "https://github.com/Digital-Disconnections-LTD/beebo")!)
                Link("Whistle Core ML and model credits", destination: URL(string: "https://github.com/Digital-Disconnections-LTD/whistle-coreml")!)
            }
        }
        .formStyle(.grouped)
        .frame(width: 528, height: 608)
        .onChange(of: appearsActive) {
            if appearsActive {
                granted = PasteDelivery.authorized
                login = SMAppService.mainApp.status == .enabled
            }
        }
    }
}
