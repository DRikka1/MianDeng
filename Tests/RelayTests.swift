import Foundation

@main struct RelayTests {
    static func main() {
        let relay = FocusRelay()
        let secondary = FocusRelay()
        let stored = FocusRelay(storedValue: relay.pairing.uuidString)!
        precondition(FocusRelay(storedValue: nil) == nil)
        precondition(FocusRelay(storedValue: "not-paired") == nil)
        for expected in FocusRelay.Event.allCases {
            let text = relay.address(for: expected)
            let url = URL(string: text)!
            precondition(stored.event(for: url) == expected)
            precondition(secondary.event(for: url) == nil)
            for invalid in [
                text + "?other=true", text + "/delete", text + "#x",
                text.replacingOccurrences(of: "sleep", with: "work"),
                text.replacingOccurrences(of: "miandeng:", with: "https:"),
                text.replacingOccurrences(of: "sleep", with: "guest@sleep"),
                text.replacingOccurrences(of: "sleep", with: "sleep:443"),
                "miandeng://sleep/start", "miandeng://sleep/end",
                "miandeng://sleep/" + String(repeating: "A", count: 300),
            ] {
                precondition(stored.event(for: URL(string: invalid)!) == nil)
            }
        }
        let now = Date()
        precondition(FocusRelay.expiresAt(started: nil, now: now) == nil)
        precondition(FocusRelay.expiresAt(started: now.addingTimeInterval(1), now: now) == nil)
        precondition(FocusRelay.expiresAt(started: now, now: now) == now.addingTimeInterval(64800))
        precondition(FocusRelay.expiresAt(started: now, now: now.addingTimeInterval(64800)) == nil)
        print("PASS local Focus links, invalid URLs, re-pairing and expiration")
    }
}
