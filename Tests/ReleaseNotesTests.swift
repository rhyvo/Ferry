import Foundation

func runReleaseNotesTests() {
    check(ReleaseNotes.releaseNotesURL(repo: "athei/mach9", tag: "v0.7.0")?.absoluteString == "https://github.com/athei/mach9/releases/tag/v0.7.0", "notes_url_mach9")
    check(RuntimeKind.mach9.notesURL(tag: "v0.7.0")?.absoluteString == "https://github.com/athei/mach9/releases/tag/v0.7.0", "notes_kind_mach9")
    for kind in RuntimeKind.allCases {
        check(kind.notesURL(tag: "v1.2")?.absoluteString == "https://github.com/\(kind.repo)/releases/tag/v1.2", "notes_kind_\(kind.rawValue)")
    }
    check(RuntimeKind.x64.notesURL(tag: "v7.0")?.host == "github.com", "notes_d3dmetal4")
    check(RuntimeKind.staging.notesURL(tag: "") == nil, "notes_empty_tag_nil")
    check(ReleaseNotes.url(repo: "not-a-repo", tag: "v1") == nil, "notes_bad_repo_nil")
    check(ReleaseNotes.url(repo: "", tag: "v1") == nil, "notes_empty_repo_nil")
    check(ReleaseNotes.releaseNotesURL(repo: "a/b", tag: "v1 beta#2")?.absoluteString == "https://github.com/a/b/releases/tag/v1%20beta%232", "notes_tag_encoded")
    check(ReleaseNotes.releaseNotesURL(repo: "a/b", tag: "x/y")?.absoluteString == "https://github.com/a/b/releases/tag/x%2Fy", "notes_tag_slash_encoded")
    check(ReleaseNotes.ferryURL(version: "1.5.6")?.absoluteString == "https://github.com/rhyvo/Ferry/releases/tag/v1.5.6", "notes_ferry")

    let items = ReleaseNotes.items(kinds: [.staging, .mach9], installed: [.staging: "11.15", .mach9: "v0.6.0"], latest: [.staging: "11.17", .mach9: "v0.7.0"])
    check(items.map(\.title) == ["Wine Staging", "Mach9 Wine (no Rosetta)"], "items_titles")
    check(items.map(\.change) == ["11.15 → 11.17", "v0.6.0 → v0.7.0"], "items_change")
    check(items[1].url?.absoluteString == "https://github.com/athei/mach9/releases/tag/v0.7.0", "items_url")
    check(ReleaseNotes.items(kinds: [.dxvk], installed: [:], latest: [:]).first?.change == "? → ?", "items_unknown_versions")
    check(ReleaseNotes.items(kinds: [.dxvk], installed: [:], latest: [:]).first?.url == nil, "items_unknown_no_link")

    check(ReleaseNotes.ferryAnnouncement(seen: nil, running: "1.6.0", setupDone: false) == .storeOnly, "ferry_fresh_install_silent")
    check(ReleaseNotes.ferryAnnouncement(seen: nil, running: "1.6.0", setupDone: true) == .announce, "ferry_first_upgrade_announces")
    check(ReleaseNotes.releaseNotesURL(repo: "ow ner/na\u{7F}me", tag: "v1") == nil, "notes_odd_repo_nil")
    check(ReleaseNotes.url(repo: "ow ner/name", tag: "v1") == nil, "notes_space_repo_nil")
    check(ReleaseNotes.ferryAnnouncement(seen: "1.5.6", running: "1.6.0", setupDone: true) == .announce, "ferry_newer_announces")
    check(ReleaseNotes.ferryAnnouncement(seen: "1.6.0", running: "1.6.0", setupDone: true) == .nothing, "ferry_same_nothing")
    check(ReleaseNotes.ferryAnnouncement(seen: "1.6.0", running: "1.5.6", setupDone: true) == .nothing, "ferry_older_nothing")
    check(ReleaseNotes.ferryAnnouncement(seen: "1.9", running: "1.10", setupDone: true) == .announce, "ferry_numeric_compare")
}
