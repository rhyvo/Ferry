import Foundation

struct FerryStatus: Equatable {
    enum Kind { case ok, attention, problem, neutral, working }
    let kind: Kind
    let symbol: String
    let text: String
}
