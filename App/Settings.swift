import AppKit
import SwiftUI

extension ControlPanel {
    var accent: Color { Ink.accent }
    var guide: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 9) {
                Image(systemName: "bed.double.fill").font(.system(size: 20)).foregroundStyle(accent)
                Text("跟随 iPhone 的睡眠模式").font(.system(size: 18, weight: .semibold))
            }
            if !model.canAutomateFocus {
                Text("此公开版需要 macOS 26 或更高版本才能自动接收睡眠专注。当前系统可以独立使用合盖熄灯和定时熄灯。")
                    .font(.system(size: 13)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                step(1, "习惯先合盖", "开启“合盖熄灯”，让线缆在 Mac 休眠前记住亮度。")
                step(2, "习惯固定时间入睡", "开启“定时熄灯”，选择熄灯、恢复时间和生效的星期。")
            } else {
                step(1, "开启“在设备之间共享”", "在 Mac 和 iPhone 上使用同一 Apple 账户，在两台设备的“专注模式”设置中开启共享。")
                #if MD_SHORTCUT_FOCUS
                    step(
                        2, "在 Mac 上配置两个快捷指令",
                        "在“快捷指令”中，为“睡眠”专注模式的开启和关闭各建一个自动化。操作选“打开 URL”，分别粘贴下方链接，选择立即运行。")
                    HStack(spacing: 10) {
                        Button(model.copiedLink == .start ? "已复制开启链接" : "复制开启链接") {
                            model.copyLink(for: .start)
                        }
                        Button(model.copiedLink == .end ? "已复制关闭链接" : "复制关闭链接") {
                            model.copyLink(for: .end)
                        }
                        Spacer()
                        if model.relay != nil {
                            Button("重置链接") { model.resetRelay() }
                                .buttonStyle(.link).help("旧链接将立即失效，同时结束当前快捷指令联动")
                        }
                    }.padding(.leading, 31)
                    Text("链接在本机生成，请勿分享。若漏发关闭信号，18 小时后自动结束本次联动。")
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(
                            horizontal: false, vertical: true
                        )
                        .padding(.leading, 31)
                #else
                    step(2, "在这台 Mac 上添加过滤条件", "进入“专注模式 → 睡眠 → 添加过滤条件”，选择“眠灯”，打开“熄灭指示灯”并点“添加”。")
                #endif
                step(3, "保留“合盖熄灯”", "先合盖时立即熄灯。开盖后会留出 6 秒等待手机同步。如果睡眠专注或定时已生效，指示灯会继续熄灭。")
            }
            Text("如果在 Mac 已休眠时改变专注模式或到达定时边界，眠灯会在系统下次允许执行时更新，不会主动唤醒电脑。")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("完成") {
                    model.guidance = false
                    model.recheck()
                }.keyboardShortcut(.cancelAction)
                #if MD_SHORTCUT_FOCUS
                    if model.canAutomateFocus {
                        Button("打开快捷指令") { model.openShortcuts() }
                            .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    }
                #else
                    Button("打开专注模式设置") { model.openFocusSettings() }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                #endif
            }
        }.padding(24).frame(width: 420)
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
                    Text("眠灯  " + AppVersion.label).font(.system(size: 18, weight: .semibold))
                    Text("MagSafe 3 指示灯控制").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Text("首次使用需要管理员授权。控灯组件仅调整线缆的绿色和橙色亮度，不会改变充电上限或阻止休眠。支持线缆固件 3.2.0。")
                .font(.system(size: 12)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            Divider()
            if model.auth.ready {
                if !model.reading.port.isEmpty {
                    HStack {
                        Text("端口").foregroundStyle(.secondary)
                        Spacer()
                        Text(model.reading.port).textSelection(.enabled)
                    }
                }
                if !model.reading.diagnostic.isEmpty {
                    HStack {
                        Text("诊断代码").foregroundStyle(.secondary)
                        Spacer()
                        Text(model.reading.diagnostic).monospaced().textSelection(.enabled)
                    }
                }
                HStack {
                    Text("线缆输出").foregroundStyle(.secondary)
                    Spacer()
                    if let p = model.reading.pwm0, let q = model.reading.pwm3 {
                        Text("PWM  \(p) / \(q)").monospacedDigit().textSelection(.enabled)
                    } else {
                        Text(model.status)
                    }
                }
                if let when = model.lastFocusChange {
                    HStack {
                        Text("最近专注切换").foregroundStyle(.secondary)
                        Spacer()
                        Text(when, style: .time)
                    }
                }
                if !model.recent.isEmpty {
                    Text("最近状态 · 仅本次运行").font(.headline)
                    ForEach(0..<min(4, model.recent.count), id: \.self) { index in
                        let event = model.recent[index]
                        HStack {
                            Text(event.timestamp.formatted(.dateTime.hour().minute().second()))
                                .monospacedDigit()
                            Text(event.lidClosed ? "合盖" : event.event).foregroundStyle(.secondary)
                            Spacer()
                            Text(
                                event.state == .absent
                                    ? "线缆未接入"
                                    : (event.state == .failed || event.state == .unsupported
                                        || event.state == .portIssue
                                        ? "调光未完成" : event.reason.label))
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
                        let report = Diagnostics.report(model.reading)
                        let board = NSPasteboard.general
                        board.clearContents()
                        model.copiedDiagnostics = board.setString(report, forType: .string)
                    } label: {
                        Text(model.copiedDiagnostics ? "已复制诊断信息" : "复制诊断信息")
                    }.buttonStyle(.link)
                    Spacer()
                    Text("不含序列号、专注状态或配对链接")
                        .foregroundStyle(.secondary).font(.system(size: 11))
                }
            }
            HStack {
                Button("开源许可") {
                    if let url = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") {
                        NSWorkspace.shared.open(url)
                    }
                }
                if model.auth.installed {
                    Menu("管理组件") {
                        Button("重新安装…") {
                            model.showingAbout = false
                            model.authorize()
                        }
                        Button("移除组件…", role: .destructive) {
                            model.showingAbout = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.removePrompt() }
                        }
                    }.fixedSize()
                }
                Spacer()
                Button("完成") { model.showingAbout = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(23).frame(width: 420)
            .onDisappear { model.copiedDiagnostics = false }
    }
}
