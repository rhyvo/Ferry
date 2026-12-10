import Foundation

func runModConfirmViewTests() {
    checkLookOnlyPins("ModConfirmView.swift", fixture: "mod-confirm")
    checkCountedPins("ModConfirmView.swift", fixture: "mod-confirm")
    checkRewrittenConditions("ModConfirmView.swift")
    let code = unindented(repoText("Sources/ModConfirmView.swift"))
    check(code.contains("if item.unreviewed {\nBadge(String(localized: \"Not reviewed by PCGamingWiki\"), kind: .attention)\n}"),
          "an unreviewed mod still says so")
}
