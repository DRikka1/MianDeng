import AppKit
import ServiceManagement
import SwiftUI

// Use the property wrapper even when the standalone Command Line Tools
// do not include the SwiftUI State macro plug-in.
private typealias ViewState<Value> = State<Value>

struct ControlPanel: View {
    @ObservedObject var model: LampModel
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var control
    @ViewState private var turns: Double = 0
    static let width: CGFloat = 424
    private var auto: Bool { model.rules.mode == .automatic }

    var body: some View {
        VStack(spacing: 0) {
            header
            modeRow.padding(.top, 20)
            sectionLabel.padding(.top, 24)
            VStack(spacing: 0) {
                preference(.sleep, "跟随睡眠专注", model.focusLabel, toggle: $model.rules.followSleep)
                ruleDivider
                preference(.lid, "合盖熄灯", "合上屏幕立即熄灯，白天也生效", toggle: $model.rules.prepareOnClose)
                ruleDivider
                preference(.timer, "定时熄灯", model.nextText, toggle: $model.rules.window.enabled)
                if model.rules.window.enabled {
                    schedule.padding(.bottom, 14)
                        .transition(
                            reduced ? .identity : .opacity.combined(with: .offset(y: -5)).animation(Motion.fade)
                        )
                }
            }
            .opacity(auto ? 1 : 0.49)
            .disabled(!auto || model.busy)
            .animation(reduced ? nil : Motion.fade, value: auto)
            if let detail = warning { warningRow(detail) }
            Rectangle().fill(Ink.line).frame(height: 0.7)
            footer
        }
        .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 12)
        .frame(width: Self.width).fixedSize(horizontal: false, vertical: true)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Ink.background)
        .foregroundStyle(Ink.strong)
        .tint(Ink.accent)
        .sheet(isPresented: $model.guidance) { guide }
        .sheet(isPresented: $model.showingAbout) { details }
    }

    var warning: String? {
        if let message = model.message { return message }
        if !model.reading.detail.isEmpty && model.auth.ready { return model.reading.detail }
        return nil
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Text("MagSafe 3").fontWeight(.medium)
                    if model.auth.ready && !model.reading.firmware.isEmpty {
                        Circle().frame(width: 2.5, height: 2.5).opacity(0.7)
                        Text("固件 " + model.reading.firmware)
                    }
                }.font(.system(size: 12)).foregroundStyle(Ink.soft)
                Text(model.status).font(.system(size: 25, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.86).padding(.top, 6)
                    .contentTransition(.opacity)
                    .animation(reduced ? nil : Motion.fade, value: model.status)
                Text(model.summary).font(.system(size: 12.5))
                    .foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.9)
                    .padding(.top, 5).contentTransition(.opacity)
                    .animation(reduced ? nil : Motion.fade, value: model.summary)
                if model.needsApproval || model.busy { authorizeRow.padding(.top, 13) }
            }
            Spacer(minLength: 0)
            StatusMark(state: model.mark).frame(width: 66, height: 66).padding(.trailing, 7)
        }
        .padding(.horizontal, 3)
        .accessibilityElement(children: .contain)
    }

    private var authorizeRow: some View {
        HStack(spacing: 14) {
            Button {
                if model.auth == .disconnected { model.recheck() } else { model.authorize() }
            } label: {
                Text(model.busy ? "授权中…" : (model.auth == .disconnected ? "重新连接" : "授权并启用"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Ink.background).padding(.horizontal, 16).frame(height: 31)
                    .background(Ink.strong, in: Capsule()).contentShape(Capsule())
            }.disabled(model.busy)
            Button("了解详情") { model.showingAbout = true }.foregroundStyle(Ink.soft)
                .font(.system(size: 12))
        }.buttonStyle(.plain)
    }

    private var modeRow: some View {
        HStack(spacing: 0) {
            ForEach(LightMode.allCases, id: \.self) { mode in
                let selected = mode == model.rules.mode
                Button {
                    model.rules.mode = mode
                } label: {
                    HStack(spacing: 6) {
                        Image(
                            systemName: mode == .automatic
                                ? "circle.lefthalf.filled" : mode == .dark ? "moon" : "sun.max"
                        )
                        .font(.system(size: 13, weight: .medium)).accessibilityHidden(true)
                        Text(mode.label).font(.system(size: 13, weight: selected ? .semibold : .regular))
                    }
                    .foregroundStyle(selected ? Ink.strong : Ink.soft)
                    .frame(maxWidth: .infinity, minHeight: 33)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Ink.selection)
                                .shadow(color: .black.opacity(0.09), radius: 1.8, y: 0.8)
                                .matchedGeometryEffect(id: "mode", in: control)
                        }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                    .help(
                        mode == .automatic ? "按下方规则自动熄灯和恢复" : mode == .dark ? "持续熄灯，直到切回自动" : "由系统显示充电状态，暂停自动规则"
                    )
            }
        }
        .padding(3).background(Ink.control, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .animation(reduced ? nil : Motion.selection, value: model.rules.mode)
        .disabled(model.busy)
    }

    private var sectionLabel: some View {
        HStack {
            Text("自动规则").font(.system(size: 12, weight: .semibold))
            Spacer()
            if auto {
                Text("满足任一条件即熄灯").font(.system(size: 11.5))
            } else {
                Button("已暂停 · 切回自动") { model.rules.mode = .automatic }
                    .buttonStyle(.plain).foregroundStyle(Ink.accent).font(.system(size: 12))
            }
        }.foregroundStyle(Ink.soft).padding(.horizontal, 3).padding(.bottom, 4)
    }
    private var ruleDivider: some View {
        Rectangle().fill(Ink.line).frame(height: 0.65).padding(.leading, 40)
    }

    private enum RuleIcon: String {
        case sleep = "bed.double"
        case lid = "macbook"
        case timer = "clock"
    }

    private func preference(
        _ icon: RuleIcon, _ title: String, _ subtitle: String,
        toggle: Binding<Bool>
    ) -> some View {
        let available = icon != .sleep || model.canAutomateFocus
        let enabled = available && toggle.wrappedValue
        return HStack(spacing: 14) {
            Image(systemName: icon.rawValue)
                .font(.system(size: icon == .timer ? 18 : 17, weight: .regular))
                .frame(width: 24, height: 24)
                .foregroundStyle(enabled ? Ink.accent : Ink.soft)
                .animation(reduced ? nil : Motion.fade, value: enabled)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(title).font(.system(size: 14, weight: .medium))
                    if icon == .sleep {
                        Button {
                            model.guidance = true
                        } label: {
                            HStack(spacing: 2.5) {
                                Text(available ? "设置" : "说明").font(.system(size: 11.5, weight: .medium))
                                Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                            }.foregroundStyle(Ink.accent).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("设置睡眠专注模式")
                    }
                }
                Text(subtitle).font(.system(size: 12)).foregroundStyle(Ink.soft)
                    .fixedSize(horizontal: false, vertical: true).lineLimit(2)
                    .contentTransition(.opacity).animation(reduced ? nil : Motion.fade, value: subtitle)
            }
            Spacer(minLength: 1)
            Toggle(title, isOn: available ? toggle : .constant(false))
                .toggleStyle(LampSwitch()).disabled(!available).opacity(available ? 1 : 0.5)
        }
        .padding(.horizontal, 2).frame(minHeight: 66)
    }

    private func timeBinding(_ key: WritableKeyPath<NightWindow, Int>) -> Binding<Date> {
        Binding(
            get: {
                let mins = model.rules.window[keyPath: key]
                // Use a normal winter day so local DST gaps cannot hide a time.
                return Calendar.current.date(
                    from: DateComponents(
                        year: 2024, month: 1, day: 15,
                        hour: mins / 60, minute: mins % 60)) ?? Date()
            }, set: { model.rules.window[keyPath: key] = NightWindow.minute($0, .current) })
    }

    private var schedule: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                Text("熄灯")
                DatePicker("熄灯时间", selection: timeBinding(\.start), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.field).labelsHidden().fixedSize()
                Spacer(minLength: 2)
                Image(systemName: "arrow.right").font(.system(size: 11)).accessibilityHidden(true)
                Spacer(minLength: 2)
                Text(model.rules.window.crossesMidnight ? "次日恢复" : "恢复")
                DatePicker("恢复时间", selection: timeBinding(\.end), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.field).labelsHidden().fixedSize()
            }.font(.system(size: 12)).foregroundStyle(Ink.soft)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let selected = model.rules.window.daySelected(i)
                    let name = ["一", "二", "三", "四", "五", "六", "日"][i]
                    if i > 0 { Spacer(minLength: 3) }
                    Button {
                        let mask = model.rules.window.days ^ (1 << i)
                        if mask > 0 { model.rules.window.days = mask }
                    } label: {
                        Text(name).font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(selected ? Ink.accent : Ink.soft)
                            .frame(width: 31, height: 31)
                            .background {
                                Circle().fill(Ink.day).scaleEffect(selected ? 1 : 0.75)
                                    .opacity(selected ? 1 : 0)
                            }
                            .contentShape(Circle()).animation(reduced ? nil : Motion.selection, value: selected)
                    }.buttonStyle(.plain).help("按开始日期计算 · 星期" + name)
                        .accessibilityLabel("星期" + name).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 13).padding(.horizontal, 16)
        .background(Ink.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func warningRow(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(Ink.amber)
            Text(message).font(.system(size: 12)).lineLimit(2).help(message)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("查看") { model.showingAbout = true }.font(.system(size: 12)).buttonStyle(.link)
        }.padding(.bottom, 12)
    }

    private var footer: some View {
        HStack(spacing: 13) {
            HStack(spacing: 7) {
                Toggle("登录时启动", isOn: Binding(get: { model.startAtLogin }, set: model.setLogin))
                    .toggleStyle(LampSwitch(small: true))
                Text("登录时启动").font(.system(size: 12))
            }
            Spacer(minLength: 1)
            if model.loginPending {
                Button("允许登录项") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(.link)
                    .font(.system(size: 11))
            }
            Button {
                if !reduced { withAnimation(.easeOut(duration: 0.4)) { turns += 360 } }
                model.recheck()
            } label: {
                Image(systemName: "arrow.clockwise").rotationEffect(.degrees(turns)).frame(
                    width: 22, height: 24)
            }.help("刷新指示灯状态").accessibilityLabel("刷新指示灯状态")
            Button {
                model.showingAbout = true
            } label: {
                Image(systemName: "info.circle").frame(width: 22, height: 24)
            }.help("状态与设置").accessibilityLabel("状态与设置")
            Divider().frame(height: 12)
            Button("退出") { model.quit?() }.help("恢复亮度并退出眠灯").font(.system(size: 12))
        }
        .font(.system(size: 14)).buttonStyle(.plain).foregroundStyle(Ink.soft)
        .padding(.top, 10).padding(.horizontal, 2).disabled(model.busy)
    }
}
