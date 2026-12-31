import AppKit
import Foundation

enum AuthorizationState: Equatable {
    case needed, upgrading, waiting, connected, disconnected, busy, simulation
    var ready: Bool { self == .connected || self == .simulation }
    var installed: Bool { self != .needed && self != .simulation }
}

final class ReadingReceiver: NSObject, ReadingObserver {
    var received: ((Reading) -> Void)?
    func update(_ snapshot: Data) {
        guard snapshot.count < 8192, let result = try? JSONDecoder().decode(Reading.self, from: snapshot) else {
            return
        }
        DispatchQueue.main.async { [weak self] in self?.received?(result) }
    }
}
@MainActor final class HelperClient {
    var observed: ((Reading) -> Void)?
    var failed: ((ClientFailure) -> Void)?
    private let receiver = ReadingReceiver()
    private var link: NSXPCConnection?
    private var token = UUID()
    private var delivered = 0
    private var requested = 0
    private var timeout: DispatchWorkItem?
    private(set) var hasConnection: Bool = false
    private let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/" + Identity.helper)
    private lazy var ownHash = Identity.hash(Bundle.main.bundleURL, id: Identity.app)
    private lazy var binaryHash = Identity.hash(helper, id: Identity.service)
    init() {
        receiver.received = { [weak self] reading in
            guard let self, self.link != nil, reading.request == self.requested else { return }
            self.timeout?.cancel()
            self.hasConnection = true
            self.delivered = reading.request
            self.observed?(reading)
        }
    }
    func registration() -> AuthorizationState {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: Identity.plist)) else { return .needed }
        guard let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let argv = info["ProgramArguments"] as? [String], argv.count == 4, let ownHash, let binaryHash,
            argv[2] == String(getuid()), argv[3] == ownHash,
            binaryHash == Identity.hash(URL(fileURLWithPath: Identity.executable), id: Identity.service)
        else { return .upgrading }
        return .waiting
    }
    private func disconnected(_ id: UUID, _ message: ClientFailure) {
        guard token == id, link != nil else { return }
        invalidate()
        failed?(message)
    }
    func submit(_ input: Inputs) {
        if link == nil {
            guard let binaryHash else {
                failed?(ClientFailure("signature"))
                return
            }
            let c = NSXPCConnection(machServiceName: Identity.service, options: .privileged)
            c.exportedObject = receiver
            c.exportedInterface = NSXPCInterface(with: ReadingObserver.self)
            c.remoteObjectInterface = NSXPCInterface(with: LightService.self)
            c.setCodeSigningRequirement(Identity.requirement(binaryHash))
            let id = UUID()
            token = id
            let closed: @Sendable () -> Void = { [weak self] in
                DispatchQueue.main.async {
                    self?.disconnected(id, ClientFailure("interrupted"))
                }
            }
            c.interruptionHandler = closed
            c.invalidationHandler = closed
            link = c
            c.resume()
        }
        guard let link, let data = try? JSONEncoder().encode(input) else { return }
        requested += 1
        let id = token
        let revision = requested
        timeout?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, revision == self.requested && self.delivered != revision else { return }
            self.disconnected(id, ClientFailure("timeout"))
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
        let proxy =
            link.remoteObjectProxyWithErrorHandler { [weak self] error in
                let code = (error as NSError).code
                DispatchQueue.main.async { self?.disconnected(id, ClientFailure("connect", code)) }
            } as? LightService
        proxy?.configure(data, request: revision) { [weak self] ok in
            if !ok { DispatchQueue.main.async { self?.disconnected(id, ClientFailure("rejected")) } }
        }
    }
    func shutDown(_ then: @escaping () -> Void) {
        timeout?.cancel()
        guard let link else {
            then()
            return
        }
        let id = token
        var finished = false
        let finish = { [weak self] in
            DispatchQueue.main.async {
                guard !finished else { return }
                finished = true
                if self?.token == id { self?.invalidate() }
                then()
            }
        }
        let proxy = link.remoteObjectProxyWithErrorHandler { _ in finish() } as? LightService
        proxy?.restoreAndRelease { _ in finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { finish() }
    }
    func invalidate() {
        token = UUID()
        timeout?.cancel()
        link?.invalidate()
        link = nil
        hasConnection = false
    }

    func authorize(removing: Bool, strings t: AppStrings) async throws {
        guard ownHash != nil, binaryHash != nil else { throw ClientFailure("signature") }
        let path = helper.path
        let action = removing ? " --remove" : " --install " + String(getuid())
        let prompt = t(removing ? "prompt.remove" : "prompt.install")
        let script = """
            on run argv
                set targetFile to item 1 of argv
                set dialogText to item 2 of argv
                set cmd to (quoted form of targetFile) & "\(action)"
                do shell script cmd with prompt dialogText with administrator privileges
            end run
            """
        try await Task.detached(priority: .userInitiated) {
            let tool = Process()
            tool.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            tool.arguments = ["-e", script, path, prompt]
            let errorPipe = Pipe()
            tool.standardError = errorPipe
            tool.standardOutput = FileHandle.nullDevice
            try tool.run()
            let result = errorPipe.fileHandleForReading.readDataToEndOfFile()
            tool.waitUntilExit()
            if tool.terminationStatus != 0 {
                let message = String(decoding: result, as: UTF8.self).trimmingCharacters(
                    in: .whitespacesAndNewlines)
                if message.contains("(-128)") { throw ClientFailure("cancelled") }
                throw ClientFailure(InstallFailure.parse(message).rawValue)
            }
        }.value
    }
}
