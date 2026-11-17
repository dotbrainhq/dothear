import DotHearCore
import Foundation

/// How a meeting's date and length are written in lists and on its page.
extension Meeting {
    /// "31 min", "45 sec", "1 hr 12 min".
    var length: String {
        let seconds = Int(duration.rounded())
        if seconds < 60 { return "\(seconds) sec" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) hr" : "\(minutes / 60) hr \(minutes % 60) min"
    }

    /// For a list: the time today, "Yesterday", or the day.
    var listed: String {
        let calendar = Calendar.current
        let when =
            if calendar.isDateInToday(started) {
                started.formatted(date: .omitted, time: .shortened)
            } else if calendar.isDateInYesterday(started) {
                "Yesterday"
            } else {
                started.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
            }
        return "\(when), \(length)"
    }

    /// For the page: the full day and the time.
    var dated: String {
        started.formatted(
            .dateTime.weekday(.abbreviated).day().month(.abbreviated).year().hour().minute())
    }

    var isToday: Bool { Calendar.current.isDateInToday(started) }
}

extension URL {
    /// The path with the home folder written as `~`.
    var shortPath: String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}
