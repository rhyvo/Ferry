import Foundation

func english(_ text: String.LocalizationValue) -> String {
    String(localized: text, table: "English")
}

func translated(_ english: String) -> String {
    Bundle.main.localizedString(forKey: english, value: english, table: nil)
}

func localizedNoun(_ noun: String) -> String {
    noun == "game" ? String(localized: "game", comment: "What a program is called in a sentence: a game")
        : String(localized: "app", comment: "What a program is called in a sentence: an app (not a game)")
}

func sentences(_ parts: String...) -> String {
    parts.filter { !$0.isEmpty }.joined(separator: String(localized: " ", comment: "Between two sentences of one paragraph: a space, or nothing in languages that don't use one (Japanese, Chinese)"))
}

func translationReport(language: String) -> URL {
    var c = URLComponents(string: "https://github.com/rhyvo/Ferry/issues/new")!
    c.queryItems = [URLQueryItem(name: "title", value: "Translation (\(language)): "),
                    URLQueryItem(name: "body", value: "Where in Ferry:\n\nWhat it says now:\n\nWhat it should say:\n")]
    return c.url!
}
