import Foundation

enum SetupSpace {
    struct Size: Equatable {
        var kept: Int64 = 0
        var installers: Int64 = 0
        var archive: Int64 = 0
        var inEach: Int64 = 0
    }

    static let margin = ModSpace.margin

    static func size(_ c: Component) -> Size {
        let mb: Int64 = 1_000_000
        let installer = Int64(c.approxBytes), cached = installer * 3 / 2
        switch c {
        case .rosetta: return Size()
        case .gptk: return Size(kept: 1_200 * mb, archive: 250 * mb)
        case .staging: return Size(kept: 1_150 * mb, archive: 240 * mb)
        case .metalSharp: return Size(kept: 3_700 * mb, archive: 1_550 * mb)
        case .mach9: return Size(kept: 1_200 * mb, archive: 140 * mb)
        case .d3dmetal4: return Size(kept: 4_900 * mb, archive: 1_600 * mb)
        case .ferryWine: return Size(kept: 1_200 * mb, archive: 250 * mb)
        case .gstreamer: return Size(kept: 750 * mb, archive: 160 * mb)
        case .visualCpp: return Size(installers: cached, inEach: 150 * mb)
        case .directX: return Size(installers: cached, inEach: 130 * mb)
        case .dotNet48: return Size(installers: cached, inEach: 350 * mb)
        case .dotNetModern: return Size(installers: cached, inEach: 800 * mb)
        case .physX: return Size(installers: cached, inEach: 80 * mb)
        case .lav: return Size(installers: cached, inEach: 60 * mb)
        case .xna, .vb6, .openAL, .shaderCompiler: return Size(installers: cached, inEach: 2 * installer)
        case .webView2: return Size(kept: 900 * mb, installers: installer)
        case .dxvk: return Size(kept: 40 * mb, archive: 10 * mb)
        case .legacyDirectX: return Size(kept: 20 * mb, archive: installer)
        case .sevenZip, .cncDdraw, .dgVoodoo, .metalVR, .sunshine, .metalVulkan, .dxvk3, .dxmt:
            return Size(kept: 5 * installer, archive: installer)
        }
    }

    static func emptyEnvironment(_ kind: RuntimeKind) -> Int64 {
        switch kind {
        case .arm64: return 1_900_000_000
        case .x64: return 2_700_000_000
        case .mach9: return 1_600_000_000
        case .ferry: return 1_400_000_000
        case .staging: return 1_300_000_000
        case .gptk: return 300_000_000
        case .dxvk, .metalvr, .sunshine, .metalvulkan: return 0
        }
    }

    private static func goes(_ c: Component, in kind: RuntimeKind) -> Bool {
        kind.supports32bit || [.visualCpp, .shaderCompiler, .lav].contains(c)
    }

    static func environment(_ kind: RuntimeKind, libraries: [Component]) -> Int64 {
        libraries.filter { goes($0, in: kind) }.reduce(emptyEnvironment(kind)) { $0 + size($1).inEach }
    }

    static func setupPeak(adding: [Component], environments: [RuntimeKind], libraries: [Component]) -> Int64 {
        let built = environments.reduce(Int64(0)) { $0 + environment($1, libraries: libraries) }
        return adding.reduce(0) { $0 + size($1).kept + size($1).installers } + max(built, adding.map { size($0).archive }.max() ?? 0)
    }

    static func componentPeak(_ c: Component, missingFrom: Int, cached: Bool) -> Int64 {
        let s = size(c)
        return s.kept + (cached ? 0 : s.installers + s.archive) + s.inEach * Int64(missingFrom)
    }

    static func download(_ components: [Component], measured: [Component: Int]) -> Int? {
        components.reduce(0) { total, c in
            guard let total, let bytes = measured[c] ?? (c.approxBytes > 0 || c == .rosetta ? c.approxBytes : nil) else { return nil }
            return total + bytes
        }
    }

    static func shortfall(free: Int64?, peak: Int64) -> Int64? {
        guard let free, free < peak + margin else { return nil }
        return peak + margin
    }

    static func text(_ bytes: Int64) -> String { DiskSpace.text((bytes + 99_999_999) / 100_000_000 * 100_000_000) }

    static func message(needed: Int64, free: Int64) -> String {
        String(localized: "This needs about \(text(needed)) free while it downloads and sets up, and this Mac has \(DiskSpace.text(free)). If space runs out partway, it won't finish.")
    }
}
