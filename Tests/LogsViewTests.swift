import Foundation

func runLogsViewTests() {
    checkLookOnlyPins("LogsView.swift", fixture: "logs")
    let code = unindented(repoText("Sources/LogsView.swift"))
    check(code.contains("} label: { Label(\"Copy\", systemImage: \"doc.on.doc\") }\n.help(\"Copy the lines shown, for a bug report or a forum post\")\n.disabled(shown.isEmpty)"),
          "Copy carries .disabled(shown.isEmpty)")
}
