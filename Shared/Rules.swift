import Foundation

enum LightMode: String, Codable, CaseIterable {
    case automatic, dark, normal
    var label: String {
        switch self {
        case .automatic: return "自动"
        case .dark: return "保持熄灭"
        case .normal: return "正常显示"
        }
    }
}

struct NightWindow: Codable, Equatable {
    var enabled = false
    var start = 23 * 60
    var end = 7 * 60
    // Bit zero is Monday. An overnight window belongs to the day it starts on.
    var days: Int = 127

    var valid: Bool { (0..<1440).contains(start) && (0..<1440).contains(end) && (1...127).contains(days) }
    var crossesMidnight: Bool { start > end }
    var usable: Bool { enabled && valid && start != end }
    func daySelected(_ day: Int) -> Bool { (0...6).contains(day) && (days & (1 << day)) != 0 }
    static func day(_ date: Date, _ calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }
    static func minute(_ date: Date, _ calendar: Calendar) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }
    static func time(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard usable else { return false }
        let m = Self.minute(date, calendar)
        let day = Self.day(date, calendar)
        if start < end { return daySelected(day) && m >= start && m < end }
        return (daySelected(day) && m >= start) || (daySelected((day + 6) % 7) && m < end)
    }
    // Use wall-clock dates in the local time zone, including DST changes.
    func nextBoundary(after now: Date, calendar: Calendar = .current) -> Date? {
        guard usable else { return nil }
        let today = calendar.startOfDay(for: now)
        var found: [Date] = []
        for i in -1...8 {
            guard let anchor = calendar.date(byAdding: .day, value: i, to: today),
                daySelected(Self.day(anchor, calendar)),
                let endAnchor = calendar.date(byAdding: .day, value: crossesMidnight ? 1 : 0, to: anchor)
            else { continue }
            for (day, minute) in [(anchor, start), (endAnchor, end)] {
                for repeated in [Calendar.RepeatedTimePolicy.first, .last] {
                    if let candidate = calendar.date(
                        bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day,
                        matchingPolicy: .nextTime, repeatedTimePolicy: repeated, direction: .forward),
                        candidate > now, calendar.isDate(candidate, inSameDayAs: day)
                    {
                        found.append(candidate)
                    }
                }
            }
        }
        if let dst = calendar.timeZone.nextDaylightSavingTimeTransition(after: now) { found.append(dst) }
        return found.sorted().first { candidate in
            contains(candidate.addingTimeInterval(-0.25), calendar: calendar)
                != contains(candidate, calendar: calendar)
        }
    }
}

struct Rules: Codable, Equatable {
    var mode = LightMode.automatic
    var followSleep = true
    var prepareOnClose = true
    var window = NightWindow()
}
struct Inputs: Codable, Equatable {
    var rules = Rules()
    var focusActive = false
}

enum Reason: String, Codable {
    case manualDim, manualNormal, focus, schedule, both, beforeSleep, syncOnOpen, ordinary
    var dim: Bool { self != .ordinary && self != .manualNormal }
    var label: String {
        switch self {
        case .manualDim: return "已手动保持熄灭"
        case .manualNormal: return "已手动恢复系统指示"
        case .focus: return "睡眠专注模式已开启"
        case .schedule: return "在设定的熄灯时段内"
        case .both: return "睡眠专注模式与定时均生效"
        case .beforeSleep: return "合盖提前熄灯"
        case .syncOnOpen: return "刚刚开盖，等待睡眠状态同步"
        case .ordinary: return "由 macOS 显示充电状态"
        }
    }
}

// One anticipation per lid closure. An actual Focus or scheduled interval takes
// ownership once it arrives. Its end can then release the light with the lid shut.
struct LightPolicy {
    private(set) var closed = false
    private(set) var consumed = false
    private(set) var waitUntil: Date?
    private var prepared = false
    mutating func evaluate(_ input: Inputs, lidClosed: Bool, at now: Date, calendar: Calendar = .current)
        -> Reason
    {
        let rules = input.rules
        // A closed Mac can wake several seconds before it receives the paired
        // phone's Focus. Give that event time to arrive before restoring light.
        if closed && !lidClosed && prepared { waitUntil = now.addingTimeInterval(6) }
        if lidClosed || !rules.followSleep || !rules.prepareOnClose || rules.mode != .automatic {
            waitUntil = nil
        }
        prepared = false
        if !lidClosed || !closed { consumed = false }
        closed = lidClosed
        if rules.mode == .normal { return .manualNormal }
        if rules.mode == .dark { return .manualDim }
        let focus = rules.followSleep && input.focusActive
        let timed = rules.window.contains(now, calendar: calendar)
        if focus || timed {
            waitUntil = nil
            if lidClosed { consumed = true }
            return focus ? (timed ? .both : .focus) : .schedule
        }
        if lidClosed && rules.prepareOnClose && !consumed {
            prepared = true
            return .beforeSleep
        }
        if let waitUntil, (0...6).contains(waitUntil.timeIntervalSince(now)), waitUntil > now {
            return .syncOnOpen
        }
        waitUntil = nil
        return .ordinary
    }
}

enum CableStatus: String, Codable {
    case absent, reading, dimmed, normal, unsupported, failed, portIssue
}
struct Reading: Codable, Equatable {
    var state: CableStatus = .reading
    var reason: Reason = .ordinary
    var firmware = ""
    var port: String = ""
    var diagnostic: String = ""
    var detail = ""
    var selector: Int?
    var pwm0: Int?
    var pwm3: Int?
    var lidClosed = false
    var timestamp = Date()
    var event = ""
    var request: Int = 0

    // Settling reads can confirm the same value multiple times. Do not
    // invalidate the view hierarchy or rebuild the menu icon for those.
    func hasSameOutput(as other: Reading) -> Bool {
        state == other.state && reason == other.reason && firmware == other.firmware
            && port == other.port && diagnostic == other.diagnostic && detail == other.detail
            && selector == other.selector && pwm0 == other.pwm0 && pwm3 == other.pwm3
            && lidClosed == other.lidClosed
    }
}
