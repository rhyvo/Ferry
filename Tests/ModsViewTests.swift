import Foundation

func runModsViewTests() {
    checkLookOnlyPins("ModsView.swift", fixture: "mods")
    checkCountedPins("ModsView.swift", fixture: "mods")
    checkRewrittenConditions("ModsView.swift")
    let code = unindented(repoText("Sources/ModsView.swift"))
    check(code.contains("if !r.detail.isEmpty {\n// A PCGamingWiki fix's text is its instructions: a few lines, with More for the rest.\nModInstructions(text: r.detail, lines: r.reviewed ? 4 : 3)\n}")
          && code.contains("@State private var expanded = ModInstructions.startsExpanded")
          && code.contains("if cut && !expanded {\nButton(\"More\") { expanded = true }")
          && code.contains("#else\nprivate static let startsExpanded = false\n#endif"), "a result's text opens with More")
    check(code.contains("if r.reviewed {\nBadge(String(localized: \"Recommended fix\"), color: Theme.tint(stored) ?? .accentColor)\n} else {\nBadge(String(localized: \"Not reviewed by PCGamingWiki\"), kind: .attention)\n}"),
          "the results' badges")
}
