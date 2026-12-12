import AppKit

let args = CommandLine.arguments
let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: "app.ferry.Ferry.dev").map(\.processIdentifier))
guard !pids.isEmpty else { print("The dev copy isn't open (Tests/ui/dev-copy.sh)."); exit(1) }
let all = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
let windows = all.filter {
    pids.contains(($0[kCGWindowOwnerPID as String] as? Int32) ?? -1) && [0, 8].contains($0[kCGWindowLayer as String] as? Int)
}
func describe(_ w: [String: Any]) -> String {
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    return "\(w[kCGWindowNumber as String] ?? "?")  \(b["Width"] ?? "?")x\(b["Height"] ?? "?")  \(w[kCGWindowName as String] as? String ?? "(title hidden: needs Screen Recording)")"
}
if args.count == 2 && args[1] == "--list" { windows.forEach { print(describe($0)) }; exit(0) }
guard args.count == 3 else { print("Usage: swift Tests/ui/shot.swift <window title> <out.png>"); exit(1) }
let title = args[1]
guard let window = windows.first(where: { title.isEmpty || ($0[kCGWindowName as String] as? String) == title }),
      let id = window[kCGWindowNumber as String] as? Int else {
    print("No dev copy window titled “\(title)”. Its windows:"); windows.forEach { print(describe($0)) }; exit(1)
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
p.arguments = ["-x", "-o", "-l", String(id), args[2]]
try p.run()
p.waitUntilExit()
exit(p.terminationStatus)
