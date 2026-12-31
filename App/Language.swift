import Foundation

/// An app preference only. Never override the Mac's AppleLanguages or reuse a rule key.
enum InterfaceLanguage: String, CaseIterable {
    case system
    case chinese = "zh-Hans"
    case english = "en"

    static let key = "interfaceLanguage.v1"
    static func load(from defaults: UserDefaults = .standard) -> Self {
        Self(rawValue: defaults.string(forKey: key) ?? "") ?? .system
    }
    func save(to defaults: UserDefaults = .standard) {
        if self == .system {
            defaults.removeObject(forKey: Self.key)
        } else {
            defaults.set(rawValue, forKey: Self.key)
        }
    }
    func resolved(preferences: [String] = Locale.preferredLanguages) -> Self {
        guard self == .system else { return self }
        for preference in preferences {
            switch Locale.Language(identifier: preference).languageCode?.identifier {
            case "zh": return .chinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }
}

/// Read the selected localization explicitly. SwiftUI, AppKit menus, alerts and
/// reports then agree even when the user's choice differs from the system.
struct AppStrings {
    let language: InterfaceLanguage
    let locale: Locale
    private let resources: Bundle
    private static let english = bundle(.english)
    private static let chinese = bundle(.chinese)

    private static func bundle(_ language: InterfaceLanguage) -> Bundle {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(language.rawValue + ".lproj"),
            let bundle = Bundle(url: url)
        else { return .main }
        return bundle
    }
    init(_ preference: InterfaceLanguage) {
        let active = preference.resolved()
        language = active
        resources = active == .chinese ? Self.chinese : Self.english
        let region = Locale.current.region?.identifier ?? (active == .chinese ? "CN" : "US")
        locale = Locale(identifier: active.rawValue + "-" + region)
    }
    func callAsFunction(_ key: String, _ argument: String? = nil) -> String {
        // Native Focus keys are also their Chinese translations.
        let missing = "MD-MISSING-TRANSLATION"
        let value = resources.localizedString(forKey: key, value: missing, table: nil)
        let result =
            value == missing ? Self.english.localizedString(forKey: key, value: nil, table: nil) : value
        guard let argument else { return result }
        return result.replacingOccurrences(of: "%@", with: argument)
    }
    func title(_ choice: InterfaceLanguage) -> String { self("language." + choice.rawValue) }
    func mode(_ mode: LightMode) -> String { self("mode." + mode.rawValue) }
    func reason(_ reason: Reason) -> String { self("reason." + reason.rawValue) }
    func detail(_ reading: Reading) -> String? {
        if !reading.diagnostic.isEmpty {
            return self("diagnostic." + reading.diagnostic, reading.firmware)
        }
        return reading.lidEventsUnavailable ? self("diagnostic.lid") : nil
    }
    func schedule(_ w: NightWindow) -> String {
        guard w.enabled else { return self("schedule.hint") }
        guard w.usable else { return self("schedule.invalid") }
        let days: String
        switch w.days {
        case 127: days = self("schedule.every")
        case 31: days = self("schedule.weekdays")
        case 96: days = self("schedule.weekend")
        default:
            let n = w.days.nonzeroBitCount
            days = n == 1 ? self("schedule.once") : self("schedule.days", String(n))
        }
        let end = NightWindow.time(w.end)
        let restore = w.crossesMidnight ? self("schedule.next", end) : end
        return "\(days)  \(NightWindow.time(w.start)) – \(restore)"
    }
}

/// Store a localizable reason rather than an already formatted alert, so
/// changing language also updates errors that are currently on screen.
struct ClientFailure: Error, Sendable {
    let key: String
    let argument: String?
    init(_ key: String, _ code: Int? = nil) {
        self.key = key
        self.argument = code.map(String.init)
    }
    func message(in strings: AppStrings) -> String { strings("failure." + key, argument) }
}
