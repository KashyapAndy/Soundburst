//
//  OutputActivity.swift
//  Soundburst
//
//  Is audio playing through something the mic can hear (built-in speakers,
//  display / TV speakers, AirPlay)? Device-level Core Audio queries only:
//  no permission prompt, nothing is captured.
//

import CoreAudio
import Foundation

enum OutputActivity {
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let headphonesDataSource: UInt32 = 0x6864_706E  // 'hdpn'

    /// True when the default output is a speaker, some app is playing through it, and it isn't muted.
    static func speakerAudioActive() -> Bool {
        guard let device = defaultOutputDevice(),
              u32(device, kAudioDevicePropertyDeviceIsRunningSomewhere) == 1,
              u32(device, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput) != 1 else { return false }
        return isSpeaker(device)
    }

    /// Built-in speakers (not the headphone jack), HDMI / DisplayPort displays and AirPlay count as speakers.
    /// Bluetooth and USB are assumed to be headphones or headsets (AirPods, USB headsets) — the common case.
    private static func isSpeaker(_ device: AudioDeviceID) -> Bool {
        switch u32(device, kAudioDevicePropertyTransportType) {
        case kAudioDeviceTransportTypeBuiltIn:
            return u32(device, kAudioDevicePropertyDataSource, scope: kAudioObjectPropertyScopeOutput) != headphonesDataSource
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeAirPlay:
            return true
        default:
            return false
        }
    }

    private static func defaultOutputDevice() -> AudioDeviceID? {
        guard let id = u32(system, kAudioHardwarePropertyDefaultOutputDevice), id != kAudioObjectUnknown else { return nil }
        return id
    }

    private static func u32(
        _ object: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }
}
