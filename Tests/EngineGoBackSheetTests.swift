import Foundation

func runEngineGoBackSheetTests() {
    checkLookOnlyPins("EngineGoBack.swift", fixture: "go-back")
    checkCountedPins("EngineGoBack.swift", fixture: "go-back")
    checkRewrittenConditions("EngineGoBack.swift")
    let code = unindented(repoText("Sources/EngineGoBack.swift"))
    check(code.contains("List(releases, selection: $selection) { release in") && code.contains("if skipped.contains(release.tag) {\nBadge(String(localized: \"Skipped\"), kind: .neutral)\n}"),
          "the list of releases picks one, Skipped ones marked")
}
