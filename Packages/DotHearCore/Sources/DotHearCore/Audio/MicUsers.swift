import CoreAudio
import Foundation

/// Which apps hold the microphone right now. dotHear uses it to offer to listen when a
/// call starts; it never reads anyone's audio for this.
public enum MicUsers {
    /// Bundle identifiers of the other apps recording from an input device.
    public static func bundleIDs() -> [String] {
        let own = ProcessInfo.processInfo.processIdentifier
        return processes().compactMap { process in
            guard number(kAudioProcessPropertyIsRunningInput, of: process) != 0,
                number(kAudioProcessPropertyPID, of: process) != UInt32(own)
            else { return nil }
            return bundleID(of: process)
        }
    }

    /// The call app among `bundleIDs`, by the name people know it by.
    public static func callApp(among bundleIDs: [String]) -> String? {
        for id in bundleIDs {
            if let app = callApps.first(where: { id == $0.prefix || id.hasPrefix($0.prefix + ".") }) {
                return app.name
            }
        }
        return nil
    }

    /// Apps people take calls in. A browser counts, since Meet and many others run there.
    /// Helper processes carry the app's identifier as a prefix.
    private static let callApps: [(prefix: String, name: String)] = [
        ("us.zoom.xos", "Zoom"),
        ("com.microsoft.teams2", "Microsoft Teams"),
        ("com.microsoft.teams", "Microsoft Teams"),
        ("com.tinyspeck.slackmacgap", "Slack"),
        ("com.apple.FaceTime", "FaceTime"),
        ("com.hnc.Discord", "Discord"),
        ("com.cisco.webexmeetingsapp", "Webex"),
        ("Cisco-Systems.Spark", "Webex"),
        ("net.whatsapp.WhatsApp", "WhatsApp"),
        ("com.google.Chrome", "Google Chrome"),
        ("com.apple.Safari", "Safari"),
        ("com.apple.WebKit.GPU", "Safari"),
        ("company.thebrowser.Browser", "Arc"),
        ("org.mozilla.firefox", "Firefox"),
        ("com.microsoft.edgemac", "Microsoft Edge"),
        ("com.brave.Browser", "Brave"),
    ]

    private static func processes() -> [AudioObjectID] {
        var address = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0
        else { return [] }
        var ids = [AudioObjectID](
            repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else {
            return []
        }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func number(_ selector: AudioObjectPropertySelector, of object: AudioObjectID)
        -> UInt32
    {
        var address = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else {
            return 0
        }
        return value
    }

    private static func bundleID(of process: AudioObjectID) -> String? {
        var address = address(kAudioProcessPropertyBundleID)
        var value: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(process, &address, 0, nil, &size, pointer)
        }
        let id = value as String
        return status == noErr && !id.isEmpty ? id : nil
    }

    private static func address(_ selector: AudioObjectPropertySelector)
        -> AudioObjectPropertyAddress
    {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
    }
}
