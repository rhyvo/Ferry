import Foundation

func runAssistantChatViewTests() {
    checkLookOnlyPins("AssistantChatView.swift", fixture: "assistant-chat")
    checkCountedPins("AssistantChatView.swift", fixture: "assistant-chat")
    checkRewrittenConditions("AssistantChatView.swift")
    checkExactPins("AssistantChatView.swift", fixture: "assistant-chat")
    let code = unindented(repoText("Sources/AssistantChatView.swift"))
    check(code.contains("case .card(let id, let card):\ncardView(id, card)") && code.contains("return Card {\nCardRow(symbol: \"slider.horizontal.3\") {"),
          "a card is drawn on the kit's Card")
}
