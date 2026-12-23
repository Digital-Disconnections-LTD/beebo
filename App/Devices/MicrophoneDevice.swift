import AVFoundation
import AudioToolbox
import CoreAudio

struct MicrophoneDevice: Identifiable {
    let id: String // Hardware UID, stable across restarts unlike AudioDeviceID.
    let name: String
    let object: AudioDeviceID

    static func inputs() -> [Self] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &bytes) == noErr, bytes >= MemoryLayout<AudioDeviceID>.stride,
              Int(bytes).isMultiple(of: MemoryLayout<AudioDeviceID>.stride) else { return [] }
        let stride = MemoryLayout<AudioDeviceID>.stride
        var ids = [AudioDeviceID](repeating: 0, count: Int(bytes) / stride)
        let status = ids.withUnsafeMutableBytes {
            AudioObjectGetPropertyData(system, &address, 0, nil, &bytes, $0.baseAddress!)
        }
        guard status == noErr else { return [] }
        return ids.prefix(Int(bytes) / stride).compactMap { object -> Self? in
            var aliveAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsAlive, mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain)
            var alive: UInt32 = 0
            var aliveSize = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(object, &aliveAddress, 0, nil, &aliveSize, &alive) == noErr,
                  alive != 0 else { return nil }
            var streams = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain)
            var size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(object, &streams, 0, nil, &size) == noErr, size > 0,
                  let uid = string(object, kAudioDevicePropertyDeviceUID), !uid.isEmpty,
                  let name = string(object, kAudioObjectPropertyName) else { return nil }
            return Self(id: uid, name: name, object: object)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func string(_ object: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var bytes = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &bytes, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    // Affect this engine's input unit only. Resolve the UID on each new session
    // so a reconnected device can have a different transient object ID.
    static func select(_ object: AudioDeviceID, on node: AVAudioInputNode) -> Bool {
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            return node.withAudioUnit { unit in setDevice(object, unit: unit) }
        } else {
            return setDevice(object, unit: node.audioUnit)
        }
        #else
        return setDevice(object, unit: node.audioUnit)
        #endif
    }

    private static func setDevice(_ object: AudioDeviceID, unit: AudioUnit?) -> Bool {
        guard let unit else { return false }
        var selected = object
        return AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global,
                                    0, &selected, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr
    }
}
