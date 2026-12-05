import Foundation

func runEngineUpdateTests() {
    check(GHRelease.neededMacOS("# Mach9 0.5.0\n\nMach9 0.5.0 needs macOS 27. On macOS 26, Mach9 0.4.0 stays the newest version.") == 27,
          "release_needs_macos_27")
    check(GHRelease.neededMacOS("Needs macOS 26.4 or later") == 26, "release_needs_macos_minor_ignored")
    check(GHRelease.neededMacOS("## Requirements\n- macOS Catalina and greater.") == nil
          && GHRelease.neededMacOS(nil) == nil, "release_without_need_is_nil")
}
