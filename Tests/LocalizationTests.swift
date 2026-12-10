import Foundation

func localizationPlaceholders(_ text: String) -> [String] {
    let pattern = try! NSRegularExpression(pattern: "%(?:([0-9]+)\\$)?(@|lld|llu|ld|lu|lf|d|u|f|%)")
    var next = 1
    var out: [String] = []
    for m in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
        let type = String(text[Range(m.range(at: 2), in: text)!])
        if type == "%" { continue }
        if let r = Range(m.range(at: 1), in: text) { out.append(text[r] + type) } else { out.append("\(next)\(type)"); next += 1 }
    }
    return out.sorted()
}

func strayFormatSpecifiers(_ text: String) -> [String] {
    let placeholder = try! NSRegularExpression(pattern: "%(?:([0-9]+)\\$)?(@|lld|llu|ld|lu|lf|d|u|f|%)")
    let masked = placeholder.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
    let stray = try! NSRegularExpression(pattern: "%[-+#0']*[0-9]*(?:\\.[0-9]+)?(?:hh|h|ll|l|q|L|z|t|j)?[diouxXeEfFgGaAcsSpnC@]")
    return stray.matches(in: masked, range: NSRange(masked.startIndex..., in: masked)).map { String(masked[Range($0.range, in: masked)!]) }.sorted()
}

private func numbered(_ text: String) -> Bool {
    let all = (try! NSRegularExpression(pattern: "%(?!%)(?:[0-9]+\\$)?(@|lld|llu|ld|lu|lf|d|u|f)"))
        .numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    let positional = (try! NSRegularExpression(pattern: "%[0-9]+\\$(@|lld|llu|ld|lu|lf|d|u|f)"))
        .numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    return all == positional
}

