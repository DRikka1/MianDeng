import AppKit
import Carbon
import Combine
import SwiftUI

@main struct MianDengApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @ObservedObject private var model = LampModel.shared
    var body: some Scene {
        Settings { EmptyView() }.commands {
            CommandGroup(replacing: .appSettings) {
                Button(model.strings("app.open")) { delegate.present() }.keyboardShortcut(
                    ",", modifiers: .command)
            }
        }
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var item: NSStatusItem?
    private var window: NSWindow?
    private var content: NSHostingView<ControlPanel>?
    private var cancellable: AnyCancellable?
    private let model = LampModel.shared
    private var t: AppStrings { model.strings }
    private var quitting = false
    private var oldHeight: CGFloat = 0
    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        #if MD_PREVIEW
            if model.preview {
                model.changedSignal = { [weak self] in self?.refreshIcon() }
                if CommandLine.arguments.contains("--test-transitions") {
                    testTransitions(model)
                } else if CommandLine.arguments.contains("--preview-ui") {
                    model.quit = { NSApp.terminate(nil) }
                    present()
                } else {
                    renderTest(model)
                }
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
        let symbol = MenuMark.image(model.mark)
        let appName = t("app.name")
        if window?.title != appName { window?.title = appName }
        symbol.accessibilityDescription = model.mark == .problem ? t("app.warning") : appName
        if item?.button?.image !== symbol { item?.button?.image = symbol }
        item?.button?.toolTip = t("app.name") + " · " + model.status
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
        _ = row(t("app.name") + " · " + model.status, action: nil)
        _ = row(t("app.open") + "…", action: #selector(present), key: ",")
        menu.addItem(.separator())
        for (i, mode) in LightMode.allCases.enumerated() {
            let value = row(t.mode(mode), action: #selector(modeSelected(_:)))
            value.tag = i
            value.state = (mode == model.rules.mode ? .on : .off)
        }
        menu.addItem(.separator())
        _ = row(t("app.focus"), action: #selector(openGuide))
        let languages = NSMenu(title: t("language.menu"))
        for language in InterfaceLanguage.allCases {
            let option = NSMenuItem(
                title: t.title(language), action: #selector(languageSelected(_:)), keyEquivalent: "")
            option.target = self
            option.representedObject = language.rawValue
            option.state = model.language == language ? .on : .off
            languages.addItem(option)
        }
        let languageItem = NSMenuItem(title: languages.title, action: nil, keyEquivalent: "")
        languageItem.submenu = languages
        menu.addItem(languageItem)
        _ = row(t("app.quitRestore"), action: #selector(terminate), key: "q")
    }
    @objc func languageSelected(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let value = InterfaceLanguage(rawValue: raw) else {
            return
        }
        model.language = value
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
                contentRect: NSRect(x: 0, y: 0, width: ControlPanel.width, height: 510),
                styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            panel.title = t("app.name")
            panel.isReleasedWhenClosed = false
            panel.titlebarAppearsTransparent = true
            panel.isMovableByWindowBackground = true
            panel.backgroundColor = NSColor(Ink.background)
            panel.delegate = self
            let view = NSHostingView(rootView: ControlPanel(model: model))
            // The host reports ideal height, but only our window animator is
            // allowed to resize the panel. Keep the top edge pinned throughout.
            let container = NSView(frame: panel.contentLayoutRect)
            view.sizingOptions = [.intrinsicContentSize]
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
            panel.contentView = container
            window = panel
            content = view
            resize(animated: false)
            panel.center()
            cancellable = model.objectWillChange
                .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
                .sink { [weak self] in self?.resize(animated: true) }
        }
        if let window, window.isMiniaturized { window.deminiaturize(nil) }
        #if MD_PREVIEW
            if CommandLine.arguments.contains("--test-transitions") {
                window?.alphaValue = 0
                window?.ignoresMouseEvents = true
                window?.orderBack(nil)
                return
            }
        #endif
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
        var frame = panel.frameRect(forContentRect: NSRect(x: 0, y: 0, width: ControlPanel.width, height: fit))
        frame.origin = NSPoint(x: panel.frame.minX, y: panel.frame.maxY - frame.height)
        if let usable = panel.screen?.visibleFrame, frame.minY < usable.minY { frame.origin.y = usable.minY }
        if animated && panel.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        cancellable = nil
        content = nil
        window = nil
        oldHeight = 0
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
        var reviewPanel: NSWindow? { window }
        var reviewHost: NSHostingView<ControlPanel>? { content }
    #endif
}
