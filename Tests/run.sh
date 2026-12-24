#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
files=()
for f in Sources/ModModels.swift Sources/ModLayout.swift Sources/ModFiles.swift Sources/ModSearch.swift Sources/InstalledPrograms.swift Sources/TaskList.swift Sources/ProgramChoice.swift Sources/Letterbox.swift Sources/Naming.swift Sources/AssistantText.swift Sources/AssistantSetup.swift Sources/AssistantPermissions.swift Sources/AssistantPrompts.swift Sources/AssistantChanges.swift Sources/AssistantCardRows.swift Sources/AssistantLookup.swift Sources/AssistantEdits.swift Sources/AssistantRuns.swift Sources/AssistantWire.swift Sources/AssistantServer.swift Sources/ChatWire.swift Sources/ChatLoop.swift Sources/AssistantFacts.swift Sources/AssistantModels.swift Sources/Keychain.swift Sources/MCPProtocol.swift Sources/MCPClientWire.swift Sources/Models.swift Sources/Support.swift Sources/SettingsCatalog.swift Sources/TroubleshootFixes.swift Sources/KnowledgePack.swift Sources/KnowledgeManifest.swift Sources/AppleChatLogic.swift Sources/ChatMarkdown.swift Sources/GDKGames.swift Sources/GuideLayout.swift Sources/DiskSpace.swift Sources/SetupSpace.swift Sources/LogFiles.swift Sources/AntiCheat.swift Sources/AntiCheatList.swift Sources/LinuxEngine.swift Sources/Components.swift Sources/Analyzer.swift Sources/GameWiki.swift Sources/LogDoctor.swift Sources/ReleaseNotes.swift Sources/MetalVR.swift Sources/MullionDLSS.swift Sources/Sunshine.swift Sources/MetalVulkan.swift Sources/RuntimeManager.swift Sources/SevenZip.swift Sources/Localization.swift Sources/FerryStatus.swift Sources/SettingsStatus.swift Sources/TaskSummary.swift Sources/PerformanceSampler.swift Sources/TVModeLogic.swift Sources/TVSounds.swift; do
  [ -f "$f" ] && files+=("$f")
done
mkdir -p build
xcrun swiftc -swift-version 5 -target arm64-apple-macos14.0 -o build/ferry-tests ${files[@]+"${files[@]}"} Tests/*.swift
./strings.sh --collect build/stringsdata
bash Tests/check-titles.sh
for d in Resources/*.lproj; do l=$(basename "$d" .lproj); [ "$l" = en ] || Tests/check-lproj.sh "$l" > /dev/null || { Tests/check-lproj.sh "$l"; exit 1; }; done
tmp=${TMPDIR:-/tmp}
FERRY_TEST_TMP=$(mktemp -d "${tmp%/}/ferry-tests.XXXXXX")
trap '[[ -n "$FERRY_TEST_TMP" ]] && rm -rf "$FERRY_TEST_TMP"' EXIT
touch "$FERRY_TEST_TMP/.ferry-tests-run"   # the tests use only a folder marked so (TestTemp in Tests/main.swift)
FERRY_TEST_TMP="$FERRY_TEST_TMP" FERRY_REPO="$PWD" FERRY_STRINGSDATA="$PWD/build/stringsdata" build/ferry-tests
