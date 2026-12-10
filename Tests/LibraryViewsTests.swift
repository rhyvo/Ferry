import Foundation

func runLibraryViewsTests() {
    checkLookOnlyPins("Views.swift", fixture: "library")
    checkCountedPins("Views.swift", fixture: "library")
    checkRewrittenConditions("Views.swift")
    checkExactPins("Views.swift", fixture: "library")
    let code = unindented(repoText("Sources/Views.swift"))
    check(code.contains("let state = model.setupSteps[step] ?? .pending\nChecklistStep(number: number(step), done: state == .done, title: step.title, caption: step.detail,\nmark: state == .pending ? nil : AnyView(stateIcon(state)))"),
          "setup's steps show their state")
    check(code.contains("Banner(symbol: \"externaldrive.badge.exclamationmark\", kind: full ? .problem : .attention,")
          && code.components(separatedBy: "Banner(symbol: \"sparkles\", kind: .neutral,").count - 1 == 3, "the banners' colours")
}
