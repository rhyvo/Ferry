import Foundation

func runXboxGameViewTests() {
    checkLookOnlyPins("XboxGameView.swift", fixture: "xbox")
    checkCountedPins("XboxGameView.swift", fixture: "xbox")
    checkRewrittenConditions("XboxGameView.swift")
}
