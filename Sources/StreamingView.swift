import Combine
import SwiftUI

@MainActor
final class SunshineWatch: ObservableObject {
    static let shared = SunshineWatch()
    @Published private(set) var running: NSRunningApplication? = Sunshine.running()
    private var observation: AnyCancellable?

    private init() {
        observation = NSWorkspace.shared.publisher(for: \.runningApplications)
            .map { apps in apps.first { $0.bundleIdentifier == Sunshine.bundleID && !$0.isTerminated } }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] app in self?.running = app }
    }
}

@MainActor
final class SunshineReader: ObservableObject {
    @Published private(set) var snapshot: Sunshine.Snapshot?
    private let queue = DispatchQueue(label: "app.ferry.sunshine-files", qos: .userInitiated)

    func refresh() {
        queue.async {
            let read = Sunshine.snapshot()
            DispatchQueue.main.async { if self.snapshot != read { self.snapshot = read } }
        }
    }
}

struct StreamingSettings: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var runtimes: RuntimeManager
    @ObservedObject private var watch = SunshineWatch.shared
    @StateObject private var reader = SunshineReader()
    @State private var windowVisible = true
    @State private var pairing = false
    @State private var removingExtra = false
    @State private var quitting: Bool? = nil
    @State private var quitError: String? = nil
    @State private var endingStream: Bool? = nil

    @State private var checking = false
    private var busy: Bool { checking || quitting != nil }

    private var files: Sunshine.Snapshot { reader.snapshot ?? Sunshine.Snapshot() }
    private var running: NSRunningApplication? { watch.running }
    private var installed: Bool { runtimes.info[.sunshine] != nil }
    private var isRunning: Bool { running != nil }
    private var refused: [Sunshine.Permission] { Sunshine.Permission.refused(in: files.findings) }
    private var installNeeds: String? {
        Sunshine.installNeeds(available: Sunshine.availableHere, setupComplete: model.setupComplete, setupRunning: model.setupRunning,
                              busy: model.installingComponent != nil || model.updating)
    }
    private var openNeeds: String? { Sunshine.pairNeeds(installed: installed, running: isRunning) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                statusCard

                SectionHeading(String(localized: "Set Up"),
                               info: String(localized: "Moonlight, a free app for phones, tablets and TVs, plays from Sunshine on this Mac. Each game in your library shows in Moonlight's list; choosing one starts it in Ferry."))
                Card { checklist }

                SectionHeading(String(localized: "Permissions"),
                               info: String(localized: "Turn on Sunshine in each pane, then click Restart Sunshine: macOS applies a change only when Sunshine starts again. Ferry reads Sunshine's log and names a permission macOS refused."))
                Card { permissions }

                SectionHeading(String(localized: "Games"),
                               info: String(localized: "Ferry keeps the list up to date as you add, rename and remove games, next to any apps you added in Sunshine yourself. Sunshine reads it when it starts."))
                Card { games }

                SectionHeading(String(localized: "Controllers"))
                Card {
                    CardRow(symbol: "gamecontroller") {
                        Text("Sunshine on a Mac passes on the other device's touch, keyboard and mouse. A controller held at the other device needs LizardByte's separate, paid virtual controller driver, which Ferry doesn't install. A controller connected to the Mac itself works as usual.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(20)
        }
        .sheet(isPresented: $pairing, onDismiss: refresh) { SunshinePairSheet() }
        .sheet(isPresented: $removingExtra, onDismiss: refresh) { SunshineRemoveExtraSheet(devices: files.devices) }
        .confirmationDialog("End the stream?", isPresented: Binding(get: { endingStream != nil }, set: { if !$0 { endingStream = nil } }),
                            presenting: endingStream) { reopen in
            Button(reopen ? String(localized: "Restart Sunshine") : String(localized: "Quit Sunshine"), role: .destructive) { quit(reopen: reopen) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("A device is streaming from this Mac. Its stream will end.")
        }
        .onChange(of: model.games) { _, _ in refresh() }
        .onChange(of: runtimes.info[.sunshine]?.version) { _, _ in refresh() }
        .onChange(of: running?.processIdentifier) { _, _ in refresh() }
        .background(WindowVisibility { windowVisible = $0 })
        .task(id: windowVisible) {
            while windowVisible && !Task.isCancelled {
                refresh()
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    private var statusCard: some View {
        let (symbol, color, state) = status
        let spinning = quitting != nil || model.installingComponent == .sunshine
        let kind: FerryStatus.Kind = spinning ? .working : color == .green ? .ok : color == .orange ? .attention : .neutral
        return StatusCard(symbol: symbol, tint: color,
                          title: installed ? String(localized: "Sunshine \(runtimes.info[.sunshine]?.version ?? "")") : String(localized: "Sunshine"),
                          status: FerryStatus(kind: kind, symbol: symbol, text: state)) {
            primaryButton
            Button { restart(reopen: false) } label: { Label("Quit Sunshine", systemImage: "power") }
                .disabled(!isRunning || busy)
                .help(openNeeds ?? "")
        } secondary: {
            Button { NSWorkspace.shared.open(Sunshine.webUI) } label: { Label("Open Sunshine's Page", systemImage: "globe") }
                .disabled(!isRunning)
                .help(openNeeds ?? "")
            Button { pairing = true } label: { Label("Pair a Device…", systemImage: "link") }
                .disabled(openNeeds != nil)
                .help(openNeeds ?? "")
        } notes: {
            if !installed, model.installingComponent != .sunshine, let needs = installNeeds {
                Text(needs).font(.caption).foregroundStyle(.secondary)
            } else if let openNeeds {
                Text(openNeeds).font(.caption).foregroundStyle(.secondary)
            }
            if let quitError {
                Label(quitError, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if installed && files.confUnreadable {
                Label("Ferry couldn't read Sunshine's settings file (sunshine.conf), so it left it as it is and couldn't limit Sunshine's page to this Mac. Make Sunshine's username and password right after opening it, or set Origin Web UI Allowed to PC in Sunshine's settings.",
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Text(Sunshine.availableHere ? String(localized: "Optional. Streams this Mac's screen to Moonlight; Settings ▸ Engines updates or removes it.")
                 : String(localized: "Needs macOS 14.2 or later."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var status: (String, Color, String) {
        if quitting == true { return ("arrow.clockwise.circle", .orange, String(localized: "Restarting…")) }
        if quitting == false { return ("power.circle", .orange, String(localized: "Quitting…")) }
        if model.installingComponent == .sunshine { return ("arrow.down.circle", .secondary, String(localized: "Installing…")) }
        if !installed { return ("arrow.down.circle", .secondary, String(localized: "Not installed")) }
        if !isRunning { return ("moon.zzz", .orange, String(localized: "Installed, not open")) }
        if !refused.isEmpty {
            let names = ListFormatter.localizedString(byJoining: refused.map(\.title))
            return ("exclamationmark.triangle.fill", .orange, String(localized: "Open, but macOS didn't allow \(names)"))
        }
        return ("checkmark.circle.fill", .green, String(localized: "Open"))
    }

    @ViewBuilder
    private var primaryButton: some View {
        if model.installingComponent == .sunshine {
            EmptyView()
        } else if !installed {
            Button { model.installComponentNow(.sunshine) } label: { Label("Install Sunshine", systemImage: "arrow.down.circle") }
                .buttonStyle(.borderedProminent)
                .disabled(installNeeds != nil)
                .help(installNeeds ?? String(localized: "Downloads LizardByte's own Sunshine app (about 40 MB). Ferry checks it's signed by LizardByte."))
        } else if !isRunning {
            Button { quitError = nil; model.openSunshine() } label: { Label("Open Sunshine", systemImage: "play.circle") }
                .buttonStyle(.borderedProminent)
                .disabled(busy)
        } else {
            Button { restart(reopen: true) } label: { Label("Restart Sunshine", systemImage: "arrow.clockwise") }
                .disabled(busy)
                .help("Quits Sunshine and opens it again, so it uses the permissions you allowed and the newest game list.")
        }
    }

    private func restart(reopen: Bool) {
        guard !busy else { return }
        checking = true
        Task { @MainActor in
            let streaming = await model.sunshineIsStreaming()
            checking = false
            if streaming { endingStream = reopen } else { quit(reopen: reopen) }
        }
    }

    private func quit(reopen: Bool) {
        guard !busy else { return }
        quitError = nil
        quitting = reopen
        Task { @MainActor in
            quitError = await model.quitSunshine(reopen: reopen)
            quitting = nil
            refresh()
        }
    }

    @ViewBuilder
    private var checklist: some View {
        let screenOK = isRunning && files.logRead && !refused.contains(.screenRecording)
        let names = Sunshine.deviceNames(files.devices)
        let duplicates = Sunshine.duplicateFindings(files.devices)
        ChecklistStep(number: 1, done: installed, title: String(localized: "Install Sunshine"),
                      caption: String(localized: "Downloads LizardByte's own Sunshine app (about 40 MB). Ferry checks it's signed by LizardByte."))
        CardDivider(inset: 48)
        ChecklistStep(number: 2, done: isRunning, title: String(localized: "Open Sunshine"),
                      caption: String(localized: "macOS asks to let Sunshine record the screen and the Mac's sound, and find devices on your network: click Allow."))
        CardDivider(inset: 48)
        ChecklistStep(number: 3, done: false, title: String(localized: "Allow what Sunshine needs")) {
            VStack(alignment: .leading, spacing: 8) {
                subStep(done: screenOK, Sunshine.Permission.screenRecording.title,
                        caption: String(localized: "The picture and the Mac's sound."), permission: .screenRecording)
                subStep(done: false, String(localized: "Accessibility (Device Control and Data Access)"),
                        caption: String(localized: "Needed for touch, keyboard and mouse from the other device. Ferry can't check it: look for Sunshine turned on in that pane."),
                        permission: .accessibility)
            }
        }
        CardDivider(inset: 48)
        ChecklistStep(number: 4, done: files.accountMade == true, title: String(localized: "Make Sunshine's username and password"),
                      caption: String(localized: "Click Open Sunshine's Page, make them there and keep them."),
                      info: sentences(String(localized: "Your browser warns that the connection isn't private, because Sunshine uses its own certificate: choose to continue to localhost (in Safari: Show Details, then visit this website)."),
                                      String(localized: "When it installs Sunshine, Ferry sets Sunshine's page to open only on this Mac, so nobody else on your network can make its sign-in first. Sunshine's own setting Origin Web UI Allowed changes that.")))
        CardDivider(inset: 48)
        ChecklistStep(number: 5, done: !names.isEmpty && duplicates.isEmpty, title: String(localized: "Pair a device"),
                      caption: names.isEmpty ? String(localized: "In Moonlight on the phone, tablet or TV, choose this Mac, then click Pair a Device… and type the PIN it shows.")
                                             : String(localized: "Paired: \(ListFormatter.localizedString(byJoining: names))"),
                      info: String(localized: "The device must be on the same Wi-Fi as this Mac. School, work and public Wi-Fi usually stop devices reaching each other: use a home network, or the phone's Personal Hotspot with the Mac joined to it.")) {
            if !duplicates.isEmpty {
                HStack(alignment: .top) {
                    Label(duplicates.joined(separator: " "), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.medium)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Remove Extra Pairings") { removingExtra = true }
                        .disabled(!isRunning)
                        .help(openNeeds ?? String(localized: "Ferry keeps the newest pairing of each device and removes the others through Sunshine. Pairings of other devices aren't touched."))
                }
            }
        }
        CardDivider(inset: 48)
        ChecklistStep(number: 6, done: false, title: String(localized: "Choose a game in Moonlight"),
                      caption: String(localized: "Ferry starts it, and the other screen shows this Mac's screen."))
    }

    private func subStep(done: Bool, _ title: String, caption: String, permission: Sunshine.Permission) -> some View {
        ChecklistSubStep(done: done, title: title, caption: caption) {
            Button("Open Settings") { NSWorkspace.shared.open(permission.settingsURL) }.controlSize(.small)
        }
    }

    @ViewBuilder
    private var permissions: some View {
        ForEach(Array(Sunshine.Permission.allCases.enumerated()), id: \.element) { i, p in
            let finding = files.findings.first { $0.id == "sunshine-\(p.rawValue)" }
            if i > 0 { CardDivider() }
            CardRow(symbol: finding == nil ? symbol(p) : "exclamationmark.triangle.fill", color: finding == nil ? .secondary : .orange) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title)
                    Text(p.why).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if let finding {
                        Text(finding.title).font(.caption.weight(.semibold)).foregroundStyle(.orange)
                            .help(finding.evidence)
                    }
                }
                Spacer()
                Button("Open Settings") { NSWorkspace.shared.open(p.settingsURL) }
            }
        }
    }

    private func symbol(_ p: Sunshine.Permission) -> String {
        switch p {
        case .screenRecording: return "rectangle.dashed.badge.record"
        case .systemAudio: return "speaker.wave.2"
        case .accessibility: return "hand.tap"
        case .localNetwork: return "network"
        case .microphone: return "mic"
        }
    }

    @ViewBuilder
    private var games: some View {
        CardRow(symbol: "list.bullet.rectangle") {
            Text(String(localized: "\(files.games) games are in Sunshine's list."))
                .opacity(reader.snapshot == nil ? 0 : 1)
            Spacer()
        }
        if Sunshine.restartNeeded(listChanged: files.listChanged, sunshineStarted: running?.launchDate) {
            CardDivider()
            CardRow(symbol: "arrow.clockwise.circle", color: .orange) {
                Text("Sunshine is open with an older list. Restart it to see the change in Moonlight.")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Restart Sunshine") { restart(reopen: true) }.disabled(busy)
            }
        }
    }

    private func refresh() { reader.refresh() }
}

struct SunshineRemoveExtraSheet: View {
    let devices: [Sunshine.PairedDevice]
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var watch = SunshineWatch.shared
    @State private var user = ""
    @State private var password = ""
    @State private var busy = false
    @State private var message: String? = nil
    @State private var done = false

    var body: some View {
        let findings = Sunshine.duplicateFindings(devices)
        VStack(alignment: .leading, spacing: 14) {
            Text("Remove Extra Pairings").font(.title3.weight(.semibold))
            Text(sentences(findings.joined(separator: " "), String(localized: "Ferry keeps the newest pairing of each device and removes the others through Sunshine. Pairings of other devices aren't touched.")))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Sign in with the username and password you made on Sunshine's page. Ferry uses them only while this window is open.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Username", text: $user)
            SecureField("Password", text: $password)
            HStack {
                Button("Remove Extra Pairings") { remove() }
                    .buttonStyle(.borderedProminent)
                    .disabled(busy || done || user.isEmpty || password.isEmpty || watch.running == nil)
                if busy { ProgressView().controlSize(.small) }
            }
            if watch.running == nil, let needs = Sunshine.pairNeeds(installed: true, running: false) {
                Text(needs).font(.caption).foregroundStyle(.secondary)
            }
            if let message {
                Text(message).font(.callout).foregroundStyle(done ? .green : .orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(done ? String(localized: "Done") : String(localized: "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func remove() {
        busy = true
        Task { @MainActor in
            let (text, ok) = await ExtraPairings.remove(with: SunshineClient(user: user, password: password))
            message = text
            done = ok
            busy = false
        }
    }
}

@MainActor
enum ExtraPairings {
    static func remove(with client: SunshineClient) async -> (String, Bool) {
        let devices = Sunshine.pairedDevices(state: try? Data(contentsOf: Sunshine.stateFile))
        let extra = Sunshine.extraPairings(devices)
        let skipped = Sunshine.sharedUUIDExtras(devices)
        let skippedNote = skipped.isEmpty ? "" : String(localized: "Ferry left the extra pairings of \(ListFormatter.localizedString(byJoining: Sunshine.deviceNames(skipped))) alone: their ID is shared with another pairing, so Sunshine would remove both. Remove them on Sunshine's own page.")
        guard !extra.isEmpty else {
            return skipped.isEmpty ? (String(localized: "No device is paired more than once now."), true) : (skippedNote, false)
        }
        do {
            let removed = try await client.removeExtraPairings(extra)
            guard !removed.isEmpty else {
                return (sentences(String(localized: "Sunshine didn't remove any pairing. Remove the extra pairings on Sunshine's own page instead."), skippedNote), false)
            }
            let names = ListFormatter.localizedString(byJoining: Sunshine.deviceNames(removed))
            return (sentences(String(localized: "Removed the extra pairings of \(names). Moonlight on that device can connect again."), skippedNote), skipped.isEmpty)
        } catch {
            return (error.localizedDescription, false)
        }
    }
}

struct SunshinePairSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var user = ""
    @State private var password = ""
    @State private var devices: [Sunshine.Pairing]? = nil
    @State private var chosen: String? = nil
    @State private var pin = ""
    @State private var busy = false
    @State private var message: String? = nil
    @State private var paired = false
    @State private var duplicates: [String] = []
    @State private var extraMessage: (text: String, ok: Bool)? = nil
    @ObservedObject private var watch = SunshineWatch.shared

    private var client: SunshineClient { SunshineClient(user: user, password: password) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pair a Device").font(.title3.weight(.semibold))
            Text("Sign in with the username and password you made on Sunshine's page. Ferry uses them only while this window is open.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Username", text: $user)
            SecureField("Password", text: $password)
            Button(devices == nil ? String(localized: "Look for Devices") : String(localized: "Look Again")) { look() }
                .disabled(busy || user.isEmpty || password.isEmpty || watch.running == nil)
            if watch.running == nil, let needs = Sunshine.pairNeeds(installed: true, running: false) {
                Text(needs).font(.caption).foregroundStyle(.secondary)
            }
            if let devices {
                if devices.isEmpty {
                    Text("No device is waiting. In Moonlight, choose this Mac so it shows a PIN, then click Look Again.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Picker("Device", selection: $chosen) {
                        ForEach(devices) { d in
                            Text(d.name.isEmpty ? d.address : "\(d.name) (\(d.address))").tag(Optional(d.id))
                        }
                    }
                    TextField("PIN Moonlight shows", text: $pin)
                    Button("Pair") { pair() }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy || chosen == nil || !Sunshine.isValidPIN(pin))
                }
            }
            if busy { ProgressView().controlSize(.small) }
            if let message {
                Text(message).font(.callout).foregroundStyle(paired ? .green : .orange).fixedSize(horizontal: false, vertical: true)
            }
            if !duplicates.isEmpty {
                Label(sentences(duplicates.joined(separator: " "), String(localized: "Ferry keeps the newest pairing of each device and removes the others through Sunshine. Pairings of other devices aren't touched.")),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                Button("Remove Extra Pairings") { removeExtra() }
                    .disabled(busy || extraMessage?.ok == true || watch.running == nil)
            }
            if let extraMessage {
                Text(extraMessage.text).font(.callout).foregroundStyle(extraMessage.ok ? .green : .orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(paired ? String(localized: "Done") : String(localized: "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func look() {
        busy = true
        message = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                let found = try await client.pairings()
                devices = found
                if chosen == nil || !found.contains(where: { $0.id == chosen }) { chosen = found.first?.id }
            } catch { message = error.localizedDescription }
        }
    }

    private func pair() {
        guard let device = devices?.first(where: { $0.id == chosen }) else { return }
        busy = true
        message = String(localized: "Pairing… Keep Moonlight open on the device.")
        Task { @MainActor in
            defer { busy = false }
            do {
                paired = try await client.pair(device, pin: pin)
                message = paired ? String(localized: "Paired. Choose a game in Moonlight to play it on that screen.")
                                 : String(localized: "That didn't pair: check the PIN Moonlight shows, or choose this Mac in Moonlight again for a new one, then click Look Again.")
                if !paired { devices = nil; pin = "" }
                if paired { duplicates = Sunshine.duplicateFindings(Sunshine.pairedDevices(state: try? Data(contentsOf: Sunshine.stateFile))) }
            } catch { message = error.localizedDescription }
        }
    }

    private func removeExtra() {
        busy = true
        Task { @MainActor in
            defer { busy = false }
            let (text, ok) = await ExtraPairings.remove(with: client)
            extraMessage = (text, ok)
        }
    }
}