func hardCodedUIText(in source: String) -> [String] {
    let sinks = #"(?:\b(?:errorMessage|noticeMessage|status|task|working|problem|setupMessage|keyMessage|listError)\s*=\s*"#
        + #"|(?:panel\.message|panel\.prompt|\.messageText|\.informativeText)\s*=\s*"#
        + #"|\b(?:FerryError|Notice|NoticeLink)\((?:title:\s*)?|addButton\(withTitle:\s*|(?<![A-Za-z0-9_])\.info\(|\breport\("#
        + #"|\b(?:SectionHeading|Badge)\(|\bInfoButton\(text:\s*"#
        + #"|\b(?:StatusCard|ChecklistStep|ChecklistSubStep|Banner|SectionHeading)\((?:[^"\n]|"(?:[^"\\\n]|\\.)*")*?\b(?:title|caption|info|text):\s*)"#
    let literal = try! NSRegularExpression(pattern: sinks + #""((?:[^"\\\n]|\\.)*)""#)
    let interpolation = try! NSRegularExpression(pattern: #"\\\((?:[^()]|\([^()]*\))*\)"#)
    let words = try! NSRegularExpression(pattern: "[A-Za-z']{2,}[^A-Za-z']+[A-Za-z']{2,}")
    var out: [String] = []
    for m in literal.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
        let text = String(source[Range(m.range(at: 1), in: source)!])
        let bare = interpolation.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
        guard words.firstMatch(in: bare, range: NSRange(bare.startIndex..., in: bare)) != nil else { continue }
        let line = source[..<Range(m.range, in: source)!.lowerBound].filter { $0 == "\n" }.count + 1
        out.append("\(line): “\(text.prefix(60))”")
    }
    return out
}

struct PluralEntry {
    var categories: [String: String]
    var counters: Set<String>
}

let pluralCategories: Set<String> = ["zero", "one", "two", "few", "many", "other"]

let requiredPluralCategories: [String: Set<String>] = [
    "en": ["one", "other"], "de": ["one", "other"], "nl": ["one", "other"], "es": ["one", "other"], "it": ["one", "other"],
    "fr": ["one", "other"], "pt-BR": ["one", "other"], "pt-PT": ["one", "other"], "tr": ["one", "other"], "hi": ["one", "other"],
    "ru": ["one", "few", "many", "other"], "uk": ["one", "few", "many", "other"], "pl": ["one", "few", "many", "other"],
    "ar": ["zero", "one", "two", "few", "many", "other"],
]

func readPlurals(_ dict: [String: Any], problems: inout [String]) -> [String: PluralEntry] {
    var out: [String: PluralEntry] = [:]
    let token = try! NSRegularExpression(pattern: "%(?:([0-9]+)\\$)?(#@([A-Za-z0-9_]+)@|@|lld|llu|ld|lu|lf|d|u|f)")
    for (key, any) in dict {
        guard let entry = any as? [String: Any], let format = entry["NSStringLocalizedFormatKey"] as? String else {
            problems.append("“\(key)” has no NSStringLocalizedFormatKey"); continue
        }
        var next = 1
        var counters = Set<String>()
        var variables: [(range: Range<String.Index>, name: String)] = []
        for m in token.matches(in: format, range: NSRange(format.startIndex..., in: format)) {
            let number = Range(m.range(at: 1), in: format).map { String(format[$0]) } ?? { defer { next += 1 }; return String(next) }()
            if let name = Range(m.range(at: 3), in: format) {
                variables.append((Range(m.range, in: format)!, String(format[name]))); counters.insert(number)
            }
        }
        if variables.isEmpty { problems.append("“\(key)” has no %#@variable@ in its format"); continue }
        var categories: [String: String] = [:]
        var perVariable: [[String: String]] = []
        for v in variables {
            guard let def = entry[v.name] as? [String: Any],
                  def["NSStringFormatSpecTypeKey"] as? String == "NSStringPluralRuleType",
                  def["NSStringFormatValueTypeKey"] is String else {
                problems.append("“\(key)”: \(v.name) isn't a plural rule with a value type"); perVariable.append([:]); continue
            }
            var variants: [String: String] = [:]
            for (category, text) in def where !category.hasPrefix("NSString") {
                guard pluralCategories.contains(category), let text = text as? String else {
                    problems.append("“\(key)”: \(v.name) has “\(category)”, which isn't a plural category"); continue
                }
                variants[category] = text
            }
            if variants["other"] == nil { problems.append("“\(key)”: \(v.name) has no “other”") }
            perVariable.append(variants)
        }
        let names = Set(perVariable.flatMap { $0.keys })
        for category in names {
            var text = format
            for (i, v) in variables.enumerated().reversed() {
                text.replaceSubrange(v.range, with: perVariable[i][category] ?? perVariable[i]["other"] ?? "")
            }
            categories[category] = text
        }
        out[key] = PluralEntry(categories: categories, counters: counters)
    }
    return out
}

func runLocalizationTests() {
    let fm = FileManager.default
    let repo = URL(fileURLWithPath: ProcessInfo.processInfo.environment["FERRY_REPO"] ?? fm.currentDirectoryPath)
    let resources = repo.appendingPathComponent("Resources")
    let languages = ((try? fm.contentsOfDirectory(atPath: resources.path)) ?? []).filter { $0.hasSuffix(".lproj") }.sorted()
    check(languages.contains("en.lproj"), "Resources/en.lproj exists")

    func table(_ language: String, _ name: String) -> [String: String]? {
        NSDictionary(contentsOf: resources.appendingPathComponent(language).appendingPathComponent(name)) as? [String: String]
    }
    func sample(_ keys: Set<String>) -> String { keys.sorted().prefix(5).map { "“\($0)”" }.joined(separator: ", ") }

    for name in ["Localizable.strings", "InfoPlist.strings"] {
        guard let en = table("en.lproj", name) else { check(false, "en.lproj/\(name) reads"); continue }
        check(!en.isEmpty, "en.lproj/\(name) isn't empty")
        for (key, value) in en {
            check(localizationPlaceholders(value) == localizationPlaceholders(key), "en.lproj/\(name): “\(value)” has the placeholders of its key")
        }
        for language in languages where language != "en.lproj" {
            guard let other = table(language, name) else { check(false, "\(language)/\(name) reads"); continue }
            check(!other.isEmpty, "\(language)/\(name) isn't empty")
            let missing = Set(en.keys).subtracting(other.keys), extra = Set(other.keys).subtracting(en.keys)
            check(missing.isEmpty, "\(language)/\(name) has every English key; \(missing.count) missing: \(sample(missing))")
            check(extra.isEmpty, "\(language)/\(name) has only English's keys; \(extra.count) extra: \(sample(extra))")
            for (key, value) in other {
                check(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || en[key]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true,
                      "\(language)/\(name): “\(key)” isn't blank")
                guard let english = en[key] else { continue }
                check(localizationPlaceholders(value) == localizationPlaceholders(english), "\(language)/\(name): “\(key)” keeps its placeholders")
                if !["ja.lproj", "zh-Hans.lproj", "zh-Hant.lproj"].contains(language) && english != english.trimmingCharacters(in: .whitespaces) {
                    let lead = { (t: String) in t.prefix { $0 == " " }.count }, trail = { (t: String) in t.reversed().prefix { $0 == " " }.count }
                    check(lead(value) == lead(english) && trail(value) == trail(english), "\(language)/\(name): “\(key)” keeps its leading and trailing spaces")
                }
                var extra = strayFormatSpecifiers(value)
                for e in strayFormatSpecifiers(english) { if let i = extra.firstIndex(of: e) { extra.remove(at: i) } }
                check(extra.isEmpty, "\(language)/\(name): “\(key.prefix(50))…” has no % that printf would read as a placeholder: \(extra)")
                let hasPlaceholders = !localizationPlaceholders(value).isEmpty
                let doubled = value.components(separatedBy: "%%").count - 1, wantedDoubled = english.components(separatedBy: "%%").count - 1
                check(doubled == wantedDoubled || (wantedDoubled == 0 && hasPlaceholders), "\(language)/\(name): “\(key.prefix(50))…” has %% as often as English (\(wantedDoubled)), or only where it is formatted")
                if hasPlaceholders {
                    let bare = value.replacingOccurrences(of: "%%", with: "").replacingOccurrences(of: "%[0-9]*\\$?(@|lld|llu|ld|lu|lf|d|u|f)", with: "", options: .regularExpression)
                    check(!bare.contains("%"), "\(language)/\(name): “\(key.prefix(50))…” is formatted, so a literal percent sign is %%")
                }
            }
        }
        for language in languages {
            for (key, value) in table(language, name) ?? [:] where localizationPlaceholders(value).count > 1 {
                check(numbered(value), "\(language)/\(name): “\(key)” numbers its placeholders (%1$@, %2$lld)")
            }
        }
    }

    for language in languages {
        for (key, value) in table(language, "Localizable.strings") ?? [:] where value.contains("%") {
            if localizationPlaceholders(value).isEmpty {
                check(String(localized: String.LocalizationValue(value)) == value, "\(language): “\(key.prefix(50))…” with a % comes back unchanged when looked up")
            } else {
                var args: [CVarArg] = []
                for p in localizationPlaceholders(value) { args.append(p.hasSuffix("@") ? "ARG" as NSString : 7 as Int64) }
                let shown = String(format: value, arguments: args)
                check(shown.contains("%") == value.contains("%%"), "\(language): “\(key.prefix(50))…” shows its percent sign when formatted: \(shown)")
            }
        }
    }

    func plurals(_ language: String) -> [String: PluralEntry]? {
        guard let dict = NSDictionary(contentsOf: resources.appendingPathComponent(language).appendingPathComponent("Localizable.stringsdict")) as? [String: Any] else { return nil }
        var problems: [String] = []
        let entries = readPlurals(dict, problems: &problems)
        for p in problems { check(false, "\(language)/Localizable.stringsdict: \(p)") }
        return entries
    }
    let enPlurals = plurals("en.lproj") ?? [:]
    check(!enPlurals.isEmpty, "en.lproj/Localizable.stringsdict reads and isn't empty")
    for (key, entry) in enPlurals {
        check(entry.categories["one"] != nil && entry.categories["other"] != nil, "en.lproj/Localizable.stringsdict: “\(key)” has one and other")
        check(Set(Array(entry.categories.values).flatMap(localizationPlaceholders)).isSubset(of: localizationPlaceholders(key)),
              "en.lproj/Localizable.stringsdict: “\(key)”'s texts use only its key's placeholders")
    }
    check(Set(enPlurals.keys).isDisjoint(with: table("en.lproj", "Localizable.strings")?.keys.map { $0 } ?? []),
          "a text with a count is in Localizable.stringsdict or Localizable.strings, not both")
    for language in languages {
        guard let mine = plurals(language) else { check(false, "\(language)/Localizable.stringsdict reads"); continue }
        let missing = Set(enPlurals.keys).subtracting(mine.keys), extra = Set(mine.keys).subtracting(enPlurals.keys)
        check(missing.isEmpty, "\(language)/Localizable.stringsdict has every English key; \(missing.count) missing: \(sample(missing))")
        check(extra.isEmpty, "\(language)/Localizable.stringsdict has only English's keys; \(extra.count) extra: \(sample(extra))")
        let code = String(language.dropLast(6))
        let needed = requiredPluralCategories[code] ?? ["other"]
        for (key, entry) in mine {
            guard let english = enPlurals[key] else { continue }
            check(needed.isSubset(of: entry.categories.keys), "\(language)/Localizable.stringsdict: “\(key)” has \(needed.sorted()); has \(entry.categories.keys.sorted())")
            let wanted = Set(localizationPlaceholders(key))
            let counter = Set(wanted.filter { w in english.counters.contains(String(w.prefix(while: \.isNumber))) })
            for (category, text) in entry.categories {
                let found = Set(localizationPlaceholders(text))
                check(found.isSubset(of: wanted) && wanted.subtracting(counter).isSubset(of: found),
                      "\(language)/Localizable.stringsdict: “\(key)” (\(category)) keeps its placeholders: \(found.sorted()) for \(wanted.sorted())")
                if wanted.count > 1 { check(numbered(text), "\(language)/Localizable.stringsdict: “\(key)” (\(category)) numbers its placeholders") }
                check(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(language)/Localizable.stringsdict: “\(key)” (\(category)) isn't blank")
            }
        }
    }
    var sampleProblems: [String] = []
    let samplePlurals: [String: Any] = [
        "%lld cats": ["NSStringLocalizedFormatKey": "%#@n@", "n": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "lld", "one": "%lld cat", "other": "%lld cats"]],
        "%@: %lld left": ["NSStringLocalizedFormatKey": "%1$@: %2$#@n@", "n": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "lld", "one": "it", "other": "them"]],
        "%lld bad": ["NSStringLocalizedFormatKey": "%#@n@", "n": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "lld", "one": "%lld bad"]],
    ]
    let read = readPlurals(samplePlurals, problems: &sampleProblems)
    check(read["%lld cats"]?.categories == ["one": "%lld cat", "other": "%lld cats"], "the plural reader fills a variable in")
    check(read["%@: %lld left"]?.categories["one"] == "%1$@: it" && read["%@: %lld left"]?.counters == ["2"], "the plural reader finds the counter")
    check(sampleProblems == ["“%lld bad”: n has no “other”"], "the plural reader reports a missing other: \(sampleProblems)")

    let report = translationReport(language: "zh-Hans")
    let parts = URLComponents(url: report, resolvingAgainstBaseURL: false)
    check(parts?.scheme == "https" && parts?.host == "github.com" && parts?.path == "/rhyvo/Ferry/issues/new", "the report link is a new issue on rhyvo/Ferry: \(report)")
    check(parts?.queryItems?.first(where: { $0.name == "title" })?.value == "Translation (zh-Hans): ", "the report's title names the language")
    check(parts?.queryItems?.first(where: { $0.name == "body" })?.value?.contains("What it should say:") == true, "the report has a body template")
    check(Set(parts?.queryItems?.map(\.name) ?? []) == ["title", "body"], "the report link carries only a title and a body")
    check(translationReport(language: "ja").absoluteString.contains("Translation%20(ja)"), "the language is in the URL for any language")

    if let plist = NSDictionary(contentsOf: repo.appendingPathComponent("Info.plist")) {
        check(plist["CFBundleDevelopmentRegion"] as? String == "en", "Info.plist: English is the development language")
        let listed = Set(plist["CFBundleLocalizations"] as? [String] ?? [])
        check(listed == Set(languages.map { String($0.dropLast(6)) }), "Info.plist lists every Resources/*.lproj language: \(listed.sorted())")
        let englishPlist = table("en.lproj", "InfoPlist.strings") ?? [:]
        for (key, value) in plist where (key as? String)?.hasSuffix("UsageDescription") == true {
            check(englishPlist[key as! String] == value as? String, "en.lproj/InfoPlist.strings has Info.plist's \(key)")
        }
    } else {
        check(false, "Info.plist reads")
    }

    let en = table("en.lproj", "Localizable.strings") ?? [:]
    for e in SettingsCatalog.all {
        for text in [e.title, e.info] + e.needsTexts where en[text] == nil {
            check(false, "the settings window can translate \(e.key)'s “\(text.prefix(60))”")
        }
    }
    for s in Symptom.allCases where en[s.title] == nil { check(false, "Troubleshoot can translate “\(s.title)”") }
    for c in Component.allCases where en[c.title] == nil { check(false, "Settings ▸ Components can translate “\(c.title)”") }
    check(english("Not a key in any table") == "Not a key in any table", "english gives the English back")

    let slips = #"""
        errorMessage = "Couldn't do it."
        status = String(localized: "Starting \(name)…")
        working = "file"
        throw FerryError("\(name) isn't installed.")
        alert.messageText = "\(name)"
        """#
    check(hardCodedUIText(in: slips).count == 2, "the check finds plain English in an error and a FerryError: \(hardCodedUIText(in: slips))")
    let kitSlips = #"""
        SectionHeading("Set Up")
        Badge("In use", kind: .ok)
        InfoButton(text: "More words here")
        SectionHeading(String(localized: "Set Up"), info: text)
        StatusCard(symbol: "cpu", tint: .green, title: "Software updates", status: s) { EmptyView() }
        ChecklistStep(number: 1, done: false, title: String(localized: "A"), caption: "Plain words here")
        ChecklistSubStep(done: true, title: String(localized: "A"), caption: nil, info: "More about it")
        Banner(symbol: "x", kind: .neutral, title: String(localized: "New things"), text: "Some words") { EmptyView() }
        SectionHeading(String(localized: "Set Up"), info: "More words here")
        StatusCard(symbol: "cpu", tint: .green, title: String(localized: "Software updates"), status: s) { EmptyView() }
        """#
    check(hardCodedUIText(in: kitSlips).count == 8, "the check finds plain English handed to the design kit: \(hardCodedUIText(in: kitSlips))")
    let sources = repo.appendingPathComponent("Sources")
    for file in ((try? fm.contentsOfDirectory(atPath: sources.path)) ?? []).sorted() where file.hasSuffix(".swift") {
        let text = (try? String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8)) ?? ""
        for hit in hardCodedUIText(in: text) { check(false, "Sources/\(file):\(hit) is shown as is: use String(localized:)") }
    }

    guard let dir = ProcessInfo.processInfo.environment["FERRY_STRINGSDATA"] else { return }
    var collected = Set<String>()
    for file in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where file.hasSuffix(".stringsdata") {
        guard let data = fm.contents(atPath: dir + "/" + file),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tables = json["tables"] as? [String: [[String: Any]]] else { check(false, "\(file) reads"); continue }
        for (name, entries) in tables {
            check(name == "Localizable", "\(file): strings go in Localizable, not \(name)")
            collected.formUnion(entries.compactMap { $0["key"] as? String }.filter { !$0.isEmpty })
        }
    }
    check(!collected.isEmpty, "the compiler collected the interface's strings")
    let known = Set(en.keys).union(enPlurals.keys)
    let notInEnglish = collected.subtracting(known), unused = known.subtracting(collected)
    check(notInEnglish.isEmpty, "en.lproj has every string Sources/ shows (run ./strings.sh; a text with a count goes in Localizable.stringsdict); \(notInEnglish.count) missing: \(sample(notInEnglish))")
    check(unused.isEmpty, "en.lproj has only strings Sources/ shows (run ./strings.sh); \(unused.count) unused: \(sample(unused))")
}
