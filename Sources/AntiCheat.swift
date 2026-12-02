import Foundation

enum AntiCheat {
    enum Kind { case linuxCapable, kernel, unknown }

    static func kind(of name: String) -> Kind {
        let n = name.lowercased()
        if ["easy anti-cheat", "easyanticheat", "easy anticheat", "battleye", "beservice"].contains(where: n.contains) { return .linuxCapable }
        if ["vanguard", "vgk", "xigncode", "gameguard", "mhyprot", "mihoyo", "ea anti-cheat", "eaanticheat", "javelin", "ace anti-cheat", "ace-base", "ricochet", "faceit"].contains(where: n.contains) { return .kernel }
        return .unknown
    }

    static let linuxWhy = "Easy Anti-Cheat and BattlEye only work outside Windows in games that allow Linux players (as on Steam Deck), and on a Mac only with MetalSharp Wine's new Linux engine, which Ferry doesn't use yet."
    static let offline = "Single-player or offline modes may still work."

    static func warning(_ label: String) -> String {
        switch kind(of: label) {
        case .linuxCapable:
            return "\(label) found. Online play usually won't work in Ferry yet. \(linuxWhy) \(offline)"
        case .kernel:
            return "\(label) found. It's kernel-level anti-cheat, which can't run on a Mac at all, so online play won't work. \(offline)"
        case .unknown:
            return "\(label) found. Anti-cheat usually blocks online play in Ferry, and kernel-level anti-cheat can't run on a Mac at all. \(offline)"
        }
    }

    static let logDetail = "\(linuxWhy) So online play usually won't work. \(offline)"

    static let multiplayerNote = "Online games with anti-cheat usually can't play online in Ferry yet, and games with kernel-level anti-cheat can't run on a Mac at all."
}
