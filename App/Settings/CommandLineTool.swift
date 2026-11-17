import Foundation

/// `dothear`: dotHear.app/Contents/MacOS/dothear-cli, linked into /usr/local/bin on request.
enum CommandLineTool {
    static let link = "/usr/local/bin/dothear"

    static var binary: String {
        Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/dothear-cli").path
    }

    static var isLinked: Bool {
        #if DEBUG
            // `-commandLinked YES|NO` shows either state without touching /usr/local/bin.
            if let pretend = UserDefaults.standard.string(forKey: "commandLinked") {
                return pretend == "YES"
            }
        #endif
        return (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) == binary
    }

    /// macOS asks for an administrator's password: /usr/local/bin belongs to the system.
    /// - Returns: What went wrong, in macOS's words. Nil when it worked or was cancelled.
    static func add() -> String? {
        let command = "mkdir -p /usr/local/bin && ln -sf \(quoted(binary)) \(link)"
        let escaped = command.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(escaped)\" with administrator privileges")?
            .executeAndReturnError(&error)
        guard let error else { return nil }
        if (error[NSAppleScript.errorNumber] as? Int) == -128 { return nil }
        return error[NSAppleScript.errorMessage] as? String ?? "The command could not be added."
    }

    private static func quoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
