import AppKit
import SwiftUI

/// Shared palette. Limit vivid colour to the LED, the active controls and actions.
enum Ink {
    static func pair(_ day: Int, _ night: Int) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let n = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? night : day
                return NSColor(
                    srgbRed: CGFloat(n >> 16 & 255) / 255, green: CGFloat(n >> 8 & 255) / 255,
                    blue: CGFloat(n & 255) / 255, alpha: 1)
            })
    }
    static let background = pair(0xfafbfb, 0x181c1e)
    static let strong = pair(0x152526, 0xf0f6f5)
    static let soft = pair(0x5c696a, 0xa8b5b5)
    static let accent = pair(0x087762, 0x6ce2bd)
    static let track = pair(0x11816c, 0x3cc09f)
    static let idle = pair(0xc9cfce, 0x4b5354)
    static let control = pair(0xe9eded, 0x252b2d)
    static let selection = pair(0xffffff, 0x3c4647)
    static let line = pair(0xdde3e2, 0x333b3b)
    static let well = pair(0xeff3f2, 0x22292a)
    static let day = pair(0xd6eee8, 0x254840)
    static let inactive = pair(0x99a9a9, 0x748180)
    static let moonTop = pair(0x345a58, 0xf2fffb)
    static let moonBase = pair(0x0d2428, 0xb0d7d0)
    static let green = pair(0x21bc87, 0x68ebba)
    static let amber = pair(0xe49a27, 0xffba50)
}

enum Motion {
    static let selection = Animation.spring(duration: 0.26, bounce: 0.065)
    static let fade = Animation.easeInOut(duration: 0.17)
}

enum EmblemState: Equatable {
    case unpaired, green, amber, dimmed, problem, idle
    var illuminated: Bool { self == .green || self == .amber }
    var color: Color {
        switch self {
        case .amber, .problem: return Ink.amber
        case .green: return Ink.green
        case .unpaired: return Ink.track
        case .dimmed: return Ink.accent
        case .idle: return Ink.inactive
        }
    }
}

/// A physical readback drives the dot. Moving the switch alone never reports
/// that the cable has changed. Nothing in this view needs a display link.
struct StatusMark: View {
    var state: EmblemState
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        GeometryReader { proxy in
            let box = CGRect(origin: .zero, size: proxy.size)
            let spot = Emblem.light(in: box)
            let outline = !state.illuminated && state != .unpaired
            ZStack(alignment: .topLeading) {
                Path(Emblem.moon(in: box)).fill(
                    LinearGradient(colors: [Ink.moonTop, Ink.moonBase], startPoint: .top, endPoint: .bottom)
                )
                .opacity(state == .idle ? 0.4 : 1)
                Circle().strokeBorder(state.color, lineWidth: outline ? 2.25 : 0)
                    .background(Circle().fill(state.color).opacity(outline ? 0 : 1))
                    .overlay {
                        if state == .problem {
                            Image(systemName: "exclamationmark").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Ink.strong)
                        }
                    }
                    .shadow(color: state.color.opacity(state.illuminated ? 0.30 : 0), radius: 5)
                    .frame(width: spot.width, height: spot.height)
                    .scaleEffect(state == .dimmed ? 0.73 : 1)
                    .position(x: spot.midX, y: spot.midY)
            }
            .rotationEffect(.degrees(state == .dimmed && !reduced ? -10 : 0))
            .animation(reduced ? nil : Motion.selection, value: state)
        }.accessibilityHidden(true)
    }
}

/// A small monochrome adaptation of the same mark for the system menu bar.
@MainActor enum MenuMark {
    private static let on = draw(filled: true)
    private static let off = draw(filled: false)
    private static let warning = NSImage(
        systemSymbolName: "exclamationmark.circle", accessibilityDescription: "检查眠灯")
    static func image(_ state: EmblemState) -> NSImage {
        if state == .problem { return warning ?? off }
        return state.illuminated ? on : off
    }
    private static func draw(filled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let rect = bounds.insetBy(dx: 1, dy: 1)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(Emblem.moon(in: rect))
            ctx.fillPath()
            let dot = Emblem.light(in: rect)
            if filled {
                ctx.fillEllipse(in: dot)
            } else {
                ctx.setLineWidth(1.15)
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.strokeEllipse(in: dot.insetBy(dx: 0.5, dy: 0.5))
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "眠灯"
        return image
    }
}

struct LampSwitch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    var small = false

    private struct Press: ButtonStyle {
        let reduced: Bool
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduced ? 0.955 : 1)
                .animation(reduced ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        let width: CGFloat = small ? 30 : 38
        let height: CGFloat = small ? 17 : 22
        Button {
            configuration.isOn.toggle()
        } label: {
            ZStack {
                Capsule().fill(on ? Ink.track : Ink.idle)
                if differentiate {
                    Image(systemName: on ? "poweron" : "poweroff")
                        .font(.system(size: small ? 7 : 9, weight: .bold))
                        .foregroundStyle(.white).offset(x: (on ? -1 : 1) * (width - height) * 0.58)
                }
                Circle().fill(.white)
                    .shadow(color: .black.opacity(0.17), radius: 1, y: 0.7)
                    .frame(width: height - 4, height: height - 4)
                    .offset(x: (on ? 1 : -1) * (width - height) / 2)
            }
            .frame(width: width, height: height)
            .animation(reduced ? nil : Motion.selection, value: on)
            .padding(.vertical, 5).contentShape(Rectangle())
        }
        .buttonStyle(Press(reduced: reduced))
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}
