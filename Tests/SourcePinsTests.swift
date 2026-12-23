import Foundation

func runSourcePinsTests() {
    let commented = """
    /// What it does.
    func a() {

        // Why.
        open("https://example.com")   // trailing
        say("a \\"quoted\\" // word") // MARK: end
        \t
    }
    """
    check(codeOnly(commented) == """
    func a() {
        open("https://example.com")
        say("a \\"quoted\\" // word")
    }
    """, "codeOnly drops comments and empty lines, and keeps // in strings: \(codeOnly(commented))")
    check(codeOnly("let t = \"\"\"\n// text\n\"\"\"\n// note") == "let t = \"\"\"\n// text\n\"\"\"", "codeOnly keeps // in a block string")
    check(codeOnly(codeOnly(commented)) == codeOnly(commented), "codeOnly leaves the published copy as it is")
    check(codeOnly("a(1) // same") != codeOnly("a(2) // same"), "a change in the code still shows")
}
