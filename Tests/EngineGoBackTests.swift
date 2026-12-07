import Foundation

private func release(_ tag: String, draft: Bool = false, pre: Bool = false, body: String? = nil,
                     asset: String = "MetalSharp-Wine-x-arm64.zip", date: String = "2026-12-01T10:00:00Z") -> GHRelease {
    GHRelease(tagName: tag, draft: draft, prerelease: pre,
              assets: [GHAsset(name: asset, browserDownloadUrl: "https://example.invalid/\(tag)", size: 1)],
              body: body, publishedAt: date)
}

func runEngineGoBackTests() {
    let matches = RuntimeKind.arm64.matches
    let list = [release("v15.0", body: "Needs macOS 99"), release("v14.1", pre: true), release("v14.0", date: "2026-12-07T01:02:00Z"),
                release("v13.5", draft: true), release("v13.0"), release("v12.5", asset: "MetalSharp-Wine-12.5-arm64.tar.xz"),
                release("v12.0", date: "2026-12-04T19:00:00Z"), release("v11.0")]
    let usable = EngineReleases.usable(list, mac: 27, matching: matches).map(\.release.tagName)
    check(usable == ["v14.0", "v13.0", "v12.0", "v11.0"], "usable_releases_filtered_newest_first")

    let earlier = EngineReleases.earlier(list, installed: "v14.0", mac: 27, matching: matches)
    check(earlier.map(\.tag) == ["v13.0", "v12.0", "v11.0"], "earlier_only_older_than_installed")
    check(earlier.dropFirst().first?.published == ISO8601DateFormatter().date(from: "2026-12-04T19:00:00Z"), "earlier_has_dates")
    check(EngineReleases.earlier(list, installed: "v11.0", mac: 27, matching: matches).isEmpty, "oldest_has_nothing_earlier")
    check(EngineReleases.earlier([release("v14.0")], installed: "v14.0", mac: 27, matching: matches).isEmpty, "single_release_nothing_earlier")
    check(EngineReleases.earlier(list, installed: "v13.2", mac: 27, matching: matches).map(\.tag) == ["v13.0", "v12.0", "v11.0"],
          "earlier_by_number_when_installed_not_listed")

    let tags = ["v14.0", "v13.0", "v12.0", "v11.0"]
    let skipped = EngineReleases.skippedAfterGoingBack([], tagsNewestFirst: tags, installed: "v14.0", chosen: "v12.0")
    check(skipped == ["v14.0", "v13.0"], "going_back_skips_installed_and_newer")
    check(EngineReleases.offered(tags, installed: "v12.0", skipped: skipped) == "v12.0"
          && !EngineReleases.isUpdate(installed: "v12.0", latest: "v12.0", skipped: skipped), "skipped_not_offered")
    check(!EngineReleases.isUpdate(installed: "v12.0", latest: "v14.0", skipped: skipped), "stale_skipped_latest_not_offered")
    let withNew = ["v15.0"] + tags
    let offered = EngineReleases.offered(withNew, installed: "v12.0", skipped: skipped)
    check(offered == "v15.0" && EngineReleases.isUpdate(installed: "v12.0", latest: offered, skipped: skipped), "newer_than_skipped_offered")
    check(EngineReleases.offered(tags, installed: "v12.0", skipped: ["v14.0"]) == "v13.0", "unskipped_newer_offered")
    check(EngineReleases.offered(["v14.0", "v13.0", "v12.0"], installed: "v12.0", skipped: ["v14.0", "v13.0", "v12.0"]) == "v12.0",
          "installed_stops_the_search")

    let behind = ["v15.0", "v14.0", "v13.0", "v12.0"]
    let leftOne = EngineReleases.skippedAfterGoingBack([], tagsNewestFirst: behind, installed: "v14.0", chosen: "v13.0")
    check(leftOne == ["v14.0"], "going_back_never_skips_newer_than_installed")
    check(EngineReleases.offered(behind, installed: "v13.0", skipped: leftOne) == "v15.0", "newer_than_installed_still_offered")
    check(EngineReleases.skippedAfterGoingBack([], tagsNewestFirst: ["v15.0", "v13.0", "v12.0"], installed: "v14.0", chosen: "v12.0")
          == ["v14.0", "v13.0"], "installed_not_listed_skips_by_number")

    check(EngineReleases.offered(["v13.0", "v12.0"], installed: "v14.0", skipped: []) == "v14.0"
          && !EngineReleases.isUpdate(installed: "v14.0", latest: "v14.0", skipped: []), "pulled_installed_older_not_offered")
    check(EngineReleases.offered(["v15.0", "v13.0"], installed: "v14.0", skipped: []) == "v15.0", "pulled_installed_newer_offered")
    check(!EngineReleases.isUpdate(installed: "v14.0", latest: "v13.0", skipped: []), "stale_older_latest_not_an_update")
    check(EngineReleases.isUpdate(installed: "v14.0", latest: "v14.1", skipped: [])
          && EngineReleases.isUpdate(installed: "Game-Porting-Toolkit", latest: "Game-Porting-Toolkit-2", skipped: []),
          "newer_or_uncomparable_still_an_update")

    let again = EngineReleases.skippedAfterGoingBack(skipped, tagsNewestFirst: tags, installed: "v12.0", chosen: "v13.0")
    check(!again.contains("v13.0") && again.contains("v14.0"), "picking_skipped_unskips")
    let down = EngineReleases.skippedAfterGoingBack(skipped, tagsNewestFirst: tags, installed: "v12.0", chosen: "v11.0")
    check(down == ["v14.0", "v13.0", "v12.0"], "going_further_back_keeps_skips")

    check(EngineReleases.installTarget(installed: "v12.0", updateAvailable: false) == "v12.0", "reinstall_keeps_installed_tag")
    check(EngineReleases.installTarget(installed: "v12.0", updateAvailable: true) == nil
          && EngineReleases.installTarget(installed: nil, updateAvailable: false) == nil, "update_and_install_take_newest")
}

func runEngineNamingTests() {
    for kind in RuntimeKind.allCases {
        let text = kind.blurb.lowercased()
        check(!text.contains("crossover") && !text.contains("codeweavers"), "blurb_names_no_crossover_\(kind.rawValue)")
    }
}
