import Foundation

func runAnalyzerViewTests() {
    checkLookOnlyPins("AnalyzerView.swift", fixture: "analyzer")
    let code = unindented(repoText("Sources/AnalyzerView.swift"))
    check(code.contains("Button { analyzer.add(play: false) } label: { Label(\"Add to Ferry\", systemImage: \"plus\") }\n.disabled(!canAdd(report))")
          && code.contains("Button { analyzer.add(play: true) } label: { Label(\"Add and Play\", systemImage: \"play.fill\") }\n.buttonStyle(.borderedProminent)\n.disabled(!canAdd(report))"),
          "Add to Ferry and Add and Play each carry .disabled(!canAdd(report))")
}
