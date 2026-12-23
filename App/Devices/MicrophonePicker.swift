import SwiftUI

struct MicrophonePicker: View {
    @Bindable var recorder: Recorder
    @State private var inputs: [MicrophoneDevice] = []

    private var missing: Bool {
        !recorder.microphoneUID.isEmpty && !inputs.contains { $0.id == recorder.microphoneUID }
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Picker("Microphone", selection: $recorder.microphoneUID) {
                    Text("System Default").tag("")
                    ForEach(inputs) { input in Text(input.name).tag(input.id) }
                    if missing { Text("Disconnected microphone").tag(recorder.microphoneUID) }
                }
                .disabled(recorder.isRecording || recorder.isBusy)
                Button("Refresh microphones", systemImage: "arrow.clockwise", action: refresh)
                    .labelStyle(.iconOnly)
                    .help("Refresh microphones")
            }
            if missing || recorder.microphoneFallback {
                Text("Beebo uses the system default while the selected microphone is unavailable. It will try your choice again next time.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: recorder.isRecording) { refresh() }
    }

    private func refresh() {
        inputs = MicrophoneDevice.inputs()
    }
}
