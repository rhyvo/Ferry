import Foundation

func runGameSettingsViewTests() {
    let read = { repoText($0) }, fixture = pinFixture, compare = comparePins
    let sheet = read("Sources/GameSettingsView.swift")
    check(!sheet.isEmpty, "read Sources/GameSettingsView.swift")

    var modifiers: [String: [String]] = [:]
    for (file, text) in fixture("Tests/Fixtures/game-settings-behaviour.txt") { modifiers[file, default: []].append(text) }
    check(modifiers.keys.sorted() == ["AssistantChangesView.swift", "GameSettingsView.swift"], "pins for both files")
    for (file, want) in modifiers {
        let source = read("Sources/" + file)
        check(!source.isEmpty, "read Sources/\(file)")
        compare(behaviourModifiers(source), want, "\(file) keeps its behaviour modifiers")
    }

    let pins = fixture("Tests/Fixtures/game-settings-bindings.txt")
    let wantBindings = pins.filter { $0.0 == "binding" }.map(\.1), wantActions = pins.filter { $0.0 == "action" }.map(\.1)
    check(wantBindings.count > 50 && wantActions.count > 25, "the bindings fixture has the bindings and actions")
    compare(bindingExpressions(sheet), wantBindings, "GameSettingsView.swift keeps every binding")
    compare(buttonActions(sheet), wantActions, "GameSettingsView.swift keeps every button's action")

    let settingRow = sheet.components(separatedBy: "struct SettingRow").dropFirst().first?.components(separatedBy: "\n}\n").first ?? ""
    check(settingRow.contains("        if context.applies(key) {\n            CardRowDivider("), "SettingRow shows a row exactly when it applies")
    let wasGated = pins.filter { $0.0 == "applies" }.map(\.1)
    let rows = matches(#"SettingRow\("(\w+)""#, in: sheet)
    let alwaysDrawn: Set<String> = ["engine", "windowsLanguage", "showOnDiscord", "vrHeadset", "vrHeadsetName"]
    check(wasGated.count > 40 && wasGated.filter { $0 != "fpsLimit" } == rows.filter { !alwaysDrawn.contains($0) },
          "the rows that hid on c.applies are the SettingRows: was \(wasGated), now \(rows)")
    check(wasGated.contains("fpsLimit") && sheet.contains(#"if c.applies("fpsLimit") {"#), "FrameLimitPicker keeps its check")
    check(Set(rows).isSuperset(of: alwaysDrawn), "the five rows that always showed are SettingRows")

    let tail = codeOnly(repoText("Tests/Fixtures/game-settings-tail.txt"))
    check(!tail.isEmpty && sheet.contains(tail), "the sheet's bottom bar, handlers and Remove dialog are verbatim")

    for (key, add) in [("arguments", "Add Argument"), ("extraEnv", "Add Variable")] {
        check(unindented(sheet).contains(unindented("""
                    LabeledContent(translated(SettingsCatalog.entry("\(key)")!.title)) {
                        Button { rows.append(Row()) } label: {
                            Label("\(add)", systemImage: "plus.circle")
                        }
                        .buttonStyle(.borderless)
                        .fixedSize()
                    }
                    ForEach(
            """)), "\(key): Add sits on the title line, the rows under it")
    }
    check(!sheet.contains("StackedLabeledContentStyle"), "no label-above-control style left for the lists")
    let picker = sheet.range(of: #"Picker("Page", selection: $tab)"#), page = sheet.range(of: "                CardPage {")
    if let picker, let page, picker.upperBound < page.lowerBound {
        check(sheet[picker.upperBound..<page.lowerBound].contains("                Divider()\n"), "a line between the tab picker and the settings")
    } else { check(false, "the tab picker comes before the page") }

    let views = read("Sources/Views.swift")
    check(!views.contains("struct GameSettingsView") && !views.contains("struct FrameLimitPicker")
          && !views.contains("struct ArgsEditor") && !views.contains("struct EnvEditor") && !views.contains("func settingLabel"),
          "the game sheet's views live in GameSettingsView.swift")

    check(behaviourModifiers(#"x.disabled(a).help("b")"# + "\n.onAppear(perform: f)\n.onReceive(p) { _ in }")
          == [#".disabled(a).help("b")"#, #".help("b")"#, ".onAppear(perform: f)", ".onReceive(p) { _ in }"], "every modifier on a line")
    check(bindingExpressions("Toggle(isOn: Binding(\n  get: { a },\n  set: { b = $0 })) { label }")
          == ["isOn: Binding( get: { a }, set: { b = $0 })"], "a binding over several lines")
    check(buttonActions(#"Button("Go") { go() }"# + "\n" + #"Button { go() } label: { Label("Go", systemImage: "x") }"#)
          == ["{ go() }", "{ go() }"], "an action, either way a button is written")
}
