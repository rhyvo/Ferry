import Foundation

/// A file of the repository. Swift files come as `codeOnly` unless `raw`: the published copy of Sources/ has no comments.
func repoText(_ path: String, raw: Bool = false) -> String {
    let repo = ProcessInfo.processInfo.environment["FERRY_REPO"] ?? "."
    let text = (try? String(contentsOfFile: repo + "/" + path, encoding: .utf8)) ?? ""
    return path.hasSuffix(".swift") && !raw ? codeOnly(text) : text
}

/// Swift code without its comments and empty lines, so a comparison holds with and without them.
func codeOnly(_ text: String) -> String {
    var inBlock = false   // inside a """ string, where // is text
    return text.components(separatedBy: "\n").map { line in
        guard line.contains("//") || line.contains("\"\"\"") else { return line }
        let chars = Array(line)
        var i = 0, inString = false
        while i < chars.count {
            if chars[i...].starts(with: "\"\"\"") { inBlock.toggle(); i += 3; continue }
            if !inBlock {
                if inString, chars[i] == "\\" { i += 2; continue }
                if chars[i] == "\"" { inString.toggle() }
                if !inString, chars[i...].starts(with: "//") {
                    return String(String(chars[..<i]).reversed().drop { $0 == " " }.reversed())
                }
            }
            i += 1
        }
        return line
    }
    .filter { !$0.allSatisfy(\.isWhitespace) }.joined(separator: "\n")
}

func pinFixture(_ path: String) -> [(String, String)] {
    let text = repoText(path)
    check(!text.isEmpty, "read \(path)")
    return text.split(separator: "\n").compactMap { line in
        guard !line.hasPrefix("#"), let colon = line.range(of: ": ") else { return nil }
        return (String(line[..<colon.lowerBound]), String(line[colon.upperBound...]))
    }
}

func comparePins(_ found: [String], _ want: [String], _ what: String) {
    let missing = want.filter { w in want.filter { $0 == w }.count > found.filter { $0 == w }.count }
    let added = found.filter { f in found.filter { $0 == f }.count > want.filter { $0 == f }.count }
    check(found.sorted() == want.sorted(), "\(what); missing: \(Set(missing)); added: \(Set(added))")
}

let lookOnlyExtraModifiers = ["dropDestination", "accessibilityLabel", "contextMenu", "onTapGesture"]

func checkLookOnlyPins(_ file: String, fixture name: String) {
    let source = repoText("Sources/" + file)
    check(!source.isEmpty, "read Sources/\(file)")
    let pins = pinFixture("Tests/Fixtures/\(name)-pins.txt")
    func want(_ section: String) -> [String] { pins.filter { $0.0 == section }.map(\.1) }
    check(!want("modifier").isEmpty && !want("action").isEmpty, "\(name)-pins.txt has modifiers and actions")
    comparePins(behaviourModifiers(source, extra: lookOnlyExtraModifiers), want("modifier"), "\(file) keeps its behaviour modifiers")
    comparePins(bindingExpressions(source), want("binding"), "\(file) keeps every binding")
    comparePins(buttonActions(source), want("action"), "\(file) keeps every button's action")
    let blocks = repoText("Tests/Fixtures/\(name)-verbatim.txt").components(separatedBy: "\n#----\n").dropFirst()
    check(blocks.count > 3, "read Tests/Fixtures/\(name)-verbatim.txt")
    let code = unindented(source)
    for block in blocks {
        let pinned = unindented(codeOnly(block))
        check(pinned.isEmpty || code.contains(pinned), "\(file) keeps verbatim: \(block.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))")
    }
}

func unindented(_ text: String) -> String {
    text.components(separatedBy: "\n").map { String($0.drop { $0 == " " || $0 == "\t" }) }.joined(separator: "\n")
        .trimmingCharacters(in: .newlines)
}

func behaviourModifiers(_ source: String, extra: [String] = []) -> [String] {
    let names = (["disabled", "onChange", "onAppear", "onDisappear", "onReceive", "onSubmit", "task", "sheet", "alert",
                  "confirmationDialog", "popover", "fileImporter", "help", "keyboardShortcut", "id"] + extra).joined(separator: "|")
    guard let re = try? NSRegularExpression(pattern: #"\.(?:"# + names + #")\b\s*[({]"#) else { return [] }
    var found: [String] = []
    for line in source.components(separatedBy: "\n") {
        let ns = line as NSString
        for m in re.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
            found.append(ns.substring(from: m.range.location).trimmingCharacters(in: .whitespaces))
        }
    }
    return found
}

