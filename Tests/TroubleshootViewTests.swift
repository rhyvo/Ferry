import Foundation

func runTroubleshootViewTests() {
    checkLookOnlyPins("Troubleshoot.swift", fixture: "troubleshoot")
    let source = repoText("Sources/Troubleshoot.swift")
    check(source.components(separatedBy: "stepCard(stepIcon(s, g), title: s.").count - 1 == 5
          && source.contains("stepCard(findingIcon(f, g), title: f.title, detail: f.detail) {"), "every step and finding is a card")

    check(buttonActions("Button(action: action) {\n    Text(\"Go\")\n}") == ["action: action"], "Button(action:) gives its action")
    check(unindented("    a\n        b\n") == "a\nb", "a block's indentation doesn't count")
}
