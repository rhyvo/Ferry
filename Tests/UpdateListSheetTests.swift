import Foundation

func runUpdateListSheetTests() {
    checkLookOnlyPins("UpdateListSheet.swift", fixture: "update-list")
    checkCountedPins("UpdateListSheet.swift", fixture: "update-list")
    checkRewrittenConditions("UpdateListSheet.swift")
    let code = unindented(repoText("Sources/UpdateListSheet.swift"))
    check(code.contains("if let secondary { Button(secondary, role: .cancel) { dismiss() } }\nButton(primary) { dismiss(); action() }\n.keyboardShortcut(.defaultAction)"),
          "the sheet's buttons")
}
