import Foundation

// Shortcuts on a Mac can open these two local URLs. They carry neither shell
// commands nor paths. A link becomes valid only after the user creates it here.
struct FocusRelay {
    enum Event: String, CaseIterable {
        case start, end
    }
    static let storageKey = "shortcuts.pairing"
    static let maximumAge: TimeInterval = 18 * 60 * 60

    let pairing: UUID
    init(pairing: UUID = UUID()) { self.pairing = pairing }
    init?(storedValue: String?) {
        guard let storedValue, let id = UUID(uuidString: storedValue) else { return nil }
        self.pairing = id
    }

    func address(for event: Event) -> String {
        "miandeng://sleep/\(pairing.uuidString.lowercased())/\(event.rawValue)"
    }
    func event(for url: URL) -> Event? {
        guard url.absoluteString.utf8.count < 100 else { return nil }
        return Event.allCases.first { url.absoluteString == address(for: $0) }
    }
    static func expiresAt(started: Date?, now: Date) -> Date? {
        guard let started, started <= now, started.addingTimeInterval(maximumAge) > now else {
            return nil
        }
        return started.addingTimeInterval(maximumAge)
    }
}
