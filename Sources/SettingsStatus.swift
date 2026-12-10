import Foundation

enum EngineCardStatus {
    static func of(installed: String?, latest: String?, inUse: Bool, tracksUsage: Bool, usageShownElsewhere: Bool = false) -> FerryStatus {
        guard let installed else {
            return FerryStatus(kind: .neutral, symbol: "arrow.down.circle", text: String(localized: "Not installed"))
        }
        if let latest, latest != installed {
            return FerryStatus(kind: .attention, symbol: "arrow.up.circle", text: String(localized: "\(installed) → \(latest) available"))
        }
        if usageShownElsewhere {
            return FerryStatus(kind: inUse ? .ok : .neutral, symbol: inUse ? "checkmark.circle.fill" : "moon.zzz", text: String(localized: "Installed"))
        }
        if inUse { return FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: String(localized: "Installed · In use")) }
        if tracksUsage { return FerryStatus(kind: .neutral, symbol: "moon.zzz", text: String(localized: "Installed · Not in use")) }
        return FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: String(localized: "Installed"))
    }
}

enum UpdatesStatus {
    static func of(updates: Int, checking: Bool) -> FerryStatus {
        if checking {
            return FerryStatus(kind: .working, symbol: "arrow.triangle.2.circlepath", text: String(localized: "Checking for updates…"))
        }
        if updates == 0 { return FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: String(localized: "Everything is up to date")) }
        return FerryStatus(kind: .attention, symbol: "arrow.down.circle", text: String(localized: "\(updates) updates available"))
    }
}

enum ComponentsSummary {
    static func of(missing: [String], notInstalledRecommended: Int, loaded: Bool = true) -> FerryStatus {
        guard loaded else { return FerryStatus(kind: .working, symbol: "shippingbox", text: String(localized: "Loading…")) }
        if !missing.isEmpty {
            let names = ListFormatter.localizedString(byJoining: missing.count <= 3 ? missing
                : Array(missing.prefix(2)) + [String(localized: "\(missing.count - 2) more", comment: "The last item of a shortened list of names")])
            return FerryStatus(kind: .attention, symbol: "arrow.down.circle", text: String(localized: "Not installed yet: \(names)"))
        }
        if notInstalledRecommended > 0 {
            return FerryStatus(kind: .neutral, symbol: "checkmark.circle", text: String(localized: "All ticked components are installed"))
        }
        return FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: String(localized: "All recommended components are installed"))
    }
}

enum AssistantStatus {
    static func of(blocker: String?) -> FerryStatus {
        guard let blocker else { return FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: String(localized: "Ready")) }
        return FerryStatus(kind: .attention, symbol: "exclamationmark.circle", text: blocker)
    }
}

enum GameSheetStatus {
    static func of(name: String, starting: Bool, runningFor: String?, engineInstalled: Bool, blocker: String?) -> FerryStatus {
        if starting { return FerryStatus(kind: .working, symbol: "hourglass", text: String(localized: "Starting \(name)…")) }
        if let runningFor {
            return FerryStatus(kind: .ok, symbol: "play.circle.fill", text: String(localized: "Running · \(runningFor)"))
        }
        if let blocker { return FerryStatus(kind: .attention, symbol: "exclamationmark.circle", text: blocker) }
        if !engineInstalled {
            return FerryStatus(kind: .neutral, symbol: "arrow.down.circle", text: String(localized: "Ready · its engine downloads at the first start"))
        }
        return FerryStatus(kind: .ok, symbol: "checkmark.circle.fill", text: String(localized: "Ready"))
    }
}
