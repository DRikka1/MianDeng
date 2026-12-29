import Darwin
import Foundation

private final class Endpoint: NSObject, LightService {
    weak var owner: ServiceHost?
    let token: UUID
    init(_ owner: ServiceHost, _ token: UUID) {
        self.owner = owner
        self.token = token
    }
    func configure(_ config: Data, request: Int, reply: @escaping (Bool) -> Void) {
        guard config.count < 2048, let value = try? JSONDecoder().decode(Inputs.self, from: config),
            value.rules.window.valid
        else {
            reply(false)
            return
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, let host = self.owner, host.current == self.token else {
                reply(false)
                return
            }
            LightEngine.shared.configure(value, request: request)
            reply(true)
        }
    }
    func restoreAndRelease(_ reply: @escaping (Bool) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let host = self.owner, host.current == self.token else {
                reply(false)
                return
            }
            reply(LightEngine.shared.releaseLight())
        }
    }
}

final class ServiceHost: NSObject, NSXPCListenerDelegate {
    let owner: uid_t
    let listener: NSXPCListener
    private(set) var current: UUID?
    private var client: NSXPCConnection?
    private var serviceExit: DispatchWorkItem?
    init(
        uid: uid_t, clientHash: String,
        listener: NSXPCListener = NSXPCListener(machServiceName: Identity.service)
    ) {
        owner = uid
        self.listener = listener
        super.init()
        listener.delegate = self
        listener.setConnectionCodeSigningRequirement(Identity.requirement(clientHash))
        LightEngine.shared.emit = { [weak self] report in
            guard let data = try? JSONEncoder().encode(report), let client = self?.client else { return }
            (client.remoteObjectProxyWithErrorHandler({ _ in }) as? ReadingObserver)?.update(data)
        }
    }
    func start() {
        LightEngine.shared.start()
        let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        signal(SIGTERM, SIG_IGN)
        termination.setEventHandler {
            LightEngine.shared.releaseLight()
            exit(0)
        }
        termination.resume()
        listener.resume()
        quitIfIdle()
        withExtendedLifetime(termination) { RunLoop.main.run() }
    }
    func quitIfIdle() {
        serviceExit?.cancel()
        let job = DispatchWorkItem { [weak self] in
            if self?.client == nil {
                LightEngine.shared.releaseLight()
                exit(0)
            }
        }
        serviceExit = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: job)
    }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard connection.effectiveUserIdentifier == owner else { return false }
        let token = UUID()
        let endpoint = Endpoint(self, token)
        connection.exportedInterface = NSXPCInterface(with: LightService.self)
        connection.remoteObjectInterface = NSXPCInterface(with: ReadingObserver.self)
        connection.exportedObject = endpoint
        connection.invalidationHandler = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.current == token else { return }
                self.client = nil
                self.current = nil
                self.quitIfIdle()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    if self?.client == nil { LightEngine.shared.releaseLight() }
                }
            }
        }
        // Register on the main run loop before starting delivery to the endpoint.
        let attach = {
            self.serviceExit?.cancel()
            let old = self.client
            self.current = token
            self.client = connection
            connection.resume()
            old?.invalidate()
        }
        if Thread.isMainThread { attach() } else { DispatchQueue.main.sync(execute: attach) }
        return true
    }
}
