import AppKit
import Carbon
import Combine
import SwiftUI

@main struct MianDengApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    var body: some Scene {
        Settings { EmptyView() }.commands {
            CommandGroup(replacing: .appSettings) {
                Button("打开眠灯") { delegate.present() }.keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem?
    private var window: NSWindow?
    private var content: NSHostingView<ControlPanel>?
    private var cancellable: AnyCancellable?
    private let model = LampModel.shared
    private var quitting = false
    private var oldHeight: CGFloat = 0
    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        #if MD_PREVIEW
            if model.preview {
                renderTest()
                return
            }
        #endif
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item = status
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        model.changedSignal = { [weak self] in self?.refreshIcon() }
        model.showWindow = { [weak self] in self?.present() }
        model.quit = { NSApp.terminate(nil) }
        model.start()
        refreshIcon()
        let launchedAtLogin =
            NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
            == OSType(keyAELaunchedAsLogInItem)
        if CommandLine.arguments.contains("--show")
            || (!launchedAtLogin && !CommandLine.arguments.contains("--background") && model.needsApproval)
        {
            present()
        }
    }
    func refreshIcon() {
        let symbol =
            NSImage(systemSymbolName: model.icon, accessibilityDescription: "眠灯")
            ?? NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "眠灯")
        symbol?.isTemplate = true
        item?.button?.image = symbol
        item?.button?.toolTip = "眠灯 · " + model.status
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func row(_ name: String, action: Selector?, key: String = "") -> NSMenuItem {
            let i = NSMenuItem(title: name, action: action, keyEquivalent: key)
            i.target = self
            if action == nil { i.isEnabled = false }
            menu.addItem(i)
            return i
        }
        _ = row("眠灯 · " + model.status, action: nil)
        _ = row("打开眠灯…", action: #selector(present), key: ",")
        menu.addItem(.separator())
        for (i, mode) in LightMode.allCases.enumerated() {
            let value = row(mode.label, action: #selector(modeSelected(_:)))
            value.tag = i
            value.state = (mode == model.rules.mode ? .on : .off)
        }
        menu.addItem(.separator())
        _ = row("睡眠专注模式设置…", action: #selector(openGuide))
        _ = row("恢复亮度并退出", action: #selector(terminate), key: "q")
    }
    @objc func modeSelected(_ item: NSMenuItem) {
        guard !model.busy, LightMode.allCases.indices.contains(item.tag) else { return }
        model.rules.mode = LightMode.allCases[item.tag]
        if model.needsApproval { present() }
    }
    @objc func openGuide() {
        present()
        model.guidance = true
    }
    @objc func terminate() { if !model.busy { NSApp.terminate(nil) } }
    @objc func present() {
        if window == nil {
            let panel = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 510),
                styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            panel.title = "眠灯"
            panel.isReleasedWhenClosed = false
            panel.titlebarAppearsTransparent = true
            panel.isMovableByWindowBackground = true
            panel.backgroundColor = NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(white: 0.115, alpha: 1)
                    : NSColor(srgbRed: 0.955, green: 0.958, blue: 0.975, alpha: 1)
            }
            let view = NSHostingView(rootView: ControlPanel(model: model))
            view.sizingOptions = [.intrinsicContentSize]
            panel.contentView = view
            window = panel
            content = view
            resize(animated: false)
            panel.center()
            cancellable = model.objectWillChange
                .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
                .sink { [weak self] in self?.resize(animated: true) }
        }
        if let window, window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        model.refreshLogin()
        model.readFocus()
    }
    private func resize(animated: Bool) {
        guard let view = content, let panel = window else { return }
        let fit = ceil(view.fittingSize.height)
        guard fit > 150, abs(oldHeight - fit) > 0.5 else { return }
        oldHeight = fit
        var frame = panel.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 460, height: fit))
        frame.origin = NSPoint(x: panel.frame.minX, y: panel.frame.maxY - frame.height)
        if let usable = panel.screen?.visibleFrame, frame.minY < usable.minY { frame.origin.y = usable.minY }
        panel.setFrame(
            frame, display: true,
            animate: animated && panel.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        present()
        return true
    }
    #if MD_SHORTCUT_FOCUS
        func application(_ application: NSApplication, open urls: [URL]) {
            guard urls.count == 1, let url = urls.first else { return }
            model.receiveShortcut(url)
        }
    #endif
    func applicationDidBecomeActive(_ note: Notification) {
        if !model.preview {
            model.refreshLogin()
            model.readFocus()
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.preview { return .terminateNow }
        guard !quitting else { return .terminateLater }
        quitting = true
        DispatchQueue.main.async { [weak self] in
            self?.model.stop { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        return .terminateLater
    }

    #if MD_PREVIEW
        // Offscreen review uses a mock model, with no helper connection or device writes.
        private func renderTest() {
            let dark = CommandLine.arguments.contains("--night")
            let destination = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent(dark ? "panel-night.png" : "panel.png")
            let panel = NSWindow(
                contentRect: NSRect(x: -1800, y: 50, width: 460, height: 610), styleMask: [.borderless],
                backing: .buffered, defer: false)
            panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let view = NSHostingView(rootView: ControlPanel(model: model))
            panel.contentView = view
            self.content = view
            self.window = panel
            let fit = view.fittingSize
            panel.setContentSize(fit)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                view.layoutSubtreeIfNeeded()
                let bounds = view.bounds
                guard let bitmap = view.bitmapImageRepForCachingDisplay(in: bounds) else { exit(2) }
                view.cacheDisplay(in: bounds, to: bitmap)
                guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(3) }
                do { try png.write(to: destination) } catch {
                    print(error)
                    exit(4)
                }
                print(destination.path, fit)
                exit(0)
            }
        }
    #endif
}
