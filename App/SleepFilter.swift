#if !MD_SHORTCUT_FOCUS
    import AppIntents
    import Foundation

    // macOS passes a populated parameter on entry and the empty instance on exit.
    // No access to the user's notifications or Focus database is necessary.
    struct SleepLightFilter: SetFocusFilterIntent {
        static let title: LocalizedStringResource = "熄灭 MagSafe 指示灯"
        static let description = IntentDescription("添加到“睡眠”专注模式。开启时熄灯，结束后恢复自动规则。")
        @Parameter(title: "熄灭指示灯")
        var dim: Bool?

        var displayRepresentation: DisplayRepresentation {
            dim == true
                ? DisplayRepresentation(title: "熄灭 MagSafe 指示灯") : DisplayRepresentation(title: "使用眠灯的自动规则")
        }
        static func suggestedFocusFilters(for context: FocusFilterSuggestionContext) async -> [SleepLightFilter]
        {
            let filter = SleepLightFilter()
            filter.dim = true
            return [filter]
        }
        @MainActor func perform() async throws -> some IntentResult {
            let model = LampModel.shared
            model.start()
            model.acceptFocus(dim == true)
            return .result()
        }
    }
#endif
