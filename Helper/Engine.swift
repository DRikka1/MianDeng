import Foundation
import IOKit
import os

// All policy transitions and notifications run on the main run loop. No
// persistent HPM handle is kept across either a detach or system sleep.
final class LightEngine {
    static let shared = LightEngine()
    private var input: Inputs?
    private var policy = LightPolicy()
    private var lastApplied: Bool?
    private var changedDark = false
    private var pending: DispatchWorkItem?
    private var boundary: DispatchSourceTimer?
    private var scheduledFor: Date?
    private var trailingPower: DispatchWorkItem?
    private var settling: [DispatchWorkItem] = []
    private var request = 0
    private var generation = 0
    private var lastPower = Date.distantPast
    private var lastReason: Reason = .ordinary
    private(set) var lastReading: Reading?
    var emit: ((Reading) -> Void)?
    private(set) var mask: Int32 = 0
    private let logger = Logger(subsystem: Identity.service, category: "lamp")
    func start() {
        mask = md_subscribe { event, value in
            LightEngine.shared.systemEvent(Int(event), lid: Int(value))
        }
        for name in [
            NSNotification.Name.NSSystemTimeZoneDidChange, NSNotification.Name.NSSystemClockDidChange,
            NSNotification.Name.NSCalendarDayChanged,
        ] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.tick("时间变更", recompute: true)
            }
        }
    }
    func configure(_ newValue: Inputs, request: Int) {
        let first = input == nil
        input = newValue
        self.request = request
        tick(first ? "连接" : "更新规则", recompute: true)
        if first { settle() }
    }
    private func systemEvent(_ event: Int, lid: Int) {
        guard input != nil else { return }
        switch event {
        case Int(MD_LID):
            guard (lid == 1) != policy.closed else { return }
            tick(lid == 1 ? "合盖" : "开盖", lid: lid)
            if lid == 0 { settle() }
        case Int(MD_SLEEP):
            if lid == 1 && !policy.closed { tick("休眠前", lid: lid) }
        case Int(MD_POWER):
            // Battery updates often arrive in groups. Keep the final event:
            // a cable may have been reattached in the same one-second burst.
            let elapsed = Date().timeIntervalSince(lastPower)
            if (0..<1).contains(elapsed) && (lid == 1) == policy.closed {
                if trailingPower == nil {
                    let item = DispatchWorkItem { [weak self] in
                        self?.readPower(lid: Int(md_lid_closed()))
                    }
                    trailingPower = item
                    DispatchQueue.main.asyncAfter(deadline: .now() + (1 - elapsed), execute: item)
                }
            } else {
                readPower(lid: lid)
            }
        case Int(MD_WAKE):
            tick("醒来", lid: lid, recompute: true)
            settle()
        default: break
        }
    }
    private func readPower(lid: Int) {
        trailingPower?.cancel()
        trailingPower = nil
        lastPower = Date()
        let before = lastReading
        tick("电源变化", lid: lid)
        // Same verified output: no need for three more hardware reads.
        // Keep any earlier hot-plug checks already in progress.
        if let before, let after = lastReading, pending == nil,
            before.state == .normal || before.state == .dimmed, before.hasSameOutput(as: after)
        {
            return
        }
        settle()
    }
    private func settle() {
        settling.forEach { $0.cancel() }
        settling = [0.85, 3.5, 8.5].map { delay in
            let item = DispatchWorkItem { [weak self] in self?.tick("复核") }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
            return item
        }
    }
    private func replaceTimer() {
        boundary?.cancel()
        boundary = nil
        scheduledFor = nil
        guard let input, input.rules.mode == .automatic else { return }
        let alarm = input.rules.window.nextBoundary(after: Date())
        guard let next = [alarm, policy.waitUntil].compactMap({ $0 }).min() else { return }
        scheduledFor = next
        let t = DispatchSource.makeTimerSource(queue: .main)
        let seconds = next.timeIntervalSince1970
        let target = timespec(tv_sec: Int(seconds), tv_nsec: Int((seconds - floor(seconds)) * 1e9))
        t.schedule(
            wallDeadline: DispatchWallTime(timespec: target) + .milliseconds(50), leeway: .milliseconds(120))
        let title = next == policy.waitUntil ? "开盖复核" : "定时"
        t.setEventHandler { [weak self] in self?.tick(title, recompute: true) }
        t.resume()
        boundary = t
    }
    private func tick(_ event: String, lid: Int? = nil, recompute: Bool = false) {
        guard let input else { return }
        let current = lid ?? Int(md_lid_closed())
        let closed = current < 0 ? policy.closed : current == 1
        let now = Date()
        let waiting = policy.waitUntil
        let reason = policy.evaluate(input, lidClosed: closed, at: now)
        // A power or settling read doesn't change the next calendar boundary.
        if recompute || waiting != policy.waitUntil || (scheduledFor.map { $0 <= now } ?? false) {
            replaceTimer()
        }
        if reason == lastReason && pending != nil { return }
        generation += 1
        pending?.cancel()
        pending = nil
        lastReason = reason
        // If the cable is already controlled, first check for a reset. Schedule
        // changes that agree with each other never flash the opposite colour.
        drive(reason, event: event, write: lastApplied != reason.dim, attempt: 0)
    }
    private func drive(_ reason: Reason, event: String, write: Bool, attempt: Int) {
        var result = md_command(Int32(write ? (reason.dim ? MD_DARK : MD_NORMAL) : MD_READ))
        let version = String(cString: md_text(&result, Int32(MD_VERSION)))
        let port = String(cString: md_text(&result, Int32(MD_PORT)))
        let error = String(cString: md_text(&result, Int32(MD_REASON)))
        let status = Int(result.status)
        var report = Reading(
            state: .reading, reason: reason, firmware: version, port: port, lidClosed: policy.closed,
            event: event, request: request)
        if write && result.wrote > 0 && reason.dim { changedDark = true }
        func later(_ seconds: Double, writing: Bool, next: Int) {
            let seq = generation
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.generation == seq, self.input != nil else { return }
                self.pending = nil
                self.drive(reason, event: event, write: writing, attempt: next)
            }
            pending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
        }
        switch status {
        case Int(MD_ABSENT):
            report.state = .absent
            lastApplied = nil
        case Int(MD_PORT_MISSING), Int(MD_PORT_MULTIPLE), Int(MD_PORT_LAYOUT),
            Int(MD_PORT_STATE), Int(MD_PORT_IO):
            lastApplied = nil
            report.state = .portIssue
            let message: (String, String)
            switch status {
            case Int(MD_PORT_MISSING):
                message = ("P01", "系统未列出可识别的 MagSafe 3 端口。")
            case Int(MD_PORT_MULTIPLE):
                message = ("P02", "发现多个候选端口，已暂停调光。")
            case Int(MD_PORT_LAYOUT):
                message = ("P03", "检测到 MagSafe 端口，控制器结构暂不支持。")
            case Int(MD_PORT_STATE):
                message = ("P04", "系统没有提供可信的线缆连接状态。")
            default:
                message = ("P05", "未能读取系统端口列表，请刷新后再试。")
            }
            report.diagnostic = message.0
            report.detail = message.1
        case Int(MD_UNSUPPORTED):
            report.state = .unsupported
            lastApplied = nil
            if version == "3.2.0" {
                report.diagnostic = "F02"
                report.detail = "线缆返回的版本信息格式异常，已暂停调光。"
            } else {
                report.diagnostic = "F01"
                report.detail = "线缆固件 \(version) 暂不支持调光，仅支持 3.2.0。"
            }
        case Int(MD_OK):
            if write {
                // Wait for the colour transition without delaying the power manager.
                lastApplied = reason.dim
                later(0.48, writing: false, next: attempt)
                return
            }
            let zero = result.pwm0 == 0 && result.pwm3 == 0
            let matches = reason.dim ? zero : (result.selector == 0 || !zero)
            if !matches && attempt < 3 {
                if attempt == 0 {
                    // Re-open after resets. Both colours are always updated together.
                    lastApplied = nil
                    drive(reason, event: event, write: true, attempt: 1)
                } else {
                    later(0.42, writing: attempt == 2, next: attempt + 1)
                }
                return
            }
            report.pwm0 = Int(result.pwm0)
            report.pwm3 = Int(result.pwm3)
            report.selector = Int(result.selector)
            if matches {
                report.state = reason.dim ? .dimmed : .normal
                changedDark = reason.dim
                lastApplied = reason.dim
            } else {
                report.state = .failed
                report.diagnostic = "L02"
                report.detail = "线缆输出尚未达到目标。请重试，或重新连接 MagSafe。"
                lastApplied = nil
            }
        default:
            lastApplied = nil
            if attempt < 2 {
                later(0.65, writing: true, next: attempt + 1)
                return
            }
            report.state = .failed
            // Keep diagnostics stable and safe to copy. Don't include raw transport errors.
            if error.hasPrefix("cannot open the AppleHPM") {
                report.diagnostic = error.contains("plugin") ? "H01" : "H02"
                report.detail = "找到 MagSafe 端口，但系统未能打开控制接口。请在“状态与设置”中复制诊断信息。"
            } else if version.isEmpty {
                report.diagnostic = "F03"
                report.detail = "已找到端口，暂时读不到线缆固件。请重新连接 MagSafe 后刷新。"
            } else {
                report.diagnostic = "L01"
                report.detail = "已识别线缆，暂时无法调整指示灯。请重新连接后刷新。"
            }
        }
        if mask & 1 == 0 && report.detail.isEmpty { report.detail = "系统未提供合盖通知，将在电源事件时复核。" }
        if lastReading?.state != report.state || lastReading?.reason != report.reason
            || lastReading?.lidClosed != report.lidClosed
        {
            logger.info("LED \(report.state.rawValue,privacy:.public) / \(event,privacy:.private)")
        }
        // Always acknowledge new requests, even when they produce the same output.
        if let prior = lastReading, prior.request == report.request, prior.hasSameOutput(as: report) {
            return
        }
        lastReading = report
        emit?(report)
    }
    @discardableResult func releaseLight() -> Bool {
        generation += 1
        pending?.cancel()
        pending = nil
        boundary?.cancel()
        boundary = nil
        scheduledFor = nil
        trailingPower?.cancel()
        trailingPower = nil
        lastPower = .distantPast
        settling.forEach { $0.cancel() }
        settling = []
        input = nil
        lastApplied = nil
        policy = LightPolicy()
        lastReading = nil
        if !changedDark { return true }
        let response = md_command(Int32(MD_NORMAL))
        if response.status == Int32(MD_OK) || response.status == Int32(MD_ABSENT) {
            changedDark = false
            return true
        }
        return false
    }
}
