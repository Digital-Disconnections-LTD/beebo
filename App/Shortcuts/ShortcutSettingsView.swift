import SwiftUI

struct ShortcutSettingsView: View {
    @Bindable var shortcut: GlobalShortcut
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $shortcut.isEnabled) {
                Text("Custom global shortcut")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            if shortcut.isRecording {
                HStack {
                    Label("Press a new shortcut…", systemImage: "keyboard")
                        .foregroundStyle(.tint)
                    Spacer()
                    Button("Cancel", action: shortcut.cancelRecording)
                }
                .background { ShortcutRecorder(shortcut: shortcut) }
                if shortcut.recordingError == nil {
                    Text("\(ShortcutChord.instructions) Escape cancels.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack {
                    Text(shortcut.display)
                        .font(.body.weight(.medium))
                        .foregroundStyle(shortcut.isEnabled ? .primary : .secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.quaternary, in: .rect(cornerRadius: 5))
                        .accessibilityLabel(shortcut.spokenName)
                    Spacer()
                    Button("Change…", action: shortcut.beginRecording)
                    Button("Reset", action: shortcut.reset)
                        .disabled(shortcut.isDefault)
                        .help("Restore Control Option Space")
                }
                .disabled(!shortcut.isEnabled)
            }
            if let message = shortcut.recordingError ?? shortcut.error {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                if shortcut.error != nil {
                    Button("Try Again", action: shortcut.start)
                }
            }
            Divider()
            Toggle("Use F5 for dictation", isOn: $shortcut.f5Enabled)
                .toggleStyle(.switch)
                .disabled(shortcut.isRecording)
            if let message = shortcut.f5Error {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                Button("Retry F5", action: shortcut.retryF5)
            }
            if shortcut.f5Enabled {
                Text("Press F5 if you use standard function keys. Otherwise, hold Globe or Fn and press F5. Apple Dictation may reserve the microphone key. If so, use the custom shortcut.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("With Hold to Talk on, hold either shortcut while speaking and release to finish. Otherwise, press once to start and again to stop. Keep Beebo open to use shortcuts in other apps.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDisappear(perform: shortcut.cancelRecording)
        .onChange(of: appearsActive) {
            if !appearsActive { shortcut.cancelRecording() }
        }
    }
}
