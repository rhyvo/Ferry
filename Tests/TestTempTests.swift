import Foundation

func runTestTempTests() {
    let fm = FileManager.default
    let sandbox = tempDir()
    let cwd = fm.currentDirectoryPath
    for value in [nil, "", ".", cwd, sandbox.path, NSTemporaryDirectory(), "ferry-tests.relative"] as [String?] {
        let (root, owned) = TestTemp.choose(env: value, systemTemp: sandbox)
        check(owned && root.deletingLastPathComponent().path == sandbox.standardizedFileURL.path
              && root.lastPathComponent.hasPrefix("ferry-tests-") && root.path != URL(fileURLWithPath: cwd).standardizedFileURL.path,
              "test_temp_ignores_\(value.map { "\"\($0)\"" } ?? "nil")")
    }
    let made = sandbox.appendingPathComponent("ferry-tests.AbC123")
    try? fm.createDirectory(at: made, withIntermediateDirectories: true)
    check(TestTemp.choose(env: made.path, systemTemp: sandbox).owned, "test_temp_needs_run_sh_marker")
    fm.createFile(atPath: made.appendingPathComponent(TestTemp.marker).path, contents: Data())
    let used = TestTemp.choose(env: made.path, systemTemp: sandbox)
    check(used.root.path == made.standardizedFileURL.path && !used.owned, "test_temp_uses_run_sh_folder_without_owning_it")
    check(testTempRoot.path != URL(fileURLWithPath: cwd).standardizedFileURL.path
          && testTempRoot.lastPathComponent.hasPrefix(testTempOwned ? "ferry-tests-" : "ferry-tests."), "test_temp_root_is_a_ferry_tests_folder")
    let main = repoText("Tests/main.swift"), run = repoText("Tests/run.sh")
    check(main.contains("if testTempOwned { try? FileManager.default.removeItem(at: testTempRoot) }")
          && main.components(separatedBy: "removeItem(at: testTempRoot)").count == 2, "test_temp_deleted_only_when_owned")
    check(run.contains("touch \"$FERRY_TEST_TMP/.ferry-tests-run\"") && run.contains("trap '[[ -n \"$FERRY_TEST_TMP\" ]] && rm -rf \"$FERRY_TEST_TMP\"' EXIT"),
          "run_sh_marks_and_deletes_only_its_folder")
}
