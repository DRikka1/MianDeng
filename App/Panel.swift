import AppKit
import ServiceManagement
import SwiftUI

private let ink = Color(red: 0.33, green: 0.36, blue: 0.80)
private enum Artwork {
    static let variants: [String: NSImage] = {
        var assets = [String: NSImage]()
        for name in ["SkyDark", "SkyGreen", "SkyAmber"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "png"),
                let img = NSImage(contentsOf: url)
            {
                img.size = NSSize(width: 420, height: 146)
                assets[name] = img
            }
        }
        return assets
    }()
}

struct ControlPanel: View {
    @ObservedObject var model: LampModel
    @Environment(\.colorScheme) private var scheme
    private var pale: Bool { scheme == .light }
    private var accent: Color { pale ? ink : Color(red: 0.60, green: 0.63, blue: 1) }
    private var card: Color { pale ? .white : Color(white: 0.172) }
    private var auto: Bool { model.rules.mode == .automatic }
    private var imageName: String {
        guard model.auth.ready, model.reading.state == .normal else { return "SkyDark" }
        if model.reading.selector == 1 { return "SkyAmber" }
        return model.reading.selector == 2 ? "SkyGreen" : "SkyDark"
    }
    var body: some View {
        VStack(spacing: 0) {
            hero
            modeRow.padding(.top, 12)
            HStack {
                Text("自动规则").font(.system(size: 13, weight: .semibold))
                Spacer()
                if !auto {
                    Button("切回自动") { model.rules.mode = .automatic }.buttonStyle(.link)
                } else {
                    Text("任一条件满足即熄灯").foregroundStyle(.secondary)
                }
            }.font(.system(size: 11)).padding(.horizontal, 3).padding(.top, 17).padding(.bottom, 8)
            VStack(spacing: 0) {
                preference(
                    icon: "bed.double.fill", color: Color(red: 0.44, green: 0.34, blue: 0.83),
                    title: "跟随睡眠专注模式", subtitle: model.focusLabel,
                    toggle: $model.rules.followSleep, showInfo: true)
                Divider().padding(.leading, 53)
                preference(
                    icon: "macbook", color: Color(red: 0.19, green: 0.46, blue: 0.77),
                    title: "合盖时提前熄灯", subtitle: "先合盖再开睡眠也能熄灯，白天合盖同样生效。",
                    toggle: $model.rules.prepareOnClose, showInfo: false)
                Divider().padding(.leading, 53)
                preference(
                    icon: "clock.fill", color: Color(red: 0.87, green: 0.51, blue: 0.17),
                    title: "定时熄灯", subtitle: model.nextText, toggle: $model.rules.window.enabled,
                    showInfo: false)
                if model.rules.window.enabled {
                    schedule.padding(.top, 2).padding(.bottom, 15).padding(.horizontal, 16)
                }
            }
            .background(card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(
                    .primary.opacity(0.085), lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(pale ? 0.025 : 0), radius: 3, y: 1)
            .opacity(auto ? 1 : 0.60)
            .disabled(!auto || model.busy)
            .animation(.easeInOut(duration: 0.16), value: model.rules.window.enabled)
            if let error = warning {
                HStack(alignment: .center, spacing: 7) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                    Text(error).font(.system(size: 11)).lineLimit(2).help(error).fixedSize(
                        horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("查看") { model.showingAbout = true }.font(.system(size: 11)).buttonStyle(.link)
                }.padding(.horizontal, 4).padding(.top, 10)
            }
            HStack(spacing: 12) {
                Toggle("登录时启动", isOn: Binding(get: { model.startAtLogin }, set: model.setLogin))
                    .toggleStyle(.checkbox).font(.system(size: 12))
                Spacer()
                if model.loginPending {
                    Button("允许登录项") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(.link).font(
                        .system(size: 11))
                }
                Button {
                    model.recheck()
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 21, height: 23)
                }.help("刷新指示灯状态").accessibilityLabel("刷新指示灯状态").disabled(model.busy)
                Button {
                    model.showingAbout = true
                } label: {
                    Image(systemName: "info.circle").frame(width: 21, height: 23)
                }.help("状态与设置").accessibilityLabel("状态与设置")
                Divider().frame(height: 13)
                Button("退出") { model.quit?() }.help("恢复指示灯并退出眠灯").font(.system(size: 12))
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .padding(.top, 14).padding(.horizontal, 4)
            .disabled(model.busy)
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 15)
        .frame(width: 460).fixedSize(horizontal: false, vertical: true)
        .background(pale ? Color(red: 0.955, green: 0.958, blue: 0.975) : Color(white: 0.115))
        .tint(accent)
        .sheet(isPresented: $model.guidance) { guide }
        .sheet(isPresented: $model.showingAbout) { details }
    }
    private var warning: String? {
        if let message = model.message { return message }
        if !model.reading.detail.isEmpty && model.auth.ready { return model.reading.detail }
        return nil
    }
    private var hero: some View {
        ZStack(alignment: .leading) {
            Canvas { context, size in
                if let art = Artwork.variants[imageName] {
                    context.draw(Image(nsImage: art), in: CGRect(origin: .zero, size: size))
                }
            }.frame(width: 420, height: 146)
                .background(Color(red: 0.13, green: 0.17, blue: 0.33)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                if !model.needsApproval && !model.busy {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill").accessibilityHidden(true)
                        Text("MagSafe 3")
                        if !model.reading.firmware.isEmpty {
                            Text("·  固件 " + model.reading.firmware)
                        }
                    }.font(.system(size: 11.5, weight: .medium)).foregroundColor(Color(white: 0.87))
                        .padding(.bottom, 11)
                }
                Text(model.status).font(.system(size: 24, weight: .semibold)).foregroundStyle(.white).lineLimit(
                    1)
                Text(model.summary).foregroundColor(Color(red: 0.83, green: 0.86, blue: 0.99))
                    .font(.system(size: 12)).padding(.top, 6).lineLimit(1).minimumScaleFactor(0.9)
                if model.needsApproval || model.busy {
                    HStack(spacing: 10) {
                        Button {
                            if model.auth == .disconnected { model.recheck() } else { model.authorize() }
                        } label: {
                            HStack(spacing: 5) {
                                if model.busy {
                                    ProgressView().scaleEffect(0.58).frame(width: 12, height: 12)
                                } else {
                                    Image(
                                        systemName: model.auth == .disconnected
                                            ? "arrow.clockwise" : "lock.open.fill"
                                    ).font(.system(size: 10))
                                }
                                Text(model.busy ? "授权中…" : (model.auth == .disconnected ? "重新连接" : "授权并启用"))
                                    .font(.system(size: 12, weight: .semibold))
                            }.foregroundColor(Color(red: 0.13, green: 0.17, blue: 0.33))
                                .padding(.horizontal, 14).frame(height: 29)
                                .background(Color(red: 0.96, green: 0.95, blue: 1), in: Capsule())
                        }.buttonStyle(.plain).disabled(model.busy)
                        Button("了解详情") { model.showingAbout = true }
                            .buttonStyle(.plain).foregroundStyle(.white.opacity(0.86)).font(.system(size: 11))
                    }.padding(.top, 13)
                }
            }.padding(.leading, 21).frame(maxWidth: 265, alignment: .leading)
        }.frame(width: 420, height: 146, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityElement(children: .contain)
    }
    private var modeRow: some View {
        HStack(spacing: 2) {
            ForEach(LightMode.allCases, id: \.self) { choice in
                let selected = choice == model.rules.mode
                Button {
                    model.rules.mode = choice
                } label: {
                    HStack(spacing: 6) {
                        Image(
                            systemName: choice == .automatic
                                ? "sparkles" : (choice == .dark ? "moon.fill" : "sun.max.fill")
                        )
                        .font(.system(size: 12, weight: .medium))
                        Text(choice.label).font(.system(size: 13, weight: selected ? .semibold : .regular))
                    }
                    .foregroundStyle(selected ? accent : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(pale ? Color.white : Color(white: 0.26))
                                .shadow(color: .black.opacity(0.09), radius: 1.8, y: 0.6)
                        }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help(
                        choice == .automatic ? "跟随下方的规则" : (choice == .dark ? "持续熄灯，直到切回自动" : "恢复正常亮度，暂停自动规则"))
            }
        }.padding(3).background(
            Color.primary.opacity(pale ? 0.055 : 0.07),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .disabled(model.busy)
    }
    private func preference(
        icon: String, color: Color, title: String, subtitle: String, toggle: Binding<Bool>, showInfo: Bool
    ) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).font(.system(size: 15, weight: .medium)).foregroundStyle(color)
                .frame(width: 30, height: 30).background(
                    color.opacity(pale ? 0.12 : 0.2), in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(title).font(.system(size: 13.5, weight: .medium))
                    if showInfo {
                        Button {
                            model.guidance = true
                        } label: {
                            Text("设置…").font(.system(size: 11.5)).foregroundStyle(accent)
                        }.buttonStyle(.plain).accessibilityLabel("设置睡眠专注模式")
                    }
                }
                Text(subtitle).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            Toggle(title, isOn: toggle).toggleStyle(.switch).labelsHidden().controlSize(.small)
        }.padding(.horizontal, 14).frame(minHeight: 64)
    }
    private func timeBinding(_ key: WritableKeyPath<NightWindow, Int>) -> Binding<Date> {
        Binding(
            get: {
                let mins = model.rules.window[keyPath: key]
                return Calendar.current.date(
                    from: DateComponents(year: 2024, month: 1, day: 15, hour: mins / 60, minute: mins % 60))
                    ?? Date()
            }, set: { model.rules.window[keyPath: key] = NightWindow.minute($0, .current) })
    }
    private var schedule: some View {
        VStack(spacing: 11) {
            HStack(spacing: 0) {
                HStack(spacing: 9) {
                    Text("熄灯").font(.system(size: 12)).foregroundStyle(.secondary)
                    DatePicker("熄灯时间", selection: timeBinding(\.start), displayedComponents: .hourAndMinute)
                        .datePickerStyle(.field).labelsHidden().fixedSize()
                }
                Spacer()
                Image(systemName: "arrow.right").font(.system(size: 11)).foregroundStyle(.tertiary)
                Spacer()
                HStack(spacing: 9) {
                    Text(model.rules.window.crossesMidnight ? "次日恢复" : "恢复").font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    DatePicker("恢复时间", selection: timeBinding(\.end), displayedComponents: .hourAndMinute)
                        .datePickerStyle(.field).labelsHidden().fixedSize()
                }
            }
            .padding(.vertical, 9).padding(.horizontal, 14)
            .background(
                Color.primary.opacity(pale ? 0.034 : 0.04),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack(spacing: 7) {
                ForEach(0..<7, id: \.self) { i in
                    let selected = model.rules.window.daySelected(i)
                    let name = ["一", "二", "三", "四", "五", "六", "日"][i]
                    Button {
                        let mask = model.rules.window.days ^ (1 << i)
                        if mask > 0 { model.rules.window.days = mask }
                    } label: {
                        Text(name).font(.system(size: 12, weight: .medium))
                            .foregroundColor(selected ? accent : Color.secondary)
                            .frame(maxWidth: .infinity, minHeight: 26)
                            .background(
                                selected ? accent.opacity(pale ? 0.11 : 0.18) : Color.primary.opacity(0.045),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help("按开始日期计算 · 星期" + name)
                        .accessibilityLabel("星期" + name).accessibilityAddTraits(selected ? .isSelected : [])
                        .disabled(selected && model.rules.window.days.nonzeroBitCount == 1)
                }
            }
        }
    }
    private var guide: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 9) {
                Image(systemName: "bed.double.fill").font(.system(size: 20)).foregroundStyle(accent)
                Text("跟随 iPhone 的睡眠模式").font(.system(size: 18, weight: .semibold))
            }
            step(1, "开启“在设备之间共享”", "在 Mac 和 iPhone 上使用同一 Apple 账户，在两台设备的“专注模式”设置中开启共享。")
            #if MD_SHORTCUT_FOCUS
                step(
                    2, "在 Mac 上配置两个快捷指令",
                    "macOS 26 或更高版本的“快捷指令”中，为“睡眠”专注模式的开启和关闭各建一个自动化。操作选“打开 URL”，分别粘贴下方链接，选择立即运行。")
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
            step(3, "保留“合盖时提前熄灯”", "先合盖时立即熄灯。开盖后会留出 6 秒等待手机同步。如果睡眠专注或定时已生效，指示灯会继续熄灭。")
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
                    Button("打开快捷指令") { model.openShortcuts() }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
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
    private var details: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(
                    width: 52, height: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text("眠灯  1.0 Beta 1").font(.system(size: 18, weight: .semibold))
                    Text("MagSafe 3 指示灯控制").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Text("首次使用需要管理员授权。控灯组件仅调整线缆的绿色和橙色亮度，不会改变充电上限或阻止休眠。支持线缆固件 3.2.0。")
                .font(.system(size: 12)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            Divider()
            if model.auth.ready {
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
                                        ? "调光未完成" : event.reason.label))
                        }.font(.system(size: 11))
                    }
                }
            }
            if let error = warning {
                Text(error).textSelection(.enabled).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
    }
}
