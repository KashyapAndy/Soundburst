//
//  AudioDevices.swift
//  Soundburst
//
//  Core Audio helpers: list input devices, find the system default input,
//  and observe device / default-input changes.
//

import CoreAudio
import Foundation

struct AudioInputDevice: Equatable, Identifiable {
    let id: AudioDeviceID
    /// Stable across reboots and reconnects; used to remember the user's choice and per-device calibration.
    let uid: String
    let name: String
}

enum AudioDevices {
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    static func inputDevices() -> [AudioInputDevice] {
        var address = globalAddress(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter { hasInput($0) && !isHiddenOrPrivate($0) }.compactMap(device(for:))
    }

    /// Core Audio creates hidden helper devices (e.g. "CADefaultDeviceAggregate-…") that apps
    /// shouldn't show. User-made aggregate devices from Audio MIDI Setup are kept.
    private static func isHiddenOrPrivate(_ id: AudioDeviceID) -> Bool {
        if u32(id, kAudioDevicePropertyIsHidden) == 1 { return true }
        if u32(id, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeAggregate {
            var address = globalAddress(kAudioAggregateDevicePropertyComposition)
            var value: Unmanaged<CFDictionary>?
            var size = UInt32(MemoryLayout<Unmanaged<CFDictionary>?>.size)
            let status = withUnsafeMutablePointer(to: &value) {
                AudioObjectGetPropertyData(id, &address, 0, nil, &size, $0)
            }
            if status == noErr, let dict = value?.takeRetainedValue() as? [String: Any],
               (dict[kAudioAggregateDeviceIsPrivateKey] as? NSNumber)?.boolValue == true {
                return true
            }
        }
        return string(id, kAudioObjectPropertyName)?.hasPrefix("CADefaultDeviceAggregate") == true
    }

    private static func u32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = globalAddress(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    static func defaultInputDevice() -> AudioInputDevice? {
        var address = globalAddress(kAudioHardwarePropertyDefaultInputDevice)
        var id = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        return device(for: id)
    }

    static func inputDevice(withUID uid: String) -> AudioInputDevice? {
        inputDevices().first { $0.uid == uid }
    }

    // MARK: - Observation

    /// Calls `handler` on the main queue when devices are added/removed or the default input changes.
    final class Observer {
        private var block: AudioObjectPropertyListenerBlock?
        private let selectors = [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice]

        init(handler: @escaping () -> Void) {
            let block: AudioObjectPropertyListenerBlock = { _, _ in handler() }
            self.block = block
            for selector in selectors {
                var address = AudioDevices.globalAddress(selector)
                AudioObjectAddPropertyListenerBlock(AudioDevices.system, &address, .main, block)
            }
        }

        func invalidate() {
            guard let block else { return }
            for selector in selectors {
                var address = AudioDevices.globalAddress(selector)
                AudioObjectRemovePropertyListenerBlock(AudioDevices.system, &address, .main, block)
            }
            self.block = nil
        }

        deinit { invalidate() }
    }

    // MARK: - Property helpers

    private static func globalAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    private static func hasInput(_ id: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func device(for id: AudioDeviceID) -> AudioInputDevice? {
        guard let uid = string(id, kAudioDevicePropertyDeviceUID) else { return nil }
        let name = string(id, kAudioObjectPropertyName) ?? "Microphone"
        return AudioInputDevice(id: id, uid: uid, name: name)
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = globalAddress(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, $0)
        }
        guard status == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }
}
