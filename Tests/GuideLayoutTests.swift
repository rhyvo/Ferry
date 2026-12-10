import Foundation

func runGuideLayoutTests() {
    func body(_ path: String) -> String {
        let text = repoText("Knowledge/" + path)
        let parts = text.components(separatedBy: "\n---\n")
        check(parts.count >= 2, "read Knowledge/\(path)")
        return parts.dropFirst().joined(separator: "\n---\n")
    }
    func cards(_ s: GuideLayout.Section) -> [[GuideLayout.Entry]] {
        s.blocks.compactMap { if case .card(let e) = $0 { return e } else { return nil } }
    }
    func notes(_ s: GuideLayout.Section) -> [String] {
        s.blocks.compactMap { if case .note(let t, _) = $0 { return t } else { return nil } }
    }
    func steps(_ entries: [GuideLayout.Entry]) -> [Int] {
        entries.compactMap { if case .step(let n, _, _) = $0 { return n } else { return nil } }
    }

    if let g = GuideLayout.parse(body("how-it-works/installing-microsoft-gdk-games.md")) {
        check(g.intro.hasPrefix("Games from the Xbox app") && g.intro.contains("\"Microsoft GDK\""), "xbox guide: intro")
        check(g.sections.map { $0.title ?? "" } == ["What you need", "Part 1: on Windows", "Part 2: move it to the Mac", "Part 3: on the Mac",
                                                    "Part 4: sign in to Xbox (for online play)", "Bringing your saves", "If something goes wrong"],
              "xbox guide: its sections, in order")
        check(g.sections.map { cards($0).count } == [1, 1, 1, 1, 1, 1, 1], "xbox guide: one card per section")
        check(g.sections.dropFirst().prefix(4).map { cards($0).first.map(steps) ?? [] } == [[1, 2, 3, 4, 5], [6], [7, 8, 9, 10], [11, 12, 13]],
              "xbox guide: the parts' steps, numbered 1 to 13")
        check(cards(g.sections[0]).first?.count == 3 && cards(g.sections[5]).first?.count == 2 && cards(g.sections[6]).first?.count == 3,
              "xbox guide: 3 things needed, 2 kinds of saves, 3 problems")
        check(notes(g.sections[5]) == ["Engine: leave it on Automatic."], "xbox guide: the engine line is a note")
        if case .step(2, "Open File Explorer and go to C:\\XboxGames\\<game name>\\Content.", let details)? = cards(g.sections[1]).first?[1] {
            check(details.count == 2 && details[0].contains("Manage ▸ Files ▸ Browse") && details[1].contains("MicrosoftGame.config"),
                  "xbox guide: step 2's indented lines are its detail")
        } else {
            check(false, "xbox guide: step 2 keeps its path as its title")
        }
        if case .step(11, "In the game, click Sign In.", ["A small window shows a code."])? = cards(g.sections[4]).first?.first {} else {
            check(false, "xbox guide: a step's first sentence is its title, the rest its detail")
        }
        if case .row("The game doesn't reach its menu", "Set the engine to Automatic and start it again.")? = cards(g.sections[6]).first?.first {} else {
            check(false, "xbox guide: a problem is the row's title, its fix the detail")
        }
        let all = g.sections.flatMap(cards).flatMap { $0 }.map { entry -> String in
            switch entry {
            case .step(_, let t, let d): return ([t] + d).joined(separator: " ")
            case .row(let t, let d): return t + " " + (d ?? "")
            }
        }.joined(separator: " ")
        for fact in ["exFAT", "still protected", "microsoft.com/link", "Show Files in Finder", "+ ▸ Add Xbox PC Game…", "Add and Play",
                     "\"Microsoft GDK game\"", "Tools & Saves ▸ Xbox ▸ Sign Out", "controller support", "private file"] {
            check(all.contains(fact), "xbox guide's steps keep: \(fact)")
        }
    } else {
        check(false, "the Xbox guide has the shape GuideLayout reads")
    }

    let xboxGuide = repoText("Knowledge/how-it-works/installing-microsoft-gdk-games.md")
    check(!xboxGuide.contains("Always Allow") && !xboxGuide.contains("Keychain") && !xboxGuide.contains("password prompt"),
          "xbox guide: no Keychain password prompt")

    if let g = GuideLayout.parse(body("how-it-works/windows-vm-utm.md")) {
        check(g.intro.hasPrefix("No Windows PC?"), "utm guide: intro")
        check(g.sections.map { $0.title ?? "" } == ["What you need", "Set up Windows in UTM", "Get the game"], "utm guide: its sections")
        check(cards(g.sections[0]).first?.count == 3, "utm guide: 3 things needed")
        check(cards(g.sections[1]).first.map(steps) == [1, 2, 3, 4, 5] && cards(g.sections[2]).first.map(steps) == [6, 7, 8, 9, 10],
              "utm guide: steps 1–5 and 6–10")
        check(notes(g.sections[2]).count == 1, "utm guide: the closing line is a note")
    } else {
        check(false, "the UTM guide has the shape GuideLayout reads")
    }

    if let g = GuideLayout.parse(GDKGame.copySteps) {
        check(g.sections.count == 1 && g.sections[0].title == nil && cards(g.sections[0]).first.map(steps) == [1, 2, 3, 4, 5],
              "copySteps: five steps in one card")
    } else {
        check(false, "copySteps has the shape GuideLayout reads")
    }

    check(GuideLayout.parse("Just a paragraph.\nAnd another one.") == nil, "paragraphs only: nil")
    check(GuideLayout.parse("") == nil, "empty: nil")
    check(GuideLayout.parse("Steps:\n   an indented line with no step above it") == nil, "a stray indented line: nil")
    check(GuideLayout.parse("Part 2 of the story\n1. One.") != nil && GuideLayout.parse("Part 2 of the story\n1. One.")?.intro == "Part 2 of the story",
          "\"Part\" without a number and colon isn't a heading")
    check(GuideLayout.firstSentence("Go to C:\\XboxGames\\<game name>\\Content. Then wait.").0 == "Go to C:\\XboxGames\\<game name>\\Content.",
          "first sentence ends before a capital")
    check(GuideLayout.firstSentence("Download it (the .iso file) from getutm.app. and more").1 == nil, "no capital after: one sentence")

    check(GuideLayout.symbol(forRow: "The game") == "gamecontroller" && GuideLayout.symbol(forRow: "A Windows PC") == "desktopcomputer"
          && GuideLayout.symbol(forRow: "A way to move a big file") == "externaldrive" && GuideLayout.symbol(forRow: "UTM") == "macwindow"
          && GuideLayout.symbol(forRow: "The game doesn't reach its menu") == "exclamationmark.triangle"
          && GuideLayout.symbol(forRow: "Something else") == "info.circle", "row symbols")
}
