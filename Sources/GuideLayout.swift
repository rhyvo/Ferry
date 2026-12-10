import Foundation

struct GuideLayout: Equatable {
    enum Entry: Equatable {
        case step(number: Int, title: String, details: [String])
        case row(title: String, detail: String?)
    }

    enum Block: Equatable {
        case card([Entry])
        case note(title: String, text: String?)
    }

    struct Section: Equatable {
        var title: String?
        var blocks: [Block]
    }

    var intro: String
    var sections: [Section]

    static func parse(_ text: String) -> GuideLayout? {
        var intro: [String] = []
        var sections: [Section] = []

        func add(_ entry: Entry) {
            if sections.isEmpty { sections.append(Section(title: nil, blocks: [])) }
            let s = sections.count - 1
            if case .card(let entries)? = sections[s].blocks.last {
                sections[s].blocks[sections[s].blocks.count - 1] = .card(entries + [entry])
            } else {
                sections[s].blocks.append(.card([entry]))
            }
        }

        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if raw.first == " " || raw.first == "\t" {
                guard let s = sections.indices.last, case .card(var entries)? = sections[s].blocks.last,
                      case .step(let n, let title, let details)? = entries.last else { return nil }
                entries[entries.count - 1] = .step(number: n, title: title, details: details + [line])
                sections[s].blocks[sections[s].blocks.count - 1] = .card(entries)
            } else if line.hasPrefix("- ") {
                let item = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if let colon = item.range(of: ": ") {
                    let detail = String(item[colon.upperBound...])
                    add(.row(title: String(item[..<colon.lowerBound]), detail: detail.prefix(1).uppercased() + detail.dropFirst()))
                } else {
                    add(.row(title: item, detail: nil))
                }
            } else if let (number, rest) = numbered(line) {
                let (title, more) = firstSentence(rest)
                add(.step(number: number, title: title, details: more.map { [$0] } ?? []))
            } else if isHeading(line) {
                sections.append(Section(title: line.hasSuffix(":") ? String(line.dropLast()) : line, blocks: []))
            } else if sections.isEmpty {
                intro.append(line)
            } else {
                let (title, more) = firstSentence(line)
                sections[sections.count - 1].blocks.append(.note(title: title, text: more))
            }
        }
        let hasCards = sections.contains { $0.blocks.contains { if case .card = $0 { return true } else { return false } } }
        return hasCards ? GuideLayout(intro: intro.joined(separator: " "), sections: sections) : nil
    }

    private static func isHeading(_ line: String) -> Bool {
        if line.hasSuffix(":") { return true }
        guard line.hasPrefix("Part ") else { return false }
        let rest = line.dropFirst(5)
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        return !digits.isEmpty && rest.dropFirst(digits.count).hasPrefix(":")
    }

    private static func numbered(_ line: String) -> (Int, String)? {
        let digits = line.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, let n = Int(digits), line.dropFirst(digits.count).hasPrefix(". ") else { return nil }
        return (n, String(line.dropFirst(digits.count + 2)).trimmingCharacters(in: .whitespaces))
    }

    static func firstSentence(_ text: String) -> (String, String?) {
        var from = text.startIndex
        while let stop = text.range(of: ". ", range: from..<text.endIndex) {
            if stop.upperBound < text.endIndex, text[stop.upperBound].isUppercase {
                return (String(text[..<stop.lowerBound]) + ".", String(text[stop.upperBound...]))
            }
            from = stop.upperBound
        }
        return (text, nil)
    }

    static func symbol(forRow title: String) -> String {
        let t = title.lowercased()
        return rowSymbols.first { t.contains($0.word) }?.symbol ?? "info.circle"
    }

    private static let rowSymbols: [(word: String, symbol: String)] = [
        ("utm", "macwindow"), ("windows 11", "opticaldisc"), ("disk space", "internaldrive"), ("windows pc", "desktopcomputer"),
        ("move", "externaldrive"), ("online", "icloud"), ("saves", "doc.on.doc"), ("sign out", "rectangle.portrait.and.arrow.right"),
        ("update", "arrow.triangle.2.circlepath"), ("doesn't", "exclamationmark.triangle"), ("game", "gamecontroller"),
    ]
}
