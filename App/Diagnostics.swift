import Darwin
import Foundation

enum AppVersion {
    static let label = Bundle.main.object(forInfoDictionaryKey: "MDDisplayVersion") as? String ?? "1.0 Beta 2"
}

/// A narrow allowlist. Never export serials, logs, account data, pairing links,
/// schedule details, or the current Focus state.
enum Diagnostics {
    private static var hardware: String {
        var count = 0
        guard sysctlbyname("hw.model", nil, &count, nil, 0) == 0, (2...80).contains(count) else { return "—" }
        var bytes = [CChar](repeating: 0, count: count)
        guard sysctlbyname("hw.model", &bytes, &count, nil, 0) == 0 else { return "—" }
        return String(cString: bytes)
    }
    static func report(_ reading: Reading) -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let os = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        return [
            "眠灯 \(AppVersion.label) · \(hardware) · macOS \(os)",
            "端口 \(reading.port.isEmpty ? "—" : reading.port)",
            "线缆固件 \(reading.firmware.isEmpty ? "—" : reading.firmware)",
            "状态 \(reading.state.rawValue)",
            "诊断 \(reading.diagnostic.isEmpty ? "—" : reading.diagnostic)",
        ].joined(separator: "\n")
    }
}
