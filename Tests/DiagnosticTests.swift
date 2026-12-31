import Foundation

@main enum DiagnosticTests {
    static func main() {
        let value = Reading(
            state: .portIssue, reason: .focus, firmware: "3.2.0", port: "AppleTCControllerType11",
            diagnostic: "P03", lidEventsUnavailable: true, lidClosed: true, event: "private-event")
        let report = Diagnostics.report(value)
        precondition(report.contains("AppleTCControllerType11") && report.contains("3.2.0"))
        precondition(report.contains("P03") && report.contains("portIssue"))
        precondition(report.contains("macOS ") && report.components(separatedBy: "\n").count == 5)
        for excluded in ["private", "focus", "专注", "合盖", "miandeng://", "/Users/"] {
            precondition(!report.contains(excluded))
        }
        var same = value
        same.event = "verify"
        same.timestamp.addTimeInterval(0.5)
        same.request += 1
        precondition(same.hasSameOutput(as: value))
        same.lidClosed.toggle()
        precondition(!same.hasSameOutput(as: value))
        print("PASS diagnostic fields, privacy and duplicate reading suppression")
    }
}
