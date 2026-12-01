import Foundation

var failures = 0

func check(_ ok: Bool, _ what: String, file: String = #file, line: Int = #line) {
    if !ok {
        print("FAIL \(what) (\(file):\(line))")
        failures += 1
    }
}

enum TestTemp {
    static let marker = ".ferry-tests-run"

    static func choose(env: String?, systemTemp: URL) -> (root: URL, owned: Bool) {
        let fm = FileManager.default
        if let env, env.hasPrefix("/") {
            let u = URL(fileURLWithPath: env).standardizedFileURL
            var folder: ObjCBool = false
            if u.lastPathComponent.hasPrefix("ferry-tests."), fm.fileExists(atPath: u.path, isDirectory: &folder), folder.boolValue,
               fm.fileExists(atPath: u.appendingPathComponent(marker).path) {
                return (u, false)
            }
        }
        let own = systemTemp.appendingPathComponent("ferry-tests-\(UUID().uuidString)")
        try? fm.createDirectory(at: own, withIntermediateDirectories: true)
        return (own.standardizedFileURL, true)
    }
}

let (testTempRoot, testTempOwned) = TestTemp.choose(env: ProcessInfo.processInfo.environment["FERRY_TEST_TMP"],
                                                     systemTemp: FileManager.default.temporaryDirectory)

func tempDir() -> URL {
    let u = testTempRoot.appendingPathComponent(UUID().uuidString)
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return URL(fileURLWithPath: u.standardizedFileURL.path, isDirectory: true)
}

func make(_ root: URL, _ paths: [String]) {
    let fm = FileManager.default
    for p in paths {
        let u = root.appendingPathComponent(p)
        if p.hasSuffix("/") {
            try? fm.createDirectory(at: u, withIntermediateDirectories: true)
        } else {
            try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(p.utf8).write(to: u)
        }
    }
}

runLayoutTests()
runMetalVRTests()
runEngineUpdateTests()
runEngineSafetyTests()
runSwapTests()
runSwapRestoreTests()
runMullion32Tests()
runLibraryGapTests()
runEngineSpaceTests()
runEngineSwapGuardTests()
runSteamRestartTests()
runEngineGoBackTests()
runEngineNamingTests()
runFilesTests()
runSearchTests()
runSafetyTests()
runInstalledProgramsTests()
runTaskListTests()
runProgramChoiceTests()
runTroubleshootFixesTests()
runRockstarTroubleshootTests()
runNamingTests()
runLetterboxTests()
runAssistantTextTests()
runAssistantPermissionsTests()
runAssistantPromptsTests()
runAssistantChangesTests()
runAssistantLookupTests()
runAssistantEditsTests()
runAssistantSetupTests()
runAssistantRunsTests()
runAssistantWireTests()
runAssistantServerTests()
runAssistantCardRowsTests()
runChatWireTests()
await runChatLoopTests()
await runAssistantFactsTests()
runAssistantModelsTests()
runMCPProtocolTests()
runMCPClientWireTests()
runSettingsCatalogTests()
runKnowledgePackTests()
runKnowledgeManifestTests()
runAppleChatLogicTests()
runChatMarkdownTests()
runGDKGamesTests()
runDiskSpaceTests()
runSetupSpaceTests()
runReadinessTests()
runFindingInEffectTests()
runAntiCheatTests()
runAntiCheatScanTests()
runLinuxEngineTests()
runLinuxEngineLeftoverTests()
runLinuxEngineOfferTests()
runLinuxEngineAssistantTests()
runLinuxEngineTroubleshootTests()
runLinuxEngineSafetyTests()
runIntelBuildTests()
runFerryEngineTests()
await runEngineUnpackTests()
runMach9D3D8Tests()
runReleaseNotesTests()
runFastSyncTests()
await runTimeLimitTests()
runLocalizationTests()
runMullionDLSSTests()
runSunshineTests()
runFerryStatusTests()
runSettingsStatusTests()
runGameSettingsViewTests()
runTaskSummaryTests()
runTroubleshootViewTests()
runAnalyzerViewTests()
runTaskManagerViewTests()
runPerformanceSamplerTests()
runPerformanceViewTests()
runLogsViewTests()
runModsViewTests()
runModConfirmViewTests()
runLibraryViewsTests()
runXboxGameViewTests()
runGuideLayoutTests()
runUpdateListSheetTests()
runEngineGoBackSheetTests()
runControllerViewTests()
runAssistantChatViewTests()
runAssistantPromptViewTests()
runDevSwitchesTests()
runFerryUIKitTests()
runCatchUpTests()
await runMetalVulkanTests()
runVSyncHelperTests()
runTestTempTests()
runVSyncSettingsTests()
runBottleChoiceTests()

if testTempOwned { try? FileManager.default.removeItem(at: testTempRoot) }
if failures == 0 { print("ALL PASSED") } else { print("\(failures) FAILED"); exit(1) }
