import Darwin
import Foundation

struct InstallFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// The installer takes no caller-controlled paths or commands. It only publishes
// this embedded executable and a fixed Mach service, pinned to the client hash.
enum Install {
    static let fm = FileManager.default
    static let target = URL(fileURLWithPath: Identity.executable)
    static let launch = URL(fileURLWithPath: Identity.plist)
    static let serviceTarget = "system/" + Identity.service
    static func run(_ args: [String], quiet: Bool = false) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = args
        let pipe = Pipe()
        proc.standardError = pipe
        proc.standardOutput = FileHandle.nullDevice
        try proc.run()
        let reason = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 && !quiet {
            throw InstallFailure(String(data: reason, encoding: .utf8) ?? "无法加载控灯服务")
        }
    }
    static func trustedDirectory(_ folder: URL) throws {
        if !fm.fileExists(atPath: folder.path) {
            try fm.createDirectory(
                at: folder, withIntermediateDirectories: false,
                attributes: [.posixPermissions: 0o755, .ownerAccountID: 0, .groupOwnerAccountID: 0])
        }
        let attrs = try fm.attributesOfItem(atPath: folder.path)
        guard (attrs[.type] as? FileAttributeType) == .typeDirectory,
            attrs[.ownerAccountID] as? Int == 0,
            let p = attrs[.posixPermissions] as? Int, (p & 0o022) == 0
        else {
            throw InstallFailure("辅助工具目录权限不符合要求。")
        }
    }
    static func previous() throws -> Data? {
        guard fm.fileExists(atPath: launch.path) else { return nil }
        let data = try Data(contentsOf: launch)
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            plist["Label"] as? String == Identity.service,
            (plist["ProgramArguments"] as? [String])?.first == target.path
        else {
            throw InstallFailure("已有同名的其他系统服务，已停止安装。")
        }
        return data
    }
    static func save(_ data: Data, to path: URL, mode: Int) throws {
        let staged = path.deletingLastPathComponent().appendingPathComponent(".md-" + UUID().uuidString)
        defer { try? fm.removeItem(at: staged) }
        try data.write(to: staged, options: .withoutOverwriting)
        try fm.setAttributes(
            [.ownerAccountID: 0, .groupOwnerAccountID: 0, .posixPermissions: mode], ofItemAtPath: staged.path)
        guard rename(staged.path, path.path) == 0 else { throw InstallFailure("发布控灯服务失败。") }
    }
    static func enable(uid: uid_t) throws {
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        let outer = executable.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        guard outer.pathExtension == "app", executable.lastPathComponent == Identity.helper,
            let client = Identity.hash(outer, id: Identity.app),
            let helper = Identity.hash(executable, id: Identity.service)
        else {
            throw InstallFailure("应用签名校验失败，请从完整 App 中重新安装。")
        }
        var console = stat()
        guard stat("/dev/console", &console) == 0, uid >= 500, uid == console.st_uid else {
            throw InstallFailure("请在当前登录账户下启用控灯。")
        }
        try trustedDirectory(launch.deletingLastPathComponent())
        try trustedDirectory(target.deletingLastPathComponent())
        let old = try previous()
        let oldFile = try? Data(contentsOf: target)
        if old == nil && oldFile != nil && Identity.hash(target, id: Identity.service) == nil {
            throw InstallFailure("检测到其他同名文件，已停止安装。")
        }
        let config: [String: Any] = [
            "Label": Identity.service,
            "ProgramArguments": [target.path, "--serve", String(uid), client],
            "MachServices": [Identity.service: true],
            "AssociatedBundleIdentifiers": [Identity.app],
            "ThrottleInterval": 3,
            "ProcessType": "Adaptive",
            "ExitTimeOut": 5,
        ]
        let payload = try PropertyListSerialization.data(fromPropertyList: config, format: .xml, options: 0)
        let code = try Data(contentsOf: executable)
        if old != nil { try run(["bootout", serviceTarget], quiet: true) }
        do {
            try save(code, to: target, mode: 0o755)
            guard Identity.hash(target, id: Identity.service) == helper else {
                throw InstallFailure("辅助工具签名不一致。")
            }
            try save(payload, to: launch, mode: 0o644)
            try run(["bootstrap", "system", launch.path])
        } catch {
            if let oldFile {
                try? save(oldFile, to: target, mode: 0o755)
            } else {
                try? fm.removeItem(at: target)
            }
            if let old {
                try? save(old, to: launch, mode: 0o644)
                try? run(["bootstrap", "system", launch.path], quiet: true)
            } else {
                try? fm.removeItem(at: launch)
            }
            throw error
        }
    }
    static func remove() throws {
        guard try previous() != nil else { return }
        try run(["bootout", serviceTarget], quiet: true)
        if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
        try fm.removeItem(at: launch)
    }
}
