import Foundation

func runControllerViewTests() {
    checkLookOnlyPins("Controller.swift", fixture: "controller")
    checkCountedPins("Controller.swift", fixture: "controller")
    checkRewrittenConditions("Controller.swift")
    checkExactPins("Controller.swift", fixture: "controller")
    let code = unindented(repoText("Sources/Controller.swift"))
    check(!code.contains("GroupBox(") && !code.contains("StatusDot(") && !code.contains("statusKind")
          && !code.contains("Image(systemName: \"gamecontroller\").foregroundStyle")
          && code.contains("Text(status).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)\n.multilineTextAlignment(.center)\n.frame(width: 320)"),
          "the groups are cards; the status line says what it said, as plain centred text")
    check(!code.contains(".frame(width: 186)") && code.contains("return ViewThatFits(in: .horizontal) {"),
          "the stick picker isn't squeezed into a fixed width")
}
