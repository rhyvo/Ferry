import Foundation

func runFerryStatusTests() {
    let kinds: [FerryStatus.Kind] = [.ok, .attention, .problem, .neutral, .working]
    for (i, a) in kinds.enumerated() {
        for (j, b) in kinds.enumerated() where i != j {
            check(a != b, "status kinds \(a) and \(b) are different")
        }
    }
    let open = FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: "Open")
    check(open == FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: "Open"), "same kind, symbol and text: equal")
    check(open != FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: "Installed, not open"), "different text: not equal")
    check(open != FerryStatus(kind: .attention, symbol: "checkmark.circle.fill", text: "Open"), "different kind: not equal")
    check(open != FerryStatus(kind: .ok, symbol: "moon.zzz", text: "Open"), "different symbol: not equal")
}
