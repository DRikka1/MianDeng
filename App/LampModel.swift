import AppIntents
import AppKit
import Combine
import ServiceManagement

@MainActor final class LampModel: ObservableObject {
    static let shared = LampModel()
    @Published var language: InterfaceLanguage {
        didSet {
            guard language != oldValue else { return }
            if !preview { language.save() }
            strings = AppStrings(language)
            if copiedDiagnostics { copiedDiagnostics = false }
            changedSignal?()
        }
    }
    private(set) var strings: AppStrings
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
    @Published var message: ClientFailure?
    @Published var guidance = false
    @Published var showingAbout = false
    @Published var copiedDiagnostics = false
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
            preview = true
        #else
            preview = false
        #endif
        let defaults = UserDefaults.standard
        #if MD_PREVIEW
            let initial: InterfaceLanguage = CommandLine.arguments.contains("--english") ? .english : .chinese
        #else
            let initial = InterfaceLanguage.load(from: defaults)
        #endif
        language = initial
        strings = AppStrings(initial)
        if !preview, let raw = defaults.data(forKey: "rules.v1"),
            let v = try? JSONDecoder().decode(Rules.self, from: raw), v.window.valid
        {
            rules = v
        } else {
            rules = Rules()
        }
        if !preview {
            filterSeen = defaults.bool(forKey: focusKey + "seen")
            lastFocusChange = defaults.object(forKey: focusKey + "changed") as? Date
            focusActive = defaults.bool(forKey: focusKey + "active")
        }
        #if MD_PREVIEW
            if preview {
                let args = CommandLine.arguments
                auth = args.contains("--first-run") ? .needed : .simulation
                filterSeen = !args.contains("--first-run")
                startAtLogin = false
                focusActive = filterSeen && !args.contains("--illuminated") && !args.contains("--legacy")
                var r = rules
                r.window.enabled = !args.contains("--compact")
                rules = r
                previewState()
                #if MD_SHORTCUT_FOCUS
                    relay = args.contains("--paired") ? FocusRelay() : nil
                #endif
                if args.contains("--details") {
                    lastFocusChange = Date()
                    recent = [
                        Reading(state: .dimmed, reason: .both, event: "schedule"),
                        Reading(state: .normal, reason: .ordinary, event: "openCheck"),
                        Reading(state: .dimmed, reason: .syncOnOpen, event: "open"),
                        Reading(state: .dimmed, reason: .beforeSleep, lidClosed: true, event: "lid"),
                    ]
                }
            }
        #endif
    }
    var needsApproval: Bool { auth == .needed || auth == .upgrading || auth == .disconnected }
    var canAutomateFocus: Bool {
        #if MD_SHORTCUT_FOCUS
            #if MD_PREVIEW
                if preview && CommandLine.arguments.contains("--legacy") { return false }
            #endif
            return ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 || relay != nil
        #else
            return true
        #endif
    }
    var mark: EmblemState {
        if auth == .disconnected { return .problem }
        if needsApproval || busy { return .unpaired }
        guard auth.ready else { return .idle }
        switch reading.state {
        case .portIssue, .unsupported, .failed: return .problem
        case .dimmed: return .dimmed
        case .normal:
            if reading.selector == 1 { return .amber }
            return reading.selector == 2 ? .green : .idle
        default: return .idle
        }
    }
    #if MD_PREVIEW
        private func previewState() {
            let args = CommandLine.arguments
            let lit = rules.mode == .normal || (rules.mode == .automatic && !(focusActive && rules.followSleep))
            let legacy = args.contains("--legacy")
            reading = Reading(
                state: lit ? .normal : .dimmed,
                reason: rules.mode == .dark
                    ? .manualDim : rules.mode == .normal ? .manualNormal : lit ? .ordinary : .focus,
                firmware: "3.2.0",
                port: legacy ? "AppleTCControllerType11" : "AppleHPMInterfaceType11",
                selector: args.contains("--amber") ? 1 : 2, pwm0: lit ? 6726 : 0, pwm3: lit ? 7495 : 0,
                event: "preview")
            if args.contains("--absent") {
                reading = Reading(state: .absent, port: "AppleTCControllerType11")
            } else if args.contains("--port-error") {
                reading = Reading(
                    state: .portIssue, port: "AppleTCControllerType11",
                    diagnostic: "P03")
            }
        }
    #endif
    var status: String {
        let t = strings
        if busy { return t("status.busy") }
        switch auth {
        case .needed: return t("status.needed")
        case .upgrading: return t("status.upgrading")
        case .disconnected: return t("status.disconnected")
        case .waiting, .busy: return t("status.waiting")
        default: break
        }
        if reading.state == .unsupported && reading.diagnostic == "F02" { return t("status.malformed") }
        if reading.state == .normal && reading.selector == 0 { return t("status.managed") }
        return t("status." + reading.state.rawValue)
    }
    var summary: String {
        let t = strings
        if busy { return t("summary.busy") }
        switch auth {
        case .needed: return t("summary.needed")
        case .upgrading: return t("summary.upgrading")
        case .disconnected: return t("summary.disconnected")
        case .waiting, .busy: return t("summary.waiting")
        default: break
        }
        switch reading.state {
        case .absent: return t("summary.absent")
        case .portIssue: return t("summary.portIssue")
        case .unsupported: return t(reading.diagnostic == "F02" ? "summary.malformed" : "summary.unsupported")
        case .failed: return t(reading.diagnostic.hasPrefix("H") ? "summary.interface" : "summary.failed")
        default: return syncing ? t("summary.syncing") : t.reason(reading.reason)
        }
    }
    var nextText: String { strings.schedule(rules.window) }
    var focusLabel: String {
        if !canAutomateFocus { return strings("focus.legacy") }
        if !rules.followSleep { return strings("focus.off") }
        if focusActive { return strings("focus.on") }
        if filterSeen { return strings("focus.wait") }
        #if MD_SHORTCUT_FOCUS
            return strings("focus.shortcuts")
        #else
            return strings("focus.native")
        #endif
    }
    func start() {
        guard !started, !preview else { return }
        started = true
        client.observed = { [weak self] reading in
            guard let self, !self.ending else { return }
            let connected = self.auth == .connected
            if !connected { self.auth = .connected }
            self.retryCount = 0
            self.retry?.cancel()
            if self.syncing { self.syncing = false }
            if connected && self.reading.hasSameOutput(as: reading) { return }
            if self.copiedDiagnostics { self.copiedDiagnostics = false }
            if self.recent.first?.state != reading.state || self.recent.first?.reason != reading.reason
                || self.recent.first?.lidClosed != reading.lidClosed
                || self.recent.first?.firmware != reading.firmware
                || self.recent.first?.diagnostic != reading.diagnostic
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
        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.objectWillChange.send()
                    self.strings = AppStrings(self.language)
                    self.changedSignal?()
                }
            })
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
        #if MD_PREVIEW
            if preview {
                previewState()
                return
            }
        #endif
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
        var applied = rules
        if !canAutomateFocus { applied.followSleep = false }
        client.submit(Inputs(rules: applied, focusActive: focusActive))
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
        } catch { message = ClientFailure("login", (error as NSError).code) }
        refreshLogin()
        if loginPending { SMAppService.openSystemSettingsLoginItems() }
    }
    func authorize(removing: Bool = false) {
        guard !busy, !preview, !ending else { return }
        if !removing {
            let app = Bundle.main.bundleURL
            let readOnly = (try? app.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true
            if readOnly || app.path.contains("/AppTranslocation/") {
                message = ClientFailure("location")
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
                    try await self.client.authorize(removing: removing, strings: self.strings)
                    if removing && self.startAtLogin { try? await SMAppService.mainApp.unregister() }
                    self.busy = false
                    self.refreshLogin()
                    self.retryCount = 0
                    self.connect()
                } catch {
                    self.busy = false
                    self.connect()
                    self.message = (error as? ClientFailure) ?? ClientFailure("install")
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
        alert.messageText = strings("about.removeTitle")
        alert.informativeText = strings("about.removeBody")
        alert.addButton(withTitle: strings("about.removeConfirm"))
        alert.addButton(withTitle: strings("cancel"))
        if alert.runModal() == .alertFirstButtonReturn { authorize(removing: true) }
    }
}
