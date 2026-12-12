import AppKit
import SwiftUI

struct TroubleshootView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    let gameID: UUID

    @State private var symptom: Symptom? = nil
    @State private var done: Set<String> = []
    @State private var findings: [LogFinding] = []

    private var game: Game? { model.game(gameID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: FerryUI.headerSpacing) {
                if let g = game { GameIconView(game: g, side: FerryUI.tileSize) }
                VStack(alignment: .leading, spacing: FerryUI.textGap) {
                    Text(symptom.map { translated($0.title) } ?? String(localized: "What's happening with \(game?.name ?? String(localized: "it"))?"))
                        .font(.title3.weight(.semibold))
                        .lineLimit(2)
                    if let g = game { Text(model.usesLinuxEngine(g) ? String(localized: "\(g.name) · \(model.resolvedEngine(g).short) on the Linux engine") : "\(g.name) · \(model.resolvedEngine(g).short)").foregroundStyle(.secondary) }
                }
                .font(.callout)
                Spacer()
                if symptom != nil {
                    Button { symptom = nil; done = [] } label: { Label("Back", systemImage: "chevron.backward") }
                }
            }
            .padding(.horizontal, FerryUI.pagePadding)
            .padding(.vertical, FerryUI.padding)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: FerryUI.spacing) {
                    if let g = game {
                        if !findings.isEmpty { logSection(g) }
                        if let symptom { steps(for: symptom, g) } else { symptomList }
                    }
                }
                .padding(FerryUI.pagePadding)
            }
            .onAppear { if let g = game { findings = model.logFindings(g); model.lookAtGameFolder(g.exePath) } }
            .task { await model.refreshAntiCheatList() }
            #if !FERRY_RELEASE
            .devTroubleshoot(symptom: $symptom)
            #endif
            Divider()
            HStack(spacing: FerryUI.controlSpacing) {
                if let g = game {
                    Button {
                        model.openAssistant(for: g.id)
                        dismiss()
                    } label: { Label("Ask the assistant", systemImage: "sparkles") }
                    .help("Opens the assistant at the bottom of Ferry's window about this \(g.shownNoun): it can read the log and settings, and suggest or make changes")
                    Button { NSWorkspace.shared.open(bugReportURL(g)) } label: { Label("Report a Bug…", systemImage: "ladybug") }
                        .help("Opens a bug report on Ferry's GitHub with this \(g.shownNoun)'s details filled in (no file paths). You can read and change everything before sending it.")
                }
                Spacer(minLength: FerryUI.controlSpacing)
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(FerryUI.padding)
        }
        .frame(width: 560, height: 520)
    }

    private func bugReportURL(_ g: Game) -> URL {
        var c = URLComponents(string: "https://github.com/rhyvo/Ferry/issues/new")!
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var items = [
            URLQueryItem(name: "template", value: "bug_report.yml"),
            URLQueryItem(name: "ferry-version", value: version),
            URLQueryItem(name: "mac", value: "\(Self.macModel), macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"),
            URLQueryItem(name: "game", value: g.name),
            URLQueryItem(name: "engine", value: model.subtitle(for: g)),
        ]
        if let symptom {
            items.append(URLQueryItem(name: "title", value: "\(g.name): \(symptom.title)"))
            items.append(URLQueryItem(name: "what-happened", value: symptom.title + "\n\n"))
        }
        c.queryItems = items
        return c.url!
    }

    private static var macModel: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var name = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &name, &size, nil, 0)
        return String(cString: name)
    }

    private var symptomList: some View {
        Card {
            CardRows {
                ForEach(Symptom.shownHere) { s in
                    CardRowDivider(inset: FerryUI.rowHorizontal + FerryUI.iconColumn + FerryUI.spacing)
                    Button { symptom = s } label: {
                        HStack(alignment: .center, spacing: FerryUI.spacing) {
                            Image(systemName: s.icon).frame(width: FerryUI.iconColumn).foregroundStyle(.tint)
                            Text(translated(s.title))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, FerryUI.rowHorizontal)
                        .padding(.vertical, FerryUI.rowVertical)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func steps(for symptom: Symptom, _ g: Game) -> some View {
        let list = TroubleshootFixes.steps(for: symptom, model.fixContext(g, for: symptom))
        return ForEach(list, id: \.id) { render($0, g) }
    }

    @ViewBuilder
    private func render(_ s: FixStep, _ g: Game) -> some View {
        switch s.action {
        case .note:
            note(s.detail)
        case .settings(let changes):
            let isToggle = s.button == FixStep.turnOn || s.button == FixStep.turnOff
            stepCard(stepIcon(s, g), title: s.title, detail: s.needs.map { sentences(s.detail, $0) } ?? s.detail) {
                if isToggle {
                    Button(s.button) { change(g) { TroubleshootFixes.apply(changes, to: &$0.settings) }; done.insert(s.id) }
                        .disabled(s.inEffect || s.needs != nil)
                    if done.contains(s.id) { Text("Start the \(g.shownNoun) to try it").font(.caption).foregroundStyle(.secondary) }
                    else if s.inEffect { Text(s.button == FixStep.turnOn ? "Already on" : "Already off").font(.caption).foregroundStyle(.secondary) }
                } else {
                    Button(s.button) { change(g) { TroubleshootFixes.apply(changes, to: &$0.settings) }; done.insert(s.id) }
                        .disabled((s.inEffect && !done.contains(s.id)) || s.needs != nil)
                    if done.contains(s.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    else if s.inEffect { Text("Already on").font(.caption).foregroundStyle(.secondary) }
                }
            }
        case .picker(let key, let choices):
            let current = SettingsCatalog.entry(key)?.get(g.settings).text ?? ""
            let label = key == "maxTessellation" && current == "\(SettingsCatalog.tessellationLevels[0])" ? current
                : choices.first { $0.value == current }?.label ?? (key == "maxTessellation" ? current : choices.first?.label ?? "")
            stepCard(stepIcon(s, g), title: s.title, detail: s.detail) {
                Menu(label) {
                    ForEach(choices, id: \.value) { choice in
                        Button(choice.label) {
                            change(g) { TroubleshootFixes.apply([SettingChange(key: key, value: choice.value)], to: &$0.settings) }
                            done.insert(s.id)
                        }
                        if choice == choices.first { Divider() }
                    }
                }
                .fixedSize()
                if done.contains(s.id) { Text("Start the \(g.shownNoun) to try it").font(.caption).foregroundStyle(.secondary) }
            }
        case .install(let component, let then):
            let c = Component(rawValue: component)
            let detail = c.flatMap { c in
                then.isEmpty ? nil : sentences(s.detail, String(localized: "Ferry downloads it once first (\(c.shownTitle), about \(DiskUsage.text(Int64(c.approxBytes)))); then turn it on here."))
            } ?? s.detail
            stepCard(stepIcon(s, g), title: s.title, detail: s.needs.map { sentences(detail, $0) } ?? detail) {
                Button(c != nil && model.installingComponent == c ? String(localized: "Installing…") : s.button) {
                    if let c { model.installComponentNow(c) }
                }
                .disabled(s.needs != nil || model.installingComponent != nil || model.setupRunning || model.updating)
            }
        case .library(let component):
            stepCard(stepIcon(s, g), title: s.title, detail: s.detail) {
                Button(s.button) {
                    guard let c = Component(rawValue: component), !model.preparing.contains(g.id) else { return }
                    model.apply(.library(c), to: g.id)
                    done.insert(s.id)
                }
                .disabled(model.preparing.contains(g.id))
                if model.preparing.contains(g.id) && done.contains(s.id) { Text("Reinstalling…").font(.caption).foregroundStyle(.secondary) }
                else if done.contains(s.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
            }
        case .open(let target):
            stepCard(stepIcon(s, g), title: s.title, detail: s.detail) {
                Button(s.button) {
                    switch target {
                    case .desktopAndDock:
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") { NSWorkspace.shared.open(url) }
                    case .battery:
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(url) }
                    case .log:
                        model.showLog(g.id, "game")
                    case .ferryStorage:
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.showStorage = true }
                    case .macStorage:
                        NSWorkspace.shared.open(AppModel.macStorageSettings)
                    case .notifications:
                        NSWorkspace.shared.open(AppModel.notificationSettings)
                    case .macPrivacy(let name):
                        if let p = Sunshine.Permission(rawValue: name) { NSWorkspace.shared.open(p.settingsURL) }
                    case .streamingSettings:
                        dismiss()
                        SettingsView.open(tab: "streaming", with: openSettings)
                    }
                    done.insert(s.id)
                }
                if done.contains(s.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
            }
        }
    }

    @ViewBuilder
    private func logSection(_ g: Game) -> some View {
        SectionHeading(String(localized: "Found in the log"))
        ForEach(findings) { f in
            stepCard(findingIcon(f, g), title: f.title, detail: f.detail) {
                switch f.fix {
                case .library:
                    Button("Install") { model.apply(f.fix, to: g.id); done.insert("log-" + f.id) }
                        .disabled(done.contains("log-" + f.id))
                    if done.contains("log-" + f.id) { Text("Installing…").font(.caption).foregroundStyle(.secondary) }
                case .engine(let engine):
                    Button(model.resolvedEngine(g) == engine ? "Switched" : "Try \(engine.short)") {
                        model.apply(f.fix, to: g.id); done.insert("log-" + f.id)
                    }
                    .disabled(model.resolvedEngine(g) == engine)
                case .webView2:
                    if model.webView2Installed {
                        Button("Turn On") { model.apply(f.fix, to: g.id); done.insert("log-" + f.id) }
                            .disabled(g.settings.webView2)
                        if g.settings.webView2 { Text("Already on").font(.caption).foregroundStyle(.secondary) }
                    } else {
                        Button(model.installingComponent == .webView2 ? "Installing…" : "Install WebView2") { model.installComponentNow(.webView2) }
                            .disabled(model.installingComponent != nil || model.setupRunning || model.updating)
                    }
                case .useDX9:
                    Button(g.settings.useDX9 ? "Turned On" : "Use DirectX 9") { model.apply(f.fix, to: g.id); done.insert("log-" + f.id) }
                        .disabled(g.settings.useDX9)
                case .reportMultiplyAdd:
                    Button(g.settings.reportMultiplyAdd ? "Turned On" : "Turn On") { model.apply(f.fix, to: g.id); done.insert("log-" + f.id) }
                        .disabled(g.settings.reportMultiplyAdd)
                case .reportAllDX9Features:
                    Button(g.settings.reportAllDX9Features ? "Turned On" : "Turn On Fallback") { model.apply(f.fix, to: g.id); done.insert("log-" + f.id) }
                        .disabled(g.settings.reportAllDX9Features)
                case .linuxEngine:
                    let on = model.usesLinuxEngine(g) || done.contains("log-" + f.id)
                    Button(on ? "Turned On" : "Turn On Linux Engine") { model.apply(f.fix, to: g.id); done.insert("log-" + f.id) }
                        .disabled(on)
                        .help("Sets the engine to Mullion and turns on Anti-cheat (Linux engine, beta). Turn it off again in the game's settings.")
                case .fastSyncOff:
                    Button(g.settings.fastSync ? "Turn Off Fast Sync" : "Turned Off") { model.apply(f.fix, to: g.id); done.insert("log-" + f.id) }
                        .disabled(!g.settings.fastSync)
                case .freeSpace:
                    Button("Free Up Space…") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.showStorage = true }
                    }
                    Button("Storage Settings") { NSWorkspace.shared.open(AppModel.macStorageSettings) }
                        .help("macOS ▸ System Settings ▸ General ▸ Storage: what takes room on your Mac, and the Trash")
                case .none:
                    EmptyView()
                }
            } below: {
                Text(f.evidence.trimmingCharacters(in: .whitespaces).prefix(180))
                    .font(.caption.monospaced()).foregroundStyle(.tertiary).lineLimit(2).textSelection(.enabled)
                    .padding(.leading, FerryUI.iconColumn + FerryUI.spacing)
            }
        }
        if symptom == nil { Divider().padding(.vertical, FerryUI.captionGap) }
    }

    private func stepCard<Buttons: View, Below: View>(_ icon: StepIcon, title: String, detail: String,
                                                      @ViewBuilder buttons: () -> Buttons,
                                                      @ViewBuilder below: () -> Below) -> some View {
        Card {
            VStack(alignment: .leading, spacing: FerryUI.captionGap) {
                HStack(alignment: .center, spacing: FerryUI.spacing) {
                    icon.frame(width: FerryUI.iconColumn)
                    VStack(alignment: .leading, spacing: FerryUI.textGap) {
                        Text(title).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
                        Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: FerryUI.controlSpacing)
                    VStack(alignment: .trailing, spacing: FerryUI.captionGap) { buttons() }
                }
                below()
            }
            .padding(.horizontal, FerryUI.rowHorizontal)
            .padding(.vertical, FerryUI.rowVertical)
        }
    }

    private func stepCard<Buttons: View>(_ icon: StepIcon, title: String, detail: String,
                                         @ViewBuilder buttons: () -> Buttons) -> some View {
        stepCard(icon, title: title, detail: detail, buttons: buttons) { EmptyView() }
    }

    private func stepIcon(_ s: FixStep, _ g: Game) -> StepIcon {
        if case .library = s.action, model.preparing.contains(g.id) && done.contains(s.id) { return .working }
        if done.contains(s.id) || s.inEffect { return StepIcon(symbol: "checkmark.circle.fill", kind: .ok) }
        if s.needs != nil { return StepIcon(symbol: "lock", kind: .neutral) }
        switch s.action {
        case .settings, .picker: return StepIcon(symbol: "slider.horizontal.3", kind: .neutral)
        case .install: return StepIcon(symbol: "arrow.down.circle", kind: .neutral)
        case .library: return StepIcon(symbol: "arrow.clockwise", kind: .neutral)
        case .open: return StepIcon(symbol: "arrow.up.forward.app", kind: .neutral)
        case .note: return StepIcon(symbol: "info.circle", kind: .neutral)
        }
    }

    private func findingIcon(_ f: LogFinding, _ g: Game) -> StepIcon {
        let inEffect = f.fix.inEffect(g.settings, engine: model.resolvedEngine(g), linuxEngine: model.usesLinuxEngine(g),
                                      linuxEngineInstalled: model.linuxEngineWine() != nil, webView2Installed: model.webView2Installed, free: model.freeBytes)
        guard done.contains("log-" + f.id) || inEffect else { return StepIcon(symbol: "exclamationmark.triangle.fill", kind: .attention) }
        if case .library = f.fix, model.preparing.contains(g.id) { return .working }
        return StepIcon(symbol: "checkmark.circle.fill", kind: .ok)
    }

    private func note(_ text: String) -> some View {
        CardRow(symbol: "info.circle") {
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func change(_ g: Game, _ edit: (inout Game) -> Void) {
        guard var current = model.game(g.id) else { return }
        edit(&current)
        model.update(current)
    }
}

private struct StepIcon: View {
    var symbol = ""
    var kind: FerryStatus.Kind
    static let working = StepIcon(kind: .working)

    var body: some View {
        if kind == .working {
            ProgressView().controlSize(.small)
        } else {
            Image(systemName: symbol).foregroundStyle(Color(kind)).accessibilityHidden(true)
        }
    }
}

extension AppModel {
    static let notificationSettings = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!
}
