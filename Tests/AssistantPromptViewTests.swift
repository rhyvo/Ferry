import Foundation

func runAssistantPromptViewTests() {
    checkLookOnlyPins("AssistantPromptView.swift", fixture: "assistant-prompt")
    checkCountedPins("AssistantPromptView.swift", fixture: "assistant-prompt")
    checkRewrittenConditions("AssistantPromptView.swift")
    let code = unindented(repoText("Sources/AssistantPromptView.swift"))
    check(!code.contains(".keyboardShortcut(.defaultAction)")
          && code.contains("Button(prompt.allow) { answer(true) }\n}\n.disabled(!ready)"), "Allow is never the default and waits")
}
