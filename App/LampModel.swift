import AppIntents
import AppKit
import Combine
import ServiceManagement

@MainActor final class LampModel: ObservableObject {
    static let shared = LampModel()
    @Published var rules: Rules {
        didSet {
            guard rules != oldValue else { return }
            if !preview, let blob = try? JSONEncoder().encode(rules) {
                UserDefaults.standard.set(blob, forKey: "rules.v1")
            }
            changed()
        }
    }
    @Published private(set) var auth = AuthorizationState.needed
    @Published private(set) var reading = Reading()
    @Published private(set) var focusActive = false
    @Published private(set) var filterSeen = false
    @Published private(set) var startAtLogin = false
    @Published private(set) var loginPending = false
    @Published private(set) var busy = false
    @Published private(set) var syncing = false
    @Published var message: String?
    @Published var guidance = false
    @Published var showingAbout = false
    @Published var recent: [Reading] = []
    @Published var lastFocusChange: Date?
    var changedSignal: (() -> Void)?
    var showWindow: (() -> Void)?
    var quit: (() -> Void)?
    private let client = HelperClient()
    private var retry: DispatchWorkItem?
    private var retryCount = 0
    private var focusGeneration = 0
    private var pendingStartup = false
    private var started = false
    private var ending = false
    private var observers = [NSObjectProtocol]()
    private var clockObserver: NSObjectProtocol?
    private var rulesTask: DispatchWorkItem?
    #if MD_SHORTCUT_FOCUS
        private let focusKey = "shortcuts."
        private var expiry: DispatchWorkItem?
        @Published private(set) var relay = FocusRelay(
            storedValue: UserDefaults.standard.string(forKey: FocusRelay.storageKey))
        @Published private(set) var copiedLink: FocusRelay.Event?
    #else
        private let focusKey = "filter."
    #endif
    let preview: Bool
    private init() {
        #if MD_PREVIEW
            preview = CommandLine.arguments.contains("--render-test")
        #else
            preview = false
        #endif
        let defaults = UserDefaults.standard
        if !preview, let raw = defaults.data(forKey: "rules.v1"),
            let v = try? JSONDecoder().decode(Rules.self, from: raw), v.window.valid
        {
            rules = v
        } else {
            rules = Rules()
        }
        filterSeen = defaults.bool(forKey: focusKey + "seen")
        lastFocusChange = defaults.object(forKey: focusKey + "changed") as? Date
        focusActive = defaults.bool(forKey: focusKey + "active")
        #if MD_PREVIEW
            if preview {
                auth = .simulation
                filterSeen = true
                startAtLogin = true
                focusActive = true
                var r = rules
                r.window.enabled = true
                rules = r
                reading = Reading(
                    state: .dimmed, reason: .focus, firmware: "3.2.0", selector: 2, pwm0: 0, pwm3: 0,
                    event: "预览")
            }
        #endif
    }
    var needsApproval: Bool { auth == .needed || auth == .upgrading || auth == .disconnected }
    var icon: String {
        if auth == .disconnected || reading.state == .failed || reading.state == .unsupported {
            return "exclamationmark.circle"
        }
        return auth.ready && reading.state == .dimmed ? "moon.stars.fill" : "moon.stars"
    }
    var status: String {
        if busy { return "等待系统授权" }
        switch auth {
        case .needed: return "启用指示灯控制"
        case .upgrading: return "更新控灯组件"
        case .disconnected: return "控灯组件未连接"
        case .waiting, .busy: return "正在连接"
        default: break
        }
        switch reading.state {
        case .absent: return "等待接入 MagSafe"
        case .unsupported: return "线缆暂不支持"
        case .failed: return "暂时无法调光"
        case .reading: return "正在读取指示灯"
        case .dimmed: return "指示灯已熄灭"
        case .normal: return "正常显示"
        }
    }
    var summary: String {
        if busy { return "请在系统窗口确认" }
        switch auth {
        case .needed: return "首次使用需管理员授权"
        case .upgrading: return "重新授权以应用当前版本"
        case .disconnected: return "请检查后台权限或重新连接"
        case .waiting, .busy: return "正在读取线缆状态"
        default: break
        }
        switch reading.state {
        case .absent: return "连接后自动应用当前规则"
        case .unsupported: return "需要固件 3.2.0"
        case .failed: return "点按下方重试，或重新插入线缆"
        default: return syncing ? "正在更新亮度…" : reading.reason.label
        }
    }
    var nextText: String {
        let w = rules.window
        if !w.enabled { return "可设置跨午夜时段" }
        if !w.usable { return "开始和结束时间相同，定时已暂停" }
        let detail = w.crossesMidnight ? "次日 " : ""
        let days =
            w.days == 127 ? "每天" : w.days == 31 ? "工作日" : w.days == 96 ? "周末" : "每周 \(w.days.nonzeroBitCount) 天"
        return "\(days)  \(NightWindow.time(w.start)) – \(detail)\(NightWindow.time(w.end))"
    }
    var focusLabel: String {
        if !rules.followSleep { return "已关闭跟随" }
        if focusActive { return "正在跟随睡眠专注模式" }
        #if MD_SHORTCUT_FOCUS
            return filterSeen ? "已收到快捷指令信号 · 当前未开启" : "通过 Mac 快捷指令联动 · 点设置配对"
        #else
            return filterSeen ? "已收到过睡眠信号 · 当前未开启" : "等待睡眠信号 · 首次需添加过滤条件"
        #endif
    }
    func start() {
        guard !started, !preview else { return }
        started = true
        client.observed = { [weak self] reading in
            guard let self, !self.ending else { return }
            self.auth = .connected
            self.retryCount = 0
            self.retry?.cancel()
            self.syncing = false
            if self.recent.first?.state != reading.state || self.recent.first?.reason != reading.reason
                || self.recent.first?.lidClosed != reading.lidClosed
                || self.recent.first?.firmware != reading.firmware
            {
                self.recent.insert(reading, at: 0)
                if self.recent.count > 12 { self.recent.removeLast() }
            }
            let opened = self.reading.lidClosed && !reading.lidClosed
            self.reading = reading
            self.changedSignal?()
            if opened { self.wake() }
        }
        client.failed = { [weak self] detail in
            guard let self, !self.ending, !self.busy else { return }
            self.auth = .disconnected
            self.syncing = false
            self.message = detail
            self.changedSignal?()
            self.retry?.cancel()
            if self.retryCount < 4 {
                let work = DispatchWorkItem { [weak self] in self?.connect() }
                self.retry = work
                self.retryCount += 1
                DispatchQueue.main.asyncAfter(
                    deadline: .now() + [2.0, 5, 12, 30][self.retryCount - 1], execute: work)
            }
        }
        refreshLogin()
        auth = client.registration()
        pendingStartup = auth == .waiting
        readFocus()
        // Avoid a brief bright flash if the app starts while a Focus is active.
        // Cable control must still work if the system Focus service is busy.
        if pendingStartup {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.finishStartup() }
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
            NSWorkspace.screensDidWakeNotification,
        ] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor in self?.wake() }
                })
        }
        clockObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSSystemTimeZoneDidChange,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.changed() }
        }
    }
    private func finishStartup() {
        guard pendingStartup else { return }
        pendingStartup = false
        send()
    }
    func wake() {
        guard !ending, !preview, !busy else { return }
        readFocus()
        if auth == .disconnected {
            retryCount = 0
            connect()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.readFocus() }
    }
    func readFocus() {
        guard !preview, !ending else { return }
        #if MD_SHORTCUT_FOCUS
            updateExpiration()
            finishStartup()
        #else
            focusGeneration += 1
            let revision = focusGeneration
            Task {
                defer { if revision == focusGeneration { finishStartup() } }
                let active: Bool
                do { active = try await SleepLightFilter.current.dim == true } catch SetFocusFilterIntentError
                    .notFound
                { active = false } catch { return }
                if revision == focusGeneration && active != focusActive { acceptFocus(active) }
            }
        #endif
    }
    #if MD_SHORTCUT_FOCUS
        func copyLink(for event: FocusRelay.Event) {
            guard !preview else { return }
            let pairing = relay ?? FocusRelay()
            let board = NSPasteboard.general
            board.clearContents()
            guard board.setString(pairing.address(for: event), forType: .string) else { return }
            UserDefaults.standard.set(pairing.pairing.uuidString, forKey: FocusRelay.storageKey)
            relay = pairing
            copiedLink = event
        }
        func receiveShortcut(_ url: URL) {
            guard !preview, !ending, let event = relay?.event(for: url) else { return }
            acceptFocus(event == .start)
        }
        func resetRelay() {
            guard !preview else { return }
            relay = nil
            copiedLink = nil
            UserDefaults.standard.removeObject(forKey: FocusRelay.storageKey)
            acceptFocus(false)
            filterSeen = false
            UserDefaults.standard.removeObject(forKey: focusKey + "seen")
        }
        func openShortcuts() {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts") {
                NSWorkspace.shared.openApplication(at: url, configuration: .init())
            }
        }
        private func updateExpiration() {
            expiry?.cancel()
            expiry = nil
            guard focusActive else { return }
            guard relay != nil, let date = FocusRelay.expiresAt(started: lastFocusChange, now: Date()) else {
                acceptFocus(false)
                return
            }
            let item = DispatchWorkItem { [weak self] in self?.updateExpiration() }
            expiry = item
            DispatchQueue.main.asyncAfter(
                wallDeadline: .now() + max(0.05, date.timeIntervalSinceNow), execute: item)
        }
    #endif
    func acceptFocus(_ enabled: Bool) {
        guard !preview, !ending else { return }
        focusGeneration += 1
        defer { finishStartup() }
        if enabled {
            filterSeen = true
            UserDefaults.standard.set(true, forKey: focusKey + "seen")
        }
        if focusActive != enabled {
            focusActive = enabled
            lastFocusChange = Date()
            let d = UserDefaults.standard
            d.set(enabled, forKey: focusKey + "active")
            d.set(lastFocusChange, forKey: focusKey + "changed")
            send()
        }
        #if MD_SHORTCUT_FOCUS
            updateExpiration()
        #endif
    }
    func connect() {
        guard !busy, !preview, !ending else { return }
        retry?.cancel()
        auth = client.registration()
        if auth == .waiting {
            message = nil
            send()
        }
        changedSignal?()
    }
    func recheck() {
        guard !busy, !preview else { return }
        message = nil
        retryCount = 0
        readFocus()
        refreshLogin()
        if auth.ready { send() } else { connect() }
    }
    private func changed() {
        guard !ending else { return }
        rulesTask?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.send() }
        rulesTask = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: item)
        changedSignal?()
    }
    private func send() {
        guard !pendingStartup, !busy, !preview, !ending, auth == .waiting || auth == .connected else { return }
        syncing = true
        client.submit(Inputs(rules: rules, focusActive: focusActive))
    }
    func refreshLogin() {
        guard !preview else { return }
        let status = SMAppService.mainApp.status
        startAtLogin = status == .enabled
        loginPending = status == .requiresApproval
    }
    func setLogin(_ enabled: Bool) {
        guard !preview, !busy else { return }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            message = nil
        } catch { message = "无法更改登录项。" + error.localizedDescription }
        refreshLogin()
        if loginPending { SMAppService.openSystemSettingsLoginItems() }
    }
    func authorize(removing: Bool = false) {
        guard !busy, !preview, !ending else { return }
        if !removing {
            let app = Bundle.main.bundleURL
            let readOnly = (try? app.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true
            if readOnly || app.path.contains("/AppTranslocation/") {
                message = "请先将眠灯拖到“应用程序”，退出后从那里打开，再启用指示灯控制。"
                return
            }
        }
        busy = true
        retry?.cancel()
        message = nil
        let run = { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                do {
                    try await self.client.authorize(removing: removing)
                    if removing && self.startAtLogin { try? await SMAppService.mainApp.unregister() }
                    self.busy = false
                    self.refreshLogin()
                    self.retryCount = 0
                    self.connect()
                } catch {
                    self.busy = false
                    self.connect()
                    self.message = error.localizedDescription
                }
            }
        }
        client.shutDown(run)
    }
    func stop(_ done: @escaping () -> Void) {
        ending = true
        retry?.cancel()
        rulesTask?.cancel()
        client.shutDown(done)
    }
    func openFocusSettings() {
        let options = [
            "x-apple.systempreferences:com.apple.Focus-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.notifications?Focus",
        ]
        for path in options {
            if let url = URL(string: path), NSWorkspace.shared.open(url) { return }
        }
    }
    func removePrompt() {
        let alert = NSAlert()
        alert.messageText = "移除眠灯的控灯组件？"
        alert.informativeText = "将恢复指示灯正常亮度，移除后台组件并关闭登录时启动。你的时段设置会保留。"
        alert.addButton(withTitle: "移除")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn { authorize(removing: true) }
    }
}
