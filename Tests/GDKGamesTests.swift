import Foundation

func runGDKGamesTests() {
    let sample = "<Game configVersion=\"1\"><Identity Name=\"Microsoft.MinecraftUWP\" Version=\"1.21.12001.0\"/><MSAAppId>0000000040159362</MSAAppId><TitleId>35760C07</TitleId><ExecutableList><Executable Name=\"Minecraft.Windows.exe\" Id=\"Game\" TargetDeviceFamily=\"PC\"/></ExecutableList></Game>"
    let cfg = GDKConfig.parse(sample)
    check(cfg.titleId == "35760C07" && cfg.msaAppId == "0000000040159362" && cfg.executable == "Minecraft.Windows.exe", "gdk_config_parses")
    check(GDKConfig.parse("nonsense").titleId == nil, "gdk_config_parses empty")
    let multiLine = "<ExecutableList>\n    <Executable Name=\"Minecraft.Windows.exe\"\n                TargetDeviceFamily=\"PC\"\n                Id=\"Game\" />\n  </ExecutableList>"
    check(GDKConfig.parse(multiLine).executable == "Minecraft.Windows.exe", "gdk_config_parses multi-line Executable")

    let gdk = tempDir()
    try? Data(sample.utf8).write(to: gdk.appendingPathComponent("MicrosoftGame.Config"))
    check(GDKGame.isGDKFolder(gdk), "gdk_folder_detected")
    let plain = tempDir()
    make(plain, ["a.exe"])
    check(!GDKGame.isGDKFolder(plain), "gdk_folder_not_detected")

    try? Data(count: 10).write(to: gdk.appendingPathComponent("Minecraft.Windows.exe"))
    try? Data(count: 500).write(to: gdk.appendingPathComponent("Other.exe"))
    check(GDKGame.mainExe(in: gdk)?.lastPathComponent == "Minecraft.Windows.exe", "mainExe uses config")
    let big = tempDir()
    make(big, ["small.exe", "gamelaunchhelper.exe", "Installers/setup.exe"])
    try? Data(count: 900).write(to: big.appendingPathComponent("big.exe"))
    try? Data(count: 5000).write(to: big.appendingPathComponent("gamelaunchhelper.exe"))
    try? Data(count: 5000).write(to: big.appendingPathComponent("Installers/setup.exe"))
    check(GDKGame.mainExe(in: big)?.lastPathComponent == "big.exe", "mainExe largest non-helper")
    for name in ["../big.exe", "/big.exe", "\\big.exe"] {
        let escape = tempDir()
        let inner = escape.appendingPathComponent("game")
        make(inner, ["small.exe"])
        try? Data(count: 900).write(to: escape.appendingPathComponent("big.exe"))
        try? Data("<Executable Name=\"\(name)\" />".utf8).write(to: inner.appendingPathComponent("MicrosoftGame.config"))
        check(GDKGame.mainExe(in: inner)?.lastPathComponent == "small.exe", "mainExe ignores config name \(name)")
    }

    let junk = tempDir().appendingPathComponent("junk.exe")
    try? Data((0..<4096).map { UInt8(($0 &* 31 &+ 7) % 251) }).write(to: junk)
    check(GDKGame.isProtected(junk), "protected_exe_detected")
    var pe = Data(count: 256)
    pe[0] = 0x4D; pe[1] = 0x5A; pe[0x3C] = 0x80
    pe.replaceSubrange(0x80..<0x84, with: [0x50, 0x45, 0, 0])
    let real = tempDir().appendingPathComponent("real.exe")
    try? pe.write(to: real)
    check(!GDKGame.isProtected(real), "real_exe_not_protected")
    var bad = pe; bad[0x3C] = 0xFF; bad[0x3D] = 0xFF
    let badURL = tempDir().appendingPathComponent("bad.exe")
    try? bad.write(to: badURL)
    check(GDKGame.isProtected(badURL), "pe offset outside file is protected")

    let s = XboxSignIn(account: "{\"a\":1}", proofkey: Data([1, 2, 3, 0, 255]))
    check(XboxSignIn.decode(s.encoded()) == s, "signin_blob_round_trips")
    check(XboxSignIn.decode("garbage") == nil && XboxSignIn.decode("{}") == nil
          && XboxSignIn.decode(XboxSignIn(account: "", proofkey: Data([1])).encoded()) == nil
          && XboxSignIn.decode(XboxSignIn(account: "x", proofkey: Data()).encoded()) == nil, "signin_blob_rejects_garbage")

    let old = Data("{\"id\":\"6F9619FF-8B86-D011-B42D-00C04FC964FF\",\"name\":\"Old\",\"exePath\":\"/x/old.exe\"}".utf8)
    check((try? JSONDecoder().decode(Game.self, from: old))?.name == "Old", "gdk_fields_decode_from_old_library")
    check(GDKGame.copySteps.contains("Content") && GDKGame.framework == "Microsoft GDK", "copy steps present")

    check(GDKGame.engine(x64Installed: true, rosetta: true) == .d3dmetal, "gdk_picks_d3dmetal_x64")
    check(GDKGame.engine(x64Installed: false, rosetta: true) == .mullion
          && GDKGame.engine(x64Installed: true, rosetta: false) == .mullion, "gdk_picks_mullion_without_x64")
    check(GDKGame.engineChoices(x64Installed: true, rosetta: true) == [.auto, .d3dmetal, .mullion], "gdk_engine_choices_limited")
    check(GDKGame.engineChoices(x64Installed: false, rosetta: true) == [.auto, .mullion], "gdk_no_d3dmetal_without_x64")
    check(GDKGame.engineChoices(x64Installed: true, rosetta: false) == [.auto, .mullion], "gdk_no_d3dmetal_without_rosetta")
    check(GDKGame.storedEngine(.mach9, x64Installed: true, rosetta: true) == .auto
          && GDKGame.storedEngine(.d3dmetal, x64Installed: false, rosetta: true) == .auto
          && GDKGame.storedEngine(.d3dmetal, x64Installed: true, rosetta: true) == .d3dmetal
          && GDKGame.storedEngine(.mullion, x64Installed: false, rosetta: false) == .mullion, "gdk_unsupported_stored_engine_runs_auto")

    let parent = tempDir()
    let content = parent.appendingPathComponent("Content")
    make(parent, ["Content/Minecraft.Windows.exe", "Notes/readme.exe"])
    try? Data(sample.utf8).write(to: content.appendingPathComponent("MicrosoftGame.Config"))
    check(GDKGame.gdkFolder(in: parent)?.lastPathComponent == "Content" && GDKGame.gdkFolder(in: content) == content
          && GDKGame.gdkFolder(in: plain) == nil, "gdk_folder_one_level_down")
    check(GDKGame.unpackedName(folder: "Content", archive: "Minecraft") == "Minecraft"
          && GDKGame.unpackedName(folder: "content", archive: "Game") == "Game"
          && GDKGame.unpackedName(folder: "My Game", archive: "x") == "My Game", "zipped_content_takes_archive_name")

    let saved = s.encoded()
    check(GDKGame.signInAction(saved: .unreadable, prefixHasFiles: false) == .startSignedOut, "signin_unreadable_starts_signed_out")
    check(GDKGame.signInAction(saved: .found(saved), prefixHasFiles: true) == .keepPrefixFiles
          && GDKGame.signInAction(saved: .unreadable, prefixHasFiles: true) == .keepPrefixFiles, "prefix_files_win_over_saved")
    check(GDKGame.signInAction(saved: .missing, prefixHasFiles: false) == .startSignedOut
          && GDKGame.signInAction(saved: .found("garbage"), prefixHasFiles: false) == .startSignedOut, "signin_missing_starts_signed_out")
    check(GDKGame.signInAction(saved: .found(saved), prefixHasFiles: false) == .placeSaved(saved), "signin_found_places_saved")

    let signInDir = tempDir().appendingPathComponent("Xbox")
    let signInFile = XboxSignInFile(url: signInDir.appendingPathComponent("sign-in.json"))
    let perms = { (u: URL) in ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.posixPermissions] as? Int) ?? -1 }
    check(signInFile.read() == .missing && !signInFile.exists, "signin_file_missing")
    try? signInFile.write(saved)
    check(signInFile.read() == .found(saved) && perms(signInFile.url) == 0o600 && perms(signInDir) == 0o700, "signin_file_private_round_trip")
    try? signInFile.write("{\"newer\":1}")
    check(signInFile.read() == .found("{\"newer\":1}") && perms(signInFile.url) == 0o600
          && !FileManager.default.fileExists(atPath: signInFile.url.path + ".new"), "signin_file_overwrite_stays_private")
    try? Data(" \n".utf8).write(to: signInFile.url)
    check(signInFile.read() == .missing, "signin_file_blank_is_missing")
    check(signInFile.delete() && signInFile.read() == .missing && signInFile.delete(), "signin_file_delete")

    let key = Data([9, 8, 7])
    check(XboxSignIn.fromFiles(account: "{\"token\":\"abc\"", proofkey: key) == nil
          && XboxSignIn.fromFiles(account: nil, proofkey: key) == nil
          && XboxSignIn.fromFiles(account: "{\"a\":1}", proofkey: Data()) == nil
          && XboxSignIn.fromFiles(account: "{\"a\":1}", proofkey: nil) == nil, "partial_account_not_stored")
    check(XboxSignIn.fromFiles(account: "{\"a\":1}", proofkey: key) == XboxSignIn(account: "{\"a\":1}", proofkey: key), "whole_signin_stored")

    check(GDKGame.gameInputInstaller(in: gdk) == nil, "no_msi_no_install")
    let withMsi = tempDir()
    make(withMsi, ["Installers/GameInputRedist.msi", "Installers/Other.msi"])
    check(GDKGame.gameInputInstaller(in: withMsi)?.lastPathComponent == "GameInputRedist.msi", "gameinput_msi_found")
    check(GDKGame.windowsPath(URL(fileURLWithPath: "/Users/a b/Game/Installers/x.msi")) == "Z:\\Users\\a b\\Game\\Installers\\x.msi",
          "windows_path_on_z_drive")
}
