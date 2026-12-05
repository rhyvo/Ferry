import Foundation

func runEngineUpdateTests() {
    check(GHRelease.neededMacOS("# Mach9 0.5.0\n\nMach9 0.5.0 needs macOS 27. On macOS 26, Mach9 0.4.0 stays the newest version.") == 27,
          "release_needs_macos_27")
    check(GHRelease.neededMacOS("Needs macOS 26.4 or later") == 26, "release_needs_macos_minor_ignored")
    check(GHRelease.neededMacOS("## Requirements\n- macOS Catalina and greater.") == nil
          && GHRelease.neededMacOS(nil) == nil, "release_without_need_is_nil")

    let ms = "v11.12 MetalSharp-Wine-11.12-x86_64.zip libs2"
    check(TemplateUpdate.decide(marker: ms, newAsset: "MetalSharp-Wine-12.0-x86_64.zip", librarySet: 2) == .refresh
          && TemplateUpdate.decide(marker: "11.21 wine-staging-11.21-macos-x64.tar.xz libs2", newAsset: "wine-staging-11.23-macos-x64.tar.xz", librarySet: 2) == .refresh,
          "template_new_version_same_download_refreshes")
    check(TemplateUpdate.decide(marker: "Game-Porting-Toolkit-3.0-3  libs2", newAsset: nil, librarySet: 2) == .refresh
          && TemplateUpdate.decide(marker: "Game-Porting-Toolkit-3.0-3  libs2", newAsset: "game-porting-toolkit-3.0-4.tar.xz", librarySet: 2) == .refresh,
          "template_unknown_old_download_refreshes")
    check(TemplateUpdate.decide(marker: "v11.0 metalsharp-wine-11.0-arm64.tar.xz libs2", newAsset: "MetalSharp-Wine-12.0-arm64.zip", librarySet: 2) == .rebuild,
          "template_download_type_change_rebuilds")
    check(TemplateUpdate.decide(marker: ms, newAsset: "MetalSharp-Wine-12.0-x86_64.zip", librarySet: 3) == .rebuild
          && TemplateUpdate.decide(marker: "v11.12 x.zip", newAsset: "y.zip", librarySet: 2) == .rebuild
          && TemplateUpdate.decide(marker: nil, newAsset: "y.zip", librarySet: 2) == .rebuild
          && TemplateUpdate.decide(marker: "", newAsset: nil, librarySet: 2) == .rebuild, "template_library_change_or_no_marker_rebuilds")
}