func bindingExpressions(_ source: String) -> [String] {
    var found: [String] = []
    let chars = Array(source)
    func isArgument(_ start: Int) -> Bool {
        var i = start - 1
        while i >= 0, chars[i] == " " || chars[i] == "\n" { i -= 1 }
        return i >= 0 && (chars[i] == "(" || chars[i] == ",")
    }
    for label in ["isOn: ", "selection: ", "text: "] {
        for start in matchStarts(label, in: chars) where isArgument(start) {
            found.append(collapse(String(chars[start..<argumentEnd(chars, from: start + label.count)])))
        }
    }
    for start in matchStarts("Binding(", in: chars) where start == 0 || !chars[start - 1].isLetter {
        let before = String(chars[max(0, start - 12)..<start])
        if ["isOn: ", "selection: ", "text: "].contains(where: { before.hasSuffix($0) }) { continue }
        found.append(collapse(String(chars[start...closing(chars, from: start + 7)])))
    }
    return found
}

func buttonActions(_ source: String) -> [String] {
    var found: [String] = []
    let chars = Array(source)
    for start in matchStarts("Button", in: chars) where start == 0 || !(chars[start - 1].isLetter || chars[start - 1] == ".") {
        var i = start + 6
        guard i < chars.count, chars[i] == "(" || chars[i] == " " else { continue }
        if chars[i] == "(" {
            let end = closing(chars, from: i)
            if let a = matchStarts("action: ", in: Array(chars[i...end])).first.map({ $0 + i }) {
                found.append(collapse(String(chars[a..<argumentEnd(chars, from: a + 8)])))
                continue
            }
            i = end + 1
        }
        while i < chars.count, chars[i] == " " { i += 1 }
        guard i < chars.count, chars[i] == "{" else { continue }
        found.append(collapse(String(chars[i...closing(chars, from: i)])))
    }
    return found
}

func matches(_ pattern: String, in source: String) -> [String] {
    guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
    let ns = source as NSString
    return re.matches(in: source, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
}

private func matchStarts(_ needle: String, in chars: [Character]) -> [Int] {
    let n = Array(needle)
    guard let first = n.first, chars.count >= n.count else { return [] }
    return (0...(chars.count - n.count)).filter { i in chars[i] == first && chars[i..<(i + n.count)].elementsEqual(n) }
}

private func argumentEnd(_ chars: [Character], from: Int) -> Int {
    var depth = 0, i = from
    while i < chars.count {
        switch chars[i] {
        case "(", "[", "{": depth += 1
        case ")", "]", "}": if depth == 0 { return i }; depth -= 1
        case ",": if depth == 0 { return i }
        default: break
        }
        i += 1
    }
    return i
}

private func closing(_ chars: [Character], from: Int) -> Int {
    var depth = 0, i = from
    while i < chars.count {
        if "([{".contains(chars[i]) { depth += 1 }
        if ")]}".contains(chars[i]) { depth -= 1; if depth == 0 { return i } }
        i += 1
    }
    return chars.count - 1
}

private func collapse(_ s: String) -> String {
    s.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).joined(separator: " ")
}

func checkCountedPins(_ file: String, fixture name: String) {
    let code = unindented(repoText("Sources/" + file))
    let blocks = repoText("Tests/Fixtures/\(name)-counted.txt").components(separatedBy: "\n#----\n").dropFirst()
    check(blocks.count > 3, "read Tests/Fixtures/\(name)-counted.txt")
    for block in blocks {
        var lines = block.components(separatedBy: "\n")
        guard let want = Int(lines.removeFirst()) else { check(false, "\(name)-counted.txt: each block starts with its count"); continue }
        let text = unindented(codeOnly(lines.joined(separator: "\n")))
        let found = code.components(separatedBy: text).count - 1
        check(!text.isEmpty && found >= want, "\(file) keeps \(want)× (has \(found)×): \(text.prefix(160))")
    }
}

func checkExactPins(_ file: String, fixture name: String) {
    let source = repoText("Sources/" + file)
    let blocks = repoText("Tests/Fixtures/\(name)-exact.txt").components(separatedBy: "\n#----\n").dropFirst()
    check(!blocks.isEmpty, "read Tests/Fixtures/\(name)-exact.txt")
    for block in blocks {
        let text = codeOnly(block)
        check(!text.isEmpty && source.contains(text), "\(file) keeps exactly: \(text.prefix(160))")
    }
}

func checkRewrittenConditions(_ file: String) {
    let code = unindented(repoText("Sources/" + file)).components(separatedBy: "\n")
    let lines = pinFixture("Tests/Fixtures/r5-conditions.txt").filter { $0.0 == file }.map(\.1)
    for line in lines { check(code.contains(line), "\(file) keeps its rewritten condition: \(line.prefix(160))") }
}
