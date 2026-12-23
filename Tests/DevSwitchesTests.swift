import Foundation

func runDevSwitchesTests() {
    let repo = ProcessInfo.processInfo.environment["FERRY_REPO"] ?? "."
    let files = ((try? FileManager.default.contentsOfDirectory(atPath: repo + "/Sources")) ?? []).filter { $0.hasSuffix(".swift") }
    check(files.count > 50, "read Sources")
    let names = try! NSRegularExpression(pattern: #"FERRY_DEV_|devPressFreeUpSpace|\.dev(Xbox|ModConfirm|OpenWindow|Troubleshoot|GameSheet|ScrollAnchor)\("#)
    var outside: [String] = []
    for file in files.sorted() {
        var stack: [String] = []
        for (n, raw) in repoText("Sources/" + file, raw: true).components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#if") {
                stack.append(line == "#if !FERRY_RELEASE" ? "dev" : line == "#if FERRY_RELEASE" ? "release" : "other")
            } else if line.hasPrefix("#else"), let last = stack.popLast() {
                stack.append(last == "dev" ? "release" : last == "release" ? "dev" : "other")
            } else if line.hasPrefix("#endif") {
                _ = stack.popLast()
            } else if !line.hasPrefix("//"), names.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil,
                      !stack.contains("dev") {
                outside.append("\(file):\(n + 1)")
            }
        }
    }
    check(outside.isEmpty, "development switches only outside release builds; outside: \(outside)")
}
