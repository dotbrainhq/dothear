import Foundation

/// Whether macOS lets dotHear record what the Mac plays.
///
/// macOS has no public call for this permission: a refused tap just delivers silence.
/// These are the two calls the system's own privacy framework uses, looked up at run time,
/// so a macOS that drops them leaves `status` unknown instead of failing to launch.
nonisolated enum SystemAudioAccess {
    enum Status { case allowed, refused, notAsked, unknown }

    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32
    private typealias Request =
        @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void

    private static let service = "kTCCServiceAudioCapture"

    static var status: Status {
        guard let symbol = lookUp("TCCAccessPreflight") else { return .unknown }
        switch unsafeBitCast(symbol, to: Preflight.self)(service as CFString, nil) {
        case 0: return .allowed
        case 1: return .refused
        default: return .notAsked
        }
    }

    /// Shows the macOS question when it has not been answered yet. Nil when this macOS
    /// has no way to ask ahead of time.
    static func request() async -> Bool? {
        guard let symbol = lookUp("TCCAccessRequest") else { return nil }
        let request = unsafeBitCast(symbol, to: Request.self)
        return await withCheckedContinuation { waiting in
            request(service as CFString, nil) { allowed in
                waiting.resume(returning: allowed)
            }
        }
    }

    private static func lookUp(_ name: String) -> UnsafeMutableRawPointer? {
        let library = "/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC"
        guard let handle = dlopen(library, RTLD_NOW) else { return nil }
        return dlsym(handle, name)
    }
}
