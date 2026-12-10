import Foundation

extension AppModel {
    var metalVulkanReady: Bool {
        Platform.isIntel && MetalVulkan.macNeedsHere == nil && runtimes.metalVulkanFiles() != nil
    }

    func metalVulkanDriver() -> URL? { runtimes.metalVulkanFiles()?.driver }

    func metalVulkanDLLs() -> URL? { runtimes.metalVulkanFiles()?.dlls }

    func usesVKD3DProton(_ g: Game, engine: EngineID) -> Bool {
        MetalVulkan.usesVKD3D(settings: g.settings, engine: engine, drawsWith: g.drawsWith, arch: g.arch, ready: metalVulkanReady)
    }

    func usesMetalVulkanDriver(_ g: Game, engine: EngineID) -> Bool {
        MetalVulkan.usesDriver(settings: g.settings, engine: engine, vkd3d: usesVKD3DProton(g, engine: engine), ready: metalVulkanReady)
    }

    var metalVulkanNeeds: String? {
        guard Platform.isIntel else { return MetalVulkan.needsInstall }
        return MetalVulkan.needs(installed: runtimes.info[.metalvulkan] != nil, macNeeds: MetalVulkan.macNeedsHere)
    }

    func applyVKD3DProton(_ p: PreparedGame) -> [String] {
        guard Platform.isIntel else { return [] }
        let folder = URL(fileURLWithPath: p.game.exePath).deletingLastPathComponent()
        guard usesVKD3DProton(p.game, engine: p.engine), let dlls = metalVulkanDLLs() else {
            _ = MetalVulkan.apply(folder: folder, source: nil)
            return []
        }
        let outcome = MetalVulkan.apply(folder: folder, source: dlls)
        let own = EnvText.pairs(p.game.settings.extraEnv).last { $0.key == "WINEDEBUG" }?.value
        return MetalVulkan.logLines(outcome, tag: runtimes.info[.metalvulkan]?.version, winedebug: p.env["WINEDEBUG"] ?? "fixme-all",
                                    ownChanged: own != nil && MetalVulkan.withoutFixme(own).changed)
    }

    func removeMetalVulkanCopies() {
        guard Platform.isIntel else { return }
        for folder in Set(games.map { URL(fileURLWithPath: $0.exePath).deletingLastPathComponent().path }) {
            _ = MetalVulkan.apply(folder: URL(fileURLWithPath: folder), source: nil)
        }
    }
}
