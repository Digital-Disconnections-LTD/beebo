import Foundation

@main @MainActor
struct DeviceChecks {
    static func main() {
        let suite = "DeviceChecks.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let initial = Recorder(defaults: defaults)
        precondition(initial.microphoneUID.isEmpty)
        initial.routeMicrophone(inputs: { fatalError("Unnecessary enumeration") },
                                select: { _ in fatalError("Default should not override the input") })
        initial.microphoneUID = "usb"
        let recorder = Recorder(defaults: defaults)
        precondition(recorder.microphoneUID == "usb")

        let other = MicrophoneDevice(id: "built-in", name: "Microphone", object: 5)
        let usb = MicrophoneDevice(id: "usb", name: "Microphone", object: 6)
        var selected: [UInt32] = []
        recorder.routeMicrophone(inputs: { [other, usb] }) { selected.append($0); return true }
        precondition(selected == [6] && !recorder.microphoneFallback)

        recorder.routeMicrophone(inputs: { [other] }) { _ in fatalError("Missing device selected") }
        precondition(recorder.microphoneFallback && recorder.microphoneUID == "usb")
        recorder.routeMicrophone(inputs: { [usb] }) { selected.append($0); return false }
        precondition(recorder.microphoneFallback && recorder.microphoneUID == "usb")
        let reconnected = MicrophoneDevice(id: "usb", name: "New name", object: 11)
        recorder.routeMicrophone(inputs: { [other, reconnected] }) { selected.append($0); return true }
        precondition(selected == [6, 6, 11] && !recorder.microphoneFallback)
        recorder.microphoneUID = ""
        precondition(Recorder(defaults: defaults).microphoneUID.isEmpty)
        print("Passed initial selection, UID persistence, duplicate names, disconnect, routing failure, reconnect and reset.")

        let live = MicrophoneDevice.inputs()
        precondition(Set(live.map(\.id)).count == live.count)
        precondition(live.allSatisfy { !$0.id.isEmpty && !$0.name.isEmpty && $0.object != 0 })
        print("Enumerated \(live.count) Core Audio input devices without capturing audio.")
    }
}
