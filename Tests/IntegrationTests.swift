import Darwin
import Foundation

final class Sink: NSObject, ReadingObserver {
    var last: Reading?
    func update(_ data: Data) {
        let reading = try! JSONDecoder().decode(Reading.self, from: data)
        DispatchQueue.main.async { self.last = reading }
    }
}

// The XPC interfaces and controller are the production implementation. The
// anonymous local listener has no launchd entry. No cable is opened by the test.
@main struct IntegrationTests {
    static func main() throws {
        let engine = LightEngine.shared
        let path = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        let hash = Identity.hash(path, id: "org.miandeng.Tests")!
        let channel = NSXPCListener.anonymous()
        let server = ServiceHost(uid: getuid(), clientHash: hash, listener: channel)
        engine.start()
        channel.resume()
        let sink = Sink()
        let link = NSXPCConnection(listenerEndpoint: channel.endpoint)
        link.setCodeSigningRequirement(Identity.requirement(hash))
        link.remoteObjectInterface = NSXPCInterface(with: LightService.self)
        link.exportedInterface = NSXPCInterface(with: ReadingObserver.self)
        link.exportedObject = sink
        link.resume()
        let client =
            link.remoteObjectProxyWithErrorHandler { e in
                fputs("XPC failed: \(e as NSError)\n", stderr)
                exit(1)
            } as! LightService
        func until(_ message: String, _ test: () -> Bool) {
            let deadline = Date().addingTimeInterval(4)
            while !test() && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.012))
            }
            guard test() else {
                fputs("Timeout: \(message), last \(String(describing:sink.last))\n", stderr)
                exit(2)
            }
        }
        var input = Inputs()
        var revision = 0
        func configure(_ expected: Reason? = nil) {
            revision += 1
            client.configure(try! JSONEncoder().encode(input), request: revision) { ok in precondition(ok) }
            if let expected {
                until("configure \(expected)") {
                    sink.last?.request == revision && sink.last?.reason == expected
                }
            }
        }
        var denied = 0
        let invalidRules = Inputs(rules: Rules(window: NightWindow(start: 2400)))
        for invalid in [Data(), Data(count: 3000), try JSONEncoder().encode(invalidRules)] {
            client.configure(invalid, request: 0) { ok in
                precondition(!ok)
                DispatchQueue.main.async { denied += 1 }
            }
        }
        until("reject invalid inputs") { denied == 3 }
        precondition(md_test_calls() == 0)
        configure(.ordinary)
        precondition(sink.last?.state == .normal && md_test_brightness() == 100)
        md_test_lid(1)
        precondition(md_test_brightness() == 0, "must dim at lid event, before sleep")
        let writes = md_test_writes()
        md_test_sleep(0)
        md_test_sleep(1)
        until("lid") { sink.last?.reason == .beforeSleep && sink.last?.state == .dimmed }
        input.focusActive = true
        configure(.focus)
        md_test_lid(0)
        until("reopen while Focus still active") { sink.last?.lidClosed == false }
        precondition(md_test_writes() == writes, "no flash during handoff")
        input.focusActive = false
        configure(.ordinary)
        precondition(md_test_brightness() == 100)
        md_test_lid(1)
        md_test_lid(0)
        until("wait for phone") { sink.last?.reason == .syncOnOpen }
        precondition(md_test_brightness() == 0)
        input.focusActive = true
        configure(.focus)
        let now = NightWindow.minute(Date(), .current)
        input.rules.window = NightWindow(enabled: true, start: (now + 1430) % 1440, end: (now + 15) % 1440)
        configure(.both)
        input.focusActive = false
        configure(.schedule)
        precondition(md_test_brightness() == 0)
        md_test_power(0, 100)
        until("unplug") { sink.last?.state == .absent }
        md_test_power(1, 100)
        until("new cable") { sink.last?.state == .dimmed && md_test_brightness() == 0 }
        input.rules.window.enabled = false
        md_test_failed(1)
        configure(.ordinary)
        precondition(md_test_brightness() == 100, "one transient error must recover")
        input.rules.mode = .dark
        configure()
        input.rules.mode = .normal
        configure(.manualNormal)
        precondition(md_test_brightness() == 100, "rapid change must win")
        input.rules.mode = .dark
        configure(.manualDim)
        var released = false
        client.restoreAndRelease { ok in DispatchQueue.main.async { released = ok } }
        until("release") { released }
        precondition(md_test_brightness() == 100)
        configure(.manualDim)
        link.invalidate()
        until("disconnect restore") { md_test_brightness() == 100 && server.current == nil }
        channel.invalidate()
        withExtendedLifetime(server) {
            print(
                "PASS authenticated local XPC, invalid input, lid, sleep, late Focus, overlap, hotplug, retries, cancellation, restore, disconnect"
            )
        }
    }
}
