import Foundation

/// The home page's event card: the server's event (AppConfig `event`) until it ends, otherwise the next double-XP weekend
/// while the `doubleWeekends` switch is on, with a countdown to its start or end. Weekends are the player's own Saturday and
/// Sunday, as the season pass counts them. Web: homeEvent.ts.
struct HomeEvent: Equatable {
    enum CountdownLabel: Equatable {
        case startsIn, endsIn
        var text: String { self == .startsIn ? String(localized: "Starts in") : String(localized: "Ends in") }
    }

    let id: String
    let kicker: String
    let title: String
    let countdownLabel: CountdownLabel
    let countdownAt: Date
    let play: AppConfig.Event.Play?

    /// The weekend running now, or the next one: local Saturday 00:00 to Monday 00:00.
    static func doubleWeekend(_ now: Date, calendar: Calendar = .current) -> (starts: Date, ends: Date) {
        let today = calendar.startOfDay(for: now)
        let weekday = calendar.component(.weekday, from: now) // 1 Sunday … 7 Saturday
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        switch weekday {
        case 7: return (day(0), day(2))
        case 1: return (day(-1), day(1))
        default: return (day(7 - weekday), day(9 - weekday))
        }
    }

    static func current(now: Date, server: AppConfig.Event?, doubleWeekends: Bool, calendar: Calendar = .current) -> HomeEvent? {
        if let server, server.ends > now {
            let upcoming = server.starts.map { $0 > now } ?? false
            return HomeEvent(id: "event-\(server.id)", kicker: server.kicker ?? String(localized: "Event"), title: server.title,
                             countdownLabel: upcoming ? .startsIn : .endsIn,
                             countdownAt: upcoming ? (server.starts ?? server.ends) : server.ends, play: server.play)
        }
        guard doubleWeekends else { return nil }
        let weekend = doubleWeekend(now, calendar: calendar)
        return weekend.starts <= now
            ? HomeEvent(id: "weekend", kicker: String(localized: "Double XP"), title: String(localized: "4 XP a win this weekend"),
                        countdownLabel: .endsIn, countdownAt: weekend.ends, play: .quick)
            : HomeEvent(id: "weekend", kicker: String(localized: "Event"), title: String(localized: "Double XP weekend"),
                        countdownLabel: .startsIn, countdownAt: weekend.starts, play: .quick)
    }

    /// "2d 4h", "5h 12m", "12m 30s", "30s".
    /// When `countdownText` next changes after `date`: a moment after each whole minute left while it reads hours or days,
    /// each second in its last hour, never once it reads 0s. A ticking countdown redraws the home page, so it ticks only when
    /// it must. The words count whole seconds rounded down, so they change just after a boundary passes, not on it.
    static func nextCountdownChange(after date: Date, at end: Date) -> Date? {
        let seconds = Int(end.timeIntervalSince(date).rounded(.down))
        let unit = seconds > 3_600 ? 60 : 1
        let boundary = seconds / unit * unit
        guard boundary > 0 else { return nil }
        return end.addingTimeInterval(-Double(boundary) + 0.001)
    }

    static func countdownText(_ interval: TimeInterval) -> String {
        let s = max(0, Int(interval.rounded(.down)))
        let d = s / 86_400, h = (s % 86_400) / 3_600, m = (s % 3_600) / 60, sec = s % 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m \(sec)s" }
        return "\(sec)s"
    }
}
