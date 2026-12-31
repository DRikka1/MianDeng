import Foundation

@main enum LanguageTests {
    static func table(_ language: InterfaceLanguage, name: String) throws -> [String: String] {
        let url = URL(fileURLWithPath: "Resources/\(language.rawValue).lproj/\(name).strings")
        let data = try Data(contentsOf: url)
        let contents = String(decoding: data, as: UTF8.self)
        let dictionary =
            try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: String]
        precondition(dictionary.count == contents.split(separator: "\n").filter { $0.hasPrefix("\"") }.count)
        return dictionary
    }

    static func main() throws {
        let id = "org.miandeng.LanguageTests." + UUID().uuidString
        let prefs = UserDefaults(suiteName: id)!
        defer { prefs.removePersistentDomain(forName: id) }
        let savedRules = try JSONEncoder().encode(Rules())
        prefs.set(savedRules, forKey: "rules.v1")
        let systemLanguages = prefs.stringArray(forKey: "AppleLanguages")
        for choice in [InterfaceLanguage.english, .chinese, .system] {
            choice.save(to: prefs)
            precondition(InterfaceLanguage.load(from: prefs) == choice)
            precondition(prefs.data(forKey: "rules.v1") == savedRules)
            precondition(prefs.stringArray(forKey: "AppleLanguages") == systemLanguages)
        }
        precondition(prefs.object(forKey: InterfaceLanguage.key) == nil)
        prefs.set("invalid", forKey: InterfaceLanguage.key)
        precondition(InterfaceLanguage.load(from: prefs) == .system)
        let system = InterfaceLanguage.system
        precondition(system.resolved(preferences: ["zh-Hans-CN", "en"]) == .chinese)
        precondition(system.resolved(preferences: ["en-GB", "zh"]) == .english)
        precondition(system.resolved(preferences: ["fr", "zh-Hant-HK"]) == .chinese)
        precondition(system.resolved(preferences: ["fr"]) == .english)
        precondition(system.resolved(preferences: []) == .english)
        precondition(InterfaceLanguage.english.resolved(preferences: ["zh"]) == .english)
        precondition(InterfaceLanguage.chinese.resolved(preferences: ["en"]) == .chinese)

        let en = AppStrings(.english)
        let zh = AppStrings(.chinese)
        for name in ["Localizable", "InfoPlist"] {
            let english = try table(.english, name: name)
            let chinese = try table(.chinese, name: name)
            precondition(Set(english.keys) == Set(chinese.keys))
            for (key, text) in english {
                let equivalent = chinese[key]!
                precondition(!text.isEmpty && !equivalent.isEmpty)
                precondition(
                    text.components(separatedBy: "%@").count == equivalent.components(separatedBy: "%@").count)
                if key != "language.zh-Hans" {
                    precondition(!text.unicodeScalars.contains { (0x3400...0x9fff).contains($0.value) }, key)
                }
                if name == "Localizable" {
                    precondition(en(key) == text && zh(key) == equivalent, key)
                }
            }
            print("PASS \(english.count) matching \(name) entries in both languages")
        }
        for t in [en, zh] {
            for choice in InterfaceLanguage.allCases { precondition(!t.title(choice).hasPrefix("language.")) }
            for mode in LightMode.allCases {
                precondition(!t.mode(mode).hasPrefix("mode."))
                precondition(!t("help." + mode.rawValue).hasPrefix("help."))
            }
            for reason in [
                Reason.manualDim, .manualNormal, .focus, .schedule, .both, .beforeSleep, .syncOnOpen, .ordinary,
            ] {
                precondition(!t.reason(reason).hasPrefix("reason."))
            }
            for i in 0...6 {
                precondition(!t("weekday.\(i)").hasPrefix("weekday."))
                precondition(!t("shortDay.\(i)").hasPrefix("shortDay."))
            }
            for code in ["P01", "P02", "P03", "P04", "P05", "F01", "F02", "F03", "H01", "H02", "L01", "L02"] {
                let description = t.detail(Reading(firmware: "3.1.1", diagnostic: code))!
                precondition(!description.hasPrefix("diagnostic.") && !description.contains("%@"))
                if code == "F01" { precondition(description.contains("3.1.1")) }
            }
            precondition(t.detail(Reading()) == nil)
            precondition(t.detail(Reading(lidEventsUnavailable: true)) == t("diagnostic.lid"))
            for kind in InstallFailure.allCases {
                precondition(InstallFailure.parse("failure " + kind.token + " (1)") == kind)
                precondition(!ClientFailure(kind.rawValue).message(in: t).hasPrefix("failure."))
            }
            precondition(InstallFailure.parse("unknown") == .install)
            precondition(ClientFailure("connect", 42).message(in: t).contains("42"))
            let report = Diagnostics.report(Reading(state: .absent), strings: t)
            precondition(report.contains(t("report.firmware")) && report.contains(t("app.name")))
        }
        let overnight = NightWindow(enabled: true)
        precondition(en.schedule(overnight).contains("07:00 next day"))
        precondition(zh.schedule(overnight).contains("次日 07:00"))
        precondition(en.schedule(NightWindow(enabled: true, days: 1)).hasPrefix("1 day a week"))
        precondition(en.schedule(NightWindow(enabled: true, days: 9)).hasPrefix("2 days a week"))
        precondition(en.schedule(NightWindow(enabled: true, days: 31)).hasPrefix("Weekdays"))
        precondition(en.schedule(NightWindow(enabled: true, days: 96)).hasPrefix("Weekends"))
        precondition(en.schedule(NightWindow(enabled: true, start: 720, end: 720)) == en("schedule.invalid"))
        precondition(en.schedule(NightWindow()) == en("schedule.hint"))
        precondition(en("熄灭 MagSafe 指示灯") == "Turn Off the MagSafe Indicator")
        print("PASS language selection, persistence, schedules, diagnostics and helper errors")
    }
}
