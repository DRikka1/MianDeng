import Foundation
import Security

enum Identity {
    static let app = "org.miandeng.MianDeng"
    static let service = "org.miandeng.MianDeng.LightService"
    static let helper = "MianDengHelper"
    static let executable = "/Library/PrivilegedHelperTools/" + service
    static let plist = "/Library/LaunchDaemons/" + service + ".plist"
    static func hash(_ url: URL, id: String) -> String? {
        var code: SecStaticCode?
        let none = SecCSFlags(rawValue: 0)
        guard SecStaticCodeCreateWithPath(url as CFURL, none, &code) == errSecSuccess, let code,
            SecStaticCodeCheckValidity(code, none, nil) == errSecSuccess
        else { return nil }
        var dict: CFDictionary?
        guard
            SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &dict)
                == errSecSuccess,
            let info = dict as? [String: Any], info[kSecCodeInfoIdentifier as String] as? String == id,
            let hash = info[kSecCodeInfoUnique as String] as? Data, hash.count == 20
        else { return nil }
        return hash.map { String(format: "%02x", $0) }.joined()
    }
    static func checkHash(_ s: String) -> Bool {
        s.utf8.count == 40 && s.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
    static func requirement(_ hash: String) -> String {
        precondition(checkHash(hash))
        return "cdhash H\"\(hash)\""
    }
}
@objc(MDLightService) protocol LightService {
    func configure(_ config: Data, request: Int, reply: @escaping (Bool) -> Void)
    func restoreAndRelease(_ reply: @escaping (Bool) -> Void)
}
@objc(MDObserver) protocol ReadingObserver {
    func update(_ snapshot: Data)
}
