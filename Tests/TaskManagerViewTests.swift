import Foundation

func runTaskManagerViewTests() {
    checkLookOnlyPins("TaskManagerView.swift", fixture: "task-manager")
    let source = repoText("Sources/TaskManagerView.swift")
    check(source.contains("let status = summary(shown: processes.count - hidden, hidden: hidden)")
          && source.contains("TaskSummary.of(programs: shown, background: hidden, memoryBytes: total, gpuPercent: gpuDevice)")
          && !source.contains("func footer("), "the status card says what the footer said")
    check(unindented(source).contains("status: status) {\nif visible.count >= 2 {\nButton { confirmEndEverything = true } label: { Label(\"End Everything…\", systemImage: \"xmark.circle\") }\n.help(\"End every Windows program Ferry is running\")\n}"),
          "End Everything… is gated on two or more groups")
    check(!source.contains("List {") && !source.contains("Section {")
          && unindented(source).contains("ForEach(visible) { group in\nCard {\nheader(group)\n.padding(.horizontal, FerryUI.rowHorizontal)")
          && unindented(source).contains("ForEach(group.shown) { p in\nCardDivider(inset: FerryUI.rowHorizontal)\nCardRow { row(p, owner: group.id) }")
          && source.contains(".padding(.leading, FerryUI.padding + FerryUI.rowHorizontal)"),
          "each environment is a card of its programs, the columns over them")
    check(unindented(source).contains("Picker(\"Page\", selection: $tab) {\nText(\"Programs\").tag(Tab.programs)\nText(\"Performance\").tag(Tab.performance)\n}")
          && unindented(source).contains("case .programs: TaskManagerView()\ncase .performance:\nDivider().padding(.top, FerryUI.padding)\nPerformanceView()"),
          "Task Manager has Programs and Performance tabs")
    check(repoText("Sources/FerryApp.swift").contains("Window(\"Task Manager\", id: \"taskManager\") {\n            TaskManagerWindow()"),
          "the Task Manager window shows the tabs")
}
