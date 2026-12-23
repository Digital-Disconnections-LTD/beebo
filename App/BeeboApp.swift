import AppKit
import SwiftUI

@main struct BeeboApp: App {
    @State private var studio = Studio()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Beebo", id: "editor") {
            Workspace(studio: studio)
                .frame(minWidth: 820, minHeight: 592)
                .onAppear { studio.launch() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    studio.terminate()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1016, height: 688)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Show Beebo") { showEditor() }.keyboardShortcut("1")
                Button("Import Audio…") { showEditor(); studio.choosingFiles = true }
                    .keyboardShortcut("o").disabled(studio.active || studio.reviewing || studio.inMeeting)
                Button("Save Transcript…") { studio.save() }
                    .keyboardShortcut("s").disabled(studio.active || studio.page == .meetings || studio.recorder.text.isEmpty)
            }
            CommandMenu("Dictation") {
                Button(studio.actionTitle) { studio.page = .dictate; studio.toggle() }
                    .disabled((studio.recorder.isBusy && !studio.importing) || studio.reviewing || studio.inMeeting)
                    .keyboardShortcut("r")
                Button("Cancel", action: studio.cancel)
                    .keyboardShortcut(.escape, modifiers: []).disabled(!studio.active || studio.inMeeting)
            }
        }
        MenuBarExtra {
            Button("Show Beebo") { showEditor() }
            Divider()
            Button(studio.actionTitle) { studio.toggle(fromOtherApp: true) }
                .disabled(studio.recorder.isBusy || studio.reviewing || studio.inMeeting)
            if studio.inMeeting {
                Button("Show Meeting") { showEditor() }
            } else if studio.active {
                Button("Cancel", action: studio.cancel)
            } else {
                Button("Copy Transcript") { studio.copy(studio.recorder.text) }
                    .disabled(studio.recorder.text.isEmpty)
            }
            Divider()
            SettingsLink { Text("Settings…") }
            Button("Quit Beebo") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Label(studio.active ? "Beebo active" : "Beebo",
                  systemImage: studio.active ? "record.circle.fill" : "waveform")
        }
        Settings {
            Preferences(studio: studio)
                .onAppear { NSApp.activate() }
        }
    }

    private func showEditor() {
        if !studio.inMeeting { studio.page = .dictate }
        openWindow(id: "editor")
        NSApp.activate()
    }
}
