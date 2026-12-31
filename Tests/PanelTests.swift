#if MD_PREVIEW
    import AppKit
    import SwiftUI

    extension Delegate {
        // Offscreen review uses a mock model, with no helper connection or device writes.
        func renderTest(_ model: LampModel) {
            let dark = CommandLine.arguments.contains("--night")
            let destination = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent(dark ? "panel-night.png" : "panel.png")
            let panel = NSWindow(
                contentRect: NSRect(x: -1800, y: 50, width: ControlPanel.width, height: 610),
                styleMask: [.borderless],
                backing: .buffered, defer: false)
            panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let view = NSHostingView(rootView: ControlPanel(model: model))
            panel.contentView = view
            let fit = view.fittingSize
            panel.setContentSize(fit)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [panel] in
                panel.displayIfNeeded()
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

        func testTransitions(_ model: LampModel) {
            Task { @MainActor in
                func delay(_ ms: UInt64) async {
                    try? await Task.sleep(nanoseconds: 1_000_000 * ms)
                }
                @MainActor func check(_ label: String) -> CGFloat {
                    let fit = reviewHost!.fittingSize
                    let size = reviewHost!.bounds.size
                    print(label, "fit", fit, "actual", size, "top", reviewPanel!.frame.maxY)
                    precondition(abs(size.height - fit.height) <= 1 && size.width == ControlPanel.width)
                    return size.height
                }
                present()
                await delay(550)
                let top = reviewPanel!.frame.maxY
                let closed = check("compact")
                precondition((350...550).contains(closed))
                model.rules.window.enabled = true
                for _ in 1...5 {
                    await delay(60)
                    print("animated", reviewHost!.bounds.height)
                    precondition(abs(reviewPanel!.frame.maxY - top) <= 1)
                }
                await delay(260)
                let full = check("expanded")
                precondition(full - closed > 72 && abs(reviewPanel!.frame.maxY - top) <= 1)
                model.rules.mode = .dark
                await delay(350)
                precondition(model.mark == .dimmed)
                model.rules.mode = .normal
                await delay(350)
                precondition(model.mark == .green)
                model.rules.mode = .automatic
                model.rules.followSleep = false
                precondition(model.mark == .green)
                model.rules.followSleep = true
                precondition(model.mark == .dimmed)
                for _ in 1...9 {
                    model.rules.window.enabled.toggle()
                    await delay(85)
                }
                await delay(500)
                precondition(check("rapid reversals") == closed)
                precondition(abs(reviewPanel!.frame.maxY - top) <= 1)
                let released = { [weak view = reviewHost] in view == nil }
                reviewPanel!.close()
                await delay(650)
                precondition(reviewPanel == nil && reviewHost == nil && released())
                present()
                await delay(350)
                precondition(check("reopened") == closed)
                reviewPanel!.close()
                await delay(700)
                let start = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
                await delay(3500)
                let elapsed = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - start
                print("Closed-window idle CPU (ms over 3.5 s)", Double(elapsed) / 1e6)
                print("PASS simulated window transitions and release")
                exit(0)
            }
        }
    }
#endif
