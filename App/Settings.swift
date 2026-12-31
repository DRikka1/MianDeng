import AppKit
import SwiftUI

extension ControlPanel {
    var accent: Color { Ink.accent }
    var guide: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 9) {
                Image(systemName: "bed.double.fill").font(.system(size: 20)).foregroundStyle(accent)
                Text(t("guide.title")).font(.system(size: 18, weight: .semibold))
            }
            if !model.canAutomateFocus {
                Text(t("guide.legacy"))
                    .font(.system(size: 13)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                step(1, t("guide.lidFirst"), t("guide.lidFirstBody"))
                step(2, t("guide.bedtime"), t("guide.bedtimeBody"))
            } else {
                step(1, t("guide.share"), t("guide.shareBody"))
                #if MD_SHORTCUT_FOCUS
                    step(
                        2, t("guide.shortcuts"),
                        t("guide.shortcutsBody"))
                    HStack(spacing: 10) {
                        Button(model.copiedLink == .start ? t("guide.copiedOn") : t("guide.copyOn")) {
                            model.copyLink(for: .start)
                        }
                        Button(model.copiedLink == .end ? t("guide.copiedOff") : t("guide.copyOff")) {
                            model.copyLink(for: .end)
                        }
                        Spacer()
                        if model.relay != nil {
                            Button(t("guide.reset")) { model.resetRelay() }
                                .buttonStyle(.link).help(t("guide.resetHint"))
                        }
                    }.padding(.leading, 31)
                    Text(t("guide.privacy"))
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(
                            horizontal: false, vertical: true
                        )
                        .padding(.leading, 31)
                #else
                    step(2, t("guide.native"), t("guide.nativeBody"))
                #endif
                step(3, t("guide.keep"), t("guide.keepBody"))
            }
            Text(t("guide.sleep"))
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(t("done")) {
                    model.guidance = false
                    model.recheck()
                }.keyboardShortcut(.cancelAction)
                #if MD_SHORTCUT_FOCUS
                    if model.canAutomateFocus {
                        Button(t("guide.openShortcuts")) { model.openShortcuts() }
                            .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    }
                #else
                    Button(t("guide.openFocus")) { model.openFocusSettings() }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                #endif
            }
        }.padding(24).frame(width: 424)
    }
    private func step(_ n: Int, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.system(size: 12, weight: .semibold)).foregroundStyle(accent)
                .frame(width: 21, height: 21).background(accent.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(body).font(.system(size: 12)).lineSpacing(2).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
            }
        }
    }
    var details: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(
                    width: 52, height: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("app.name") + "  " + AppVersion.label).font(.system(size: 18, weight: .semibold))
                    Text(t("app.tagline")).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                languageMenu.foregroundStyle(Ink.soft)
            }
            Text(t("about.helper"))
                .font(.system(size: 12)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            Divider()
            if model.auth.ready {
                if !model.reading.port.isEmpty {
                    HStack {
                        Text(t("about.port")).foregroundStyle(.secondary)
                        Spacer()
                        Text(model.reading.port).textSelection(.enabled)
                    }
                }
                if !model.reading.diagnostic.isEmpty {
                    HStack {
                        Text(t("about.code")).foregroundStyle(.secondary)
                        Spacer()
                        Text(model.reading.diagnostic).monospaced().textSelection(.enabled)
                    }
                }
                HStack {
                    Text(t("about.output")).foregroundStyle(.secondary)
                    Spacer()
                    if let p = model.reading.pwm0, let q = model.reading.pwm3 {
                        Text("PWM  \(p) / \(q)").monospacedDigit().textSelection(.enabled)
                    } else {
                        Text(model.status)
                    }
                }
                if let when = model.lastFocusChange {
                    HStack {
                        Text(t("about.focus")).foregroundStyle(.secondary)
                        Spacer()
                        Text(when, style: .time)
                    }
                }
                if !model.recent.isEmpty {
                    Text(t("about.recent")).font(.headline)
                    ForEach(0..<min(4, model.recent.count), id: \.self) { index in
                        let event = model.recent[index]
                        HStack {
                            Text(event.timestamp.formatted(.dateTime.locale(t.locale).hour().minute().second()))
                                .monospacedDigit()
                            Text(t("event." + (event.lidClosed ? "lid" : event.event))).foregroundStyle(
                                .secondary)
                            Spacer()
                            Text(
                                event.state == .absent
                                    ? t("about.absent")
                                    : (event.state == .failed || event.state == .unsupported
                                        || event.state == .portIssue
                                        ? t("about.failed") : t.reason(event.reason)))
                        }.font(.system(size: 11))
                    }
                }
            }
            if let error = warning {
                Text(error).textSelection(.enabled).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.auth.ready {
                HStack {
                    Button {
                        let report = Diagnostics.report(model.reading, strings: t)
                        let board = NSPasteboard.general
                        board.clearContents()
                        model.copiedDiagnostics = board.setString(report, forType: .string)
                    } label: {
                        Text(model.copiedDiagnostics ? t("about.copied") : t("about.copy"))
                    }.buttonStyle(.link)
                    Spacer()
                    Text(t("about.privacy"))
                        .foregroundStyle(.secondary).font(.system(size: 11))
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.trailing)
                }
            }
            HStack {
                Button(t("about.license")) {
                    if let url = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") {
                        NSWorkspace.shared.open(url)
                    }
                }
                if model.auth.installed {
                    Menu(t("about.manage")) {
                        Button(t("about.reinstall")) {
                            model.showingAbout = false
                            model.authorize()
                        }
                        Button(t("about.remove"), role: .destructive) {
                            model.showingAbout = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.removePrompt() }
                        }
                    }.fixedSize()
                }
                Spacer()
                Button(t("done")) { model.showingAbout = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(23).frame(width: 424)
            .onDisappear { model.copiedDiagnostics = false }
    }
}
