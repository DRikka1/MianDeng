import Foundation
import Security

@main struct SignatureCheck {
    static func main() throws {
        let app = URL(fileURLWithPath: CommandLine.arguments[1])
        for (url, identity) in [
            (app, Identity.app),
            (app.appendingPathComponent("Contents/MacOS/" + Identity.helper), Identity.service),
        ] {
            guard let hash = Identity.hash(url, id: identity) else {
                print("bad signature", identity)
                exit(1)
            }
            let requirement = Identity.requirement(hash)
            var req: SecRequirement?
            var code: SecStaticCode?
            let flags = SecCSFlags(rawValue: 0)
            precondition(SecRequirementCreateWithString(requirement as CFString, flags, &req) == errSecSuccess)
            precondition(SecStaticCodeCreateWithPath(url as CFURL, flags, &code) == errSecSuccess)
            precondition(SecStaticCodeCheckValidity(code!, flags, req) == errSecSuccess)
            print("Matched", identity, hash)
        }
    }
}
