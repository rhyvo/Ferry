import Foundation

enum AntiCheat {
    enum Kind { case linuxCapable, kernel, unknown }

    static func kind(of name: String) -> Kind {
        let n = name.lowercased()
        if ["easy anti-cheat", "easyanticheat", "easy anticheat", "battleye", "beservice"].contains(where: n.contains) { return .linuxCapable }
        if ["vanguard", "vgk", "xigncode", "gameguard", "mhyprot", "mihoyo", "ea anti-cheat", "eaanticheat", "javelin", "ace anti-cheat", "ace-base", "ricochet", "faceit"].contains(where: n.contains) { return .kernel }
        return .unknown
    }

    static let linuxWhy = "Easy Anti-Cheat and BattlEye only work outside Windows in games that allow Linux players (as on Steam Deck). For those, set the game's engine to Mullion and turn on Anti-cheat (Linux engine) in its settings: a beta that runs it on MetalSharp Wine's Linux engine. It's tested with Easy Anti-Cheat, not yet with BattlEye."
    static let offline = "Single-player or offline modes may still work."

    static func warning(_ label: String) -> String {
        switch kind(of: label) {
        case .linuxCapable:
            return "\(label) found. Online play only works if the game allows Linux players. \(linuxWhy) \(offline)"
        case .kernel:
            return "\(label) found. It's kernel-level anti-cheat, which can't run on a Mac at all, so online play won't work. \(offline)"
        case .unknown:
            return "\(label) found. Anti-cheat usually blocks online play in Ferry, and kernel-level anti-cheat can't run on a Mac at all. \(offline)"
        }
    }

    static let logDetail = "This engine can't run it, so online play won't work here. \(linuxWhy) \(offline)"

    static let multiplayerNote = "Online games with Easy Anti-Cheat that allow Linux players can try Anti-cheat (Linux engine) in their settings (a beta, on Mullion); other anti-cheat games usually can't play online in Ferry, and kernel-level anti-cheat can't run on a Mac at all."
}
