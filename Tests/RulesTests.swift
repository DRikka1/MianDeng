import Foundation

@main struct RuleTests {
    static func main() throws {
        var checked = 0
        func verify(_ test: Bool, _ message: String) {
            precondition(test, message)
            checked += 1
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let mon = cal.date(from: DateComponents(year: 2026, month: 12, day: 28))!
        func t(_ day: Int, _ h: Int, _ m: Int = 0) -> Date {
            mon.addingTimeInterval(Double((day * 1440 + h * 60 + m) * 60))
        }
        let regular = NightWindow(enabled: true, start: 23 * 60, end: 7 * 60, days: 127)
        let weekdays = NightWindow(enabled: true, start: 1320, end: 450, days: 31)
        verify(!regular.contains(t(0, 22, 59), calendar: cal), "before")
        verify(regular.contains(t(0, 23), calendar: cal), "start inclusive")
        verify(regular.contains(t(1, 0), calendar: cal), "midnight")
        verify(!regular.contains(t(1, 7), calendar: cal), "end exclusive")
        verify(weekdays.contains(t(5, 7, 29), calendar: cal), "Friday window runs into Saturday")
        verify(!weekdays.contains(t(0, 7, 29), calendar: cal), "Monday morning belongs to Sunday")
        verify(weekdays.nextBoundary(after: t(5, 7, 30), calendar: cal) == t(7, 22), "next week")
        var same = regular
        same.end = same.start
        verify(!same.usable && same.nextBoundary(after: mon, calendar: cal) == nil, "same disabled")
        var inputs = Inputs()
        var policy = LightPolicy()
        func now(_ closed: Bool, _ h: Int, _ reason: Reason, day: Int = 0) {
            let result = policy.evaluate(inputs, lidClosed: closed, at: t(day, h), calendar: cal)
            verify(result == reason, "got \(result), expected \(reason)")
        }
        now(false, 20, .ordinary)
        now(true, 21, .beforeSleep)
        inputs.focusActive = true
        now(true, 22, .focus)
        now(false, 22, .focus)
        now(true, 22, .focus)
        inputs.focusActive = false
        now(true, 7, .ordinary, day: 1)
        now(false, 8, .ordinary, day: 1)
        now(true, 8, .beforeSleep, day: 1)
        inputs.rules.window = regular
        now(true, 23, .schedule)
        inputs.focusActive = true
        now(true, 23, .both)
        inputs.focusActive = false
        now(true, 2, .schedule, day: 1)
        now(true, 7, .ordinary, day: 1)
        inputs.rules.prepareOnClose = false
        now(false, 20, .ordinary)
        now(true, 20, .ordinary)
        inputs.focusActive = true
        now(true, 22, .focus)
        inputs.rules.followSleep = false
        now(true, 22, .ordinary)
        now(true, 23, .schedule)
        inputs.rules.mode = .normal
        now(true, 23, .manualNormal)
        inputs.rules.mode = .dark
        now(false, 9, .manualDim)
        // Mac sleeps first. The first signal after wake may be the lid,
        // an AC transition, a settings refresh, or the actual Focus change.
        inputs = Inputs()
        policy = LightPolicy()
        let base = t(0, 21)
        func after(_ seconds: Double, closed: Bool = false, _ expected: Reason) {
            let got = policy.evaluate(
                inputs, lidClosed: closed, at: base.addingTimeInterval(seconds), calendar: cal)
            verify(got == expected, "open grace got \(got) expected \(expected)")
        }
        after(0, closed: true, .beforeSleep)
        after(900, .syncOnOpen)
        after(901, .syncOnOpen)
        after(905.99, .syncOnOpen)
        after(906, .ordinary)
        verify(policy.waitUntil == nil, "grace ends exactly once")
        after(912, closed: true, .beforeSleep)
        after(914, .syncOnOpen)
        inputs.focusActive = true
        after(916, .focus)
        verify(policy.waitUntil == nil, "Focus takes precedence")
        inputs.focusActive = false
        after(917, .ordinary)
        after(920, closed: true, .beforeSleep)
        after(921, .syncOnOpen)
        inputs.rules.mode = .normal
        after(922, .manualNormal)
        inputs.rules.mode = .automatic
        after(923, .ordinary)
        inputs.rules.followSleep = false
        after(924, closed: true, .beforeSleep)
        after(925, .ordinary)
        inputs.rules.prepareOnClose = false
        after(926, closed: true, .ordinary)
        verify(!NightWindow(days: 0).valid && !NightWindow(days: 128).valid, "bad day mask")
        verify(!NightWindow(start: -1).valid && !NightWindow(end: 1440).valid, "bad time")
        var pacific = cal
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        func local(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            pacific.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
        }
        verify(regular.nextBoundary(after: local(3, 7, 23), calendar: pacific) == local(3, 8, 7), "spring DST")
        verify(regular.nextBoundary(after: local(10, 31, 23), calendar: pacific) == local(11, 1, 7), "fall DST")
        let gap = NightWindow(enabled: true, start: 150, end: 270, days: 127)
        verify(gap.nextBoundary(after: local(3, 8, 0), calendar: pacific) == local(3, 8, 3), "spring gap")
        let regular2 = NightWindow(enabled: true, start: 450, end: 480, days: 65)
        for window in [regular, weekdays, regular2, NightWindow(enabled: true, start: 0, end: 1, days: 8)] {
            var predicted = window.nextBoundary(after: t(0, 0), calendar: cal)
            var last = window.contains(mon, calendar: cal)
            for minute in 1...11 * 1440 {
                let date = mon.addingTimeInterval(Double(minute) * 60)
                let lit = window.contains(date, calendar: cal)
                verify((predicted == date) == (lit != last), "boundary agreement \(date)")
                if lit != last { predicted = window.nextBoundary(after: date, calendar: cal) }
                last = lit
            }
        }
        let encoded = try JSONEncoder().encode(inputs)
        let decoded = try JSONDecoder().decode(Inputs.self, from: encoded)
        verify(decoded == inputs, "configuration round trip")
        print("PASS \(checked) schedule and rule assertions")
    }
}
