import AppKit
import SwiftUI

func settingLabel(_ title: String, needs: String?) -> Text {
    guard let needs else { return Text(title) }
    return Text(title).foregroundStyle(.tertiary) + Text(verbatim: "\n") + Text(needs).font(.caption).foregroundStyle(.secondary)
}

struct SettingRow<Control: View>: View {
    private let key: String
    private let context: SettingContext
    private let indent: Bool
    private let control: Control

    init(_ key: String, context: SettingContext, indent: Bool = false, @ViewBuilder control: (Text) -> Control) {
        self.key = key
        self.context = context
        self.indent = indent
        self.control = control(settingLabel(context.title(key), needs: context.needs(key)))
    }

    var body: some View {
        if context.applies(key) {
            CardRowDivider(inset: FerryUI.rowHorizontal + (indent ? FerryUI.subSettingIndent : 0))
            CardRow { control.info(context.info(key)) }
                .padding(.leading, indent ? FerryUI.subSettingIndent : 0)
        }
    }
}

private struct PickerRow<Control: View>: View {
    private let label: Text
    private let control: Control

    init(_ label: Text, @ViewBuilder control: () -> Control) {
        self.label = label
        self.control = control()
    }

    var body: some View {
        LabelAndControlLayout {
            label
            control.labelsHidden()
        }
    }
}

private struct LabelAndControlLayout: Layout {
    private let spacing = FerryUI.controlSpacing

    private func oneLine(_ width: CGFloat?, _ subviews: Subviews) -> Bool {
        guard let width, width.isFinite else { return true }
        return subviews[0].sizeThatFits(.unspecified).width + spacing + subviews[1].sizeThatFits(.unspecified).width <= width
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let control = subviews[1].sizeThatFits(.unspecified)
        if oneLine(proposal.width, subviews) {
            let label = subviews[0].sizeThatFits(.unspecified)
            return CGSize(width: proposal.width ?? label.width + spacing + control.width, height: max(label.height, control.height))
        }
        let width = proposal.width ?? 0
        let label = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let shown = subviews[1].sizeThatFits(ProposedViewSize(width: min(control.width, width), height: nil))
        return CGSize(width: width, height: label.height + FerryUI.captionGap + shown.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let control = subviews[1].sizeThatFits(.unspecified)
        if oneLine(bounds.width, subviews) {
            let label = subviews[0].sizeThatFits(.unspecified)
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY - label.height / 2), proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.maxX - control.width, y: bounds.midY - control.height / 2), proposal: .unspecified)
            return
        }
        let labelSize = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + labelSize.height + FerryUI.captionGap),
                          proposal: ProposedViewSize(width: min(control.width, bounds.width), height: nil))
    }
}

private struct SettingNote: View {
    private let text: Text
    init(_ text: Text) { self.text = text }
    var body: some View {
        CardRow(symbol: "exclamationmark.triangle.fill", color: .orange) {
            text.font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct FrameLimitPicker: View {
    @Binding var game: Game
    let c: SettingContext

    var body: some View {
        let vsync = game.settings.vsync
        let hz = c.displayHz
        let current = game.settings.fpsLimit
        let limits = [30, 40, 45, 60, 90, 120].filter { !vsync || $0 < hz || $0 == current }
        CardRowDivider()
        CardRow {
            if c.applies("fpsLimit") {
                PickerRow(settingLabel(c.title("fpsLimit"), needs: c.needs("fpsLimit"))) {
                    Picker(c.title("fpsLimit"), selection: $game.settings.fpsLimit) {
                        Text(vsync ? "Display rate (\(hz) FPS)" : "Off").tag(0)
                        ForEach(limits, id: \.self) { Text("\($0) FPS").tag($0) }
                    }
                }
                .disabled(c.needs("fpsLimit") != nil)
                .info(c.info("fpsLimit"))
            } else {
                LabeledContent(c.title("fpsLimit")) {
                    Text("Use the \(game.shownNoun)'s own setting (Ferry can't limit it on \(c.engine.short))")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .info(c.info("fpsLimit"))
            }
        }
        CardRowDivider()
        CardRow {
            Toggle(isOn: $game.settings.vsync) { settingLabel(c.title("vsync"), needs: c.needs("vsync")) }
                .disabled(c.needs("vsync") != nil)
                .info(c.info("vsync"))
        }
    }
}

struct GameSettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let gameID: UUID
    @State private var draft: Game? = nil
    @State private var opened: Game? = nil
    @State private var programs: [Analyzer.ProgramCandidate] = []
    @State private var confirmRemove = false
    @State private var removeHandoff: AssistantHandoff? = nil
    @State private var tab = SettingsTab.general
    @State private var showAdvanced = false
    @State private var xboxSignedIn = false
    @State private var xboxSignOutFailed = false
    @Environment(\.openWindow) private var openWindow
    @Environment(\.layoutDirection) private var layoutDirection

    enum SettingsTab: String, CaseIterable, Identifiable {
        case general, graphics, compatibility, tools
        var id: String { rawValue }
        var title: String {
            switch self {
            case .general: return String(localized: "General")
            case .graphics: return String(localized: "Graphics")
            case .compatibility: return String(localized: "Compatibility")
            case .tools: return String(localized: "Tools & Saves")
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let game = Binding($draft) {
                let c = model.settingContext(game.wrappedValue)
                header(game.wrappedValue, c)
                    .padding([.horizontal, .top], FerryUI.pagePadding)
                Picker("Page", selection: $tab) {
                    ForEach(SettingsTab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, FerryUI.pagePadding)
                .padding(.top, FerryUI.headerSpacing)
                Divider()
                    .padding(.top, FerryUI.headerSpacing)
                CardPage {
                    if tab == .general { generalPage(game, c) }
                    if tab == .graphics { graphicsPage(game, c) }
                    if tab == .compatibility { compatibilityPage(game, c) }
                    if tab == .tools { toolsPage(game, c) }
                }
                .scrollBounceBehavior(.basedOnSize)
                #if !FERRY_RELEASE
                .devGameSheet(tab: $tab, showAdvanced: $showAdvanced)
                #endif
                Divider()
            }

            HStack {
                Button(role: .destructive) { confirmRemove = true } label: {
                    Text("Remove from Ferry…").foregroundStyle(.red)
                }
                if model.preparing.contains(gameID), let status = model.status {
                    ProgressView().controlSize(.small)
                    Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    if let draft { model.saveSettings(draft, openedAs: opened) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(minWidth: 560, idealWidth: 620, minHeight: 560, idealHeight: 720)
        .onAppear {
            draft = model.game(gameID)
            opened = draft
            xboxSignedIn = model.xboxSignedIn(gameID)
            if let d = draft, d.rovSeen && !d.settings.hideROV { showAdvanced = true }
        }
        .task(id: draft?.exePath) { if let path = draft?.exePath { model.lookAtGameFolder(path) } }
        .onChange(of: model.assistantChangeRevision) {
            guard let live = model.game(gameID), let o = opened, let d = draft else { return }
            draft = AssistantEdits.merged(live: live, original: o, edited: d)
            opened = live
        }
        .onChange(of: model.assistantHandoff?.id, initial: true) {
            guard let h = model.assistantHandoff, !h.taken, h.game == gameID, case .removeGame = h.ask else { return }
            h.taken = true
            removeHandoff = h
            confirmRemove = true
        }
        .onChange(of: confirmRemove) {
            if !confirmRemove { removeHandoff?.finish("closed"); removeHandoff = nil }
        }
        .onDisappear { removeHandoff?.finish("closed") }
        .confirmationDialog("Remove \(draft?.name ?? String(localized: "this program")) from Ferry?", isPresented: $confirmRemove) {
            if draft?.sharedWith != nil || model.environmentHeir(of: gameID) != nil {
                Button("Remove") {
                    model.remove(gameID, deleteWindowsFiles: false)
                    dismiss()
                }
            } else {
                Button("Remove but Keep Its Environment") {
                    model.remove(gameID, deleteWindowsFiles: false)
                    dismiss()
                }
                Button("Remove and Delete Its Environment and Saves", role: .destructive) {
                    model.remove(gameID, deleteWindowsFiles: true)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(removeMessage)
        }
    }

    private var removeMessage: String {
        guard let g = draft else { return "" }
        let asked = removeHandoff != nil ? String(localized: "The assistant asked to remove \(g.name).") : ""
        if g.sharedWith != nil {
            return sentences(asked, String(localized: "Only the Ferry entry goes away. \(model.environmentOwner(of: g).name)'s Windows environment, and the \(g.shownNoun) inside it, stay."))
        }
        if let heir = model.environmentHeir(of: g.id) {
            return sentences(asked, String(localized: "Only the Ferry entry goes away. Its Windows environment and saves are shared with other games on the same engine, so they stay, and \(heir.name) looks after them from now on."),
                             String(localized: "The \(g.shownNoun)'s own files on your Mac are never touched."))
        }
        let sharing = model.sharers(of: g.id).count
        let sharers = sharing == 0 ? "" : String(localized: "The \(sharing) programs added to its environment will be removed from Ferry too.")
        return sentences(asked, String(localized: "The \(g.shownNoun)'s own files on your Mac are never touched."), sharers)
    }
}

extension GameSettingsView {
    private func header(_ g: Game, _ c: SettingContext) -> some View {
        Card {
            HStack(spacing: FerryUI.headerSpacing) {
                GameIconView(game: g, side: FerryUI.tileSize)
                VStack(alignment: .leading, spacing: FerryUI.textGap) {
                    Text(g.name).font(.headline).lineLimit(1).truncationMode(.middle)
                    Text(model.subtitle(for: g)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if model.running.contains(gameID) && !model.preparing.contains(gameID) {
                        let start = model.startedAt[gameID] ?? Date()
                        TimelineView(.periodic(from: start, by: 30)) { context in
                            StatusDot(GameSheetStatus.of(name: g.name, starting: false,
                                                         runningFor: GameRow.duration(from: start, to: context.date),
                                                         engineInstalled: c.engineInstalled, blocker: nil))
                        }
                    } else {
                        StatusDot(GameSheetStatus.of(name: g.name, starting: model.preparing.contains(gameID), runningFor: nil,
                                                     engineInstalled: c.engineInstalled, blocker: model.startBlocker(g)))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(FerryUI.padding)
        }
    }
}

extension GameSettingsView {
    @ViewBuilder
    private func generalPage(_ game: Binding<Game>, _ c: SettingContext) -> some View {
        SectionHeading(game.wrappedValue.shownNoun.localizedCapitalized)
        Card {
            CardRows {
                CardRowDivider()
                CardRow {
                    LabeledContent {
                        TextField("Name", text: game.name)
                            .textFieldStyle(.roundedBorder)
                            .labelsHidden()
                    } label: {
                        Text("Name")
                    }
                }
                CardRowDivider()
                CardRow {
                    LabeledContent("Icon") {
                        HStack(spacing: FerryUI.spacing) {
                            GameIconView(game: game.wrappedValue, side: 32)
                            Picker("Icon", selection: game.iconMode) {
                                ForEach(IconMode.allCases) { Text($0.title(game.wrappedValue.shownNoun)).tag($0) }
                            }
                            .info(String(localized: "Where its icon comes from, in the library and in Mac shortcuts."))
                            .labelsHidden()
                            .fixedSize()
                            Button("Choose Image…") {
                                if model.chooseCustomIcon(for: gameID) { game.wrappedValue.iconMode = .custom }
                            }
                        }
                    }
                    .onChange(of: game.wrappedValue.iconMode) { _, mode in
                        if mode == .auto { model.refreshAutoIcon(game.wrappedValue) }
                    }
                }
                CardRowDivider()
                CardRow {
                    LabeledContent("File") {
                        Text(game.wrappedValue.exePath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                }
                CardRowDivider()
                CardRow {
                    LabeledContent("Detected") {
                        Text("\(game.wrappedValue.graphics.label), \(game.wrappedValue.arch.label)")
                    }
                }
                CardRowDivider()
                CardRow {
                    HStack {
                        Menu("Change Executable") {
                            let others = programs.filter { $0.url.path != game.wrappedValue.exePath }
                            ForEach(others.prefix(12), id: \.url) { program in
                                Button("\(program.label) — \(program.url.lastPathComponent)") {
                                    let current = game.wrappedValue
                                    Task { draft = await model.retarget(current, to: program.url) }
                                }
                            }
                            if !others.isEmpty { Divider() }
                            if let partner = model.partnerProgram(of: game.wrappedValue, among: programs) {
                                Button("Add \(partner.role.label ?? String(localized: "It")) as Its Own Entry") {
                                    model.addPartnerProgram(PairOffer(gameID: gameID, gameName: game.wrappedValue.name,
                                                                      program: partner.url, role: partner.role))
                                }
                                Divider()
                            }
                            Button("Choose Another File…") {
                                let current = game.wrappedValue
                                Task { if let changed = await model.pickExecutable(for: current) { draft = changed } }
                            }
                        }
                        .fixedSize()
                        .info(String(localized: "The program Ferry starts. Lists the other programs in its folder, best guess first: single-player before multiplayer and launchers, servers and tools last."))
                        .task(id: game.wrappedValue.exePath) {
                            let exe = URL(fileURLWithPath: game.wrappedValue.exePath)
                            guard !ModLayout.looksLikeInstaller(exe) else { programs = []; return }
                            let folder = model.programFolder(for: exe)
                            programs = await Task.detached { Analyzer.rankedPrograms(in: folder) }.value
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }

        SectionHeading(String(localized: "Engine"))
        Card {
            CardRows {
                SettingRow("engine", context: c) { label in
                    PickerRow(label) {
                        Picker(c.title("engine"), selection: Binding(get: { c.shownEngine }, set: { game.wrappedValue.settings.engine = $0 })) {
                            ForEach(c.engineChoices.filter { $0.runtime.availableHere || $0 == .auto || $0 == c.shownEngine }) { e in
                                let needs = c.engineNeeds(e)
                                Text(e == .auto ? String(localized: "Automatic (\(model.recommendedEngine(game.wrappedValue).short))")
                                     : needs.map { String(localized: "\(e.shownTitle) (\(c.shown($0)))") } ?? e.shownTitle)
                                    .tag(e)
                                    .disabled(needs != nil)
                            }
                        }
                    }
                }
                let engine = c.shownEngine
                let recommended = model.recommendedEngine(game.wrappedValue)
                let autoNeeds: String? = engine == .auto ? String(localized: "Already on Automatic, which uses it.")
                    : engine == recommended ? String(localized: "Already using it.")
                    : game.wrappedValue.sharedWith != nil && !game.wrappedValue.groupedByRuntime && !c.onLinuxEngine ? String(localized: "Set in \(model.environmentOwner(of: game.wrappedValue).name)'s settings, whose Windows environment this uses.")
                    : nil
                CardRowDivider()
                CardRow {
                    LabeledContent {
                        Button("Use Auto") { game.wrappedValue.settings.engine = .auto }
                            .disabled(autoNeeds != nil)
                    } label: {
                        settingLabel(String(localized: "Recommended: \(recommended.short)"), needs: autoNeeds)
                    }
                }
                SettingRow("linuxEngine", context: c) { label in
                    Toggle(isOn: game.settings.linuxEngine) {
                        label
                    }
                    .disabled(c.needs("linuxEngine") != nil && !game.wrappedValue.settings.linuxEngine)
                }
            }
        }
        Group {
            if c.onLinuxEngine {
                Text("Using Mullion on MetalSharp Wine's Linux engine (beta), in a Windows environment of its own. Settings it doesn't use are hidden.")
            } else {
                Text("Using \(model.resolvedEngine(game.wrappedValue).short). Each engine keeps its own Windows environment; saves are shared between them.")
            }
        }
        .cardFooter()
        AssistantChangesView(game: gameID)
    }

    @ViewBuilder
    private func graphicsPage(_ game: Binding<Game>, _ c: SettingContext) -> some View {
        let g = game.wrappedValue
        SectionHeading(String(localized: "Graphics"))
        Card {
            CardRows {
                if c.onLinuxEngine {
                    CardRowDivider()
                    CardRow {
                        Text("On the Linux engine, use the \(g.shownNoun)'s own graphics settings. Its renderer is under Advanced.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                SettingRow("useDX9", context: c) { _ in
                    Toggle(c.title("useDX9"), isOn: game.settings.useDX9)
                }
                SettingRow("metalFX", context: c) { _ in
                    Toggle(c.title("metalFX"), isOn: game.settings.metalFX)
                }
                SettingRow("mullionDLSS", context: c) { label in
                    Toggle(isOn: game.settings.mullionDLSS) { label }
                        .disabled(c.needs("mullionDLSS") != nil && !game.wrappedValue.settings.mullionDLSS)
                }
                SettingRow("retina", context: c) { label in
                    Toggle(isOn: game.settings.retina) { label }
                        .disabled(c.needs("retina") != nil)
                }
                SettingRow("gameMode", context: c) { label in
                    PickerRow(label) {
                        Picker(selection: game.settings.gameMode) {
                            Text(g.usesGameMode && g.settings.gameMode == 0 ? "Automatic (on: it's a game)"
                                 : g.settings.gameMode == 0 ? "Automatic (off: it's an app)" : "Automatic").tag(0)
                            Text("On").tag(1)
                            Text("Off").tag(2)
                        } label: {
                            label
                        }
                    }
                    .disabled(c.needs("gameMode") != nil)
                }
                SettingRow("uiScale", context: c) { label in
                    PickerRow(label) {
                        Picker(selection: game.settings.uiScale) {
                            Text("Automatic").tag(0)
                            Text("Normal (100%)").tag(100)
                            Text("Large (200%)").tag(200)
                        } label: {
                            label
                        }
                    }
                    .disabled(c.needs("uiScale") != nil)
                }
                SettingRow("metalHUD", context: c) { _ in
                    Toggle(c.title("metalHUD"), isOn: game.settings.metalHUD)
                }
                if !c.onLinuxEngine { FrameLimitPicker(game: game, c: c) }
                SettingRow("macFullScreenButton", context: c) { _ in
                    Toggle(c.title("macFullScreenButton"), isOn: game.settings.macFullScreenButton)
                }
            }
        }
        Text("Click ⓘ beside a setting to see what it does.").cardFooter()

        Card {
            CardRows {
                CardRowDivider()
                CardRow {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { showAdvanced.toggle() }
                    } label: {
                        HStack(spacing: FerryUI.smallSpacing) {
                            Image(systemName: "chevron.forward")
                                .rotationEffect(.degrees(showAdvanced ? (layoutDirection == .rightToLeft ? -90 : 90) : 0))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text("Advanced").font(.headline)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showAdvanced ? "Hide advanced settings" : "Show advanced settings")
                }
                if showAdvanced {
                    advancedRows(game, c)
                }
            }
        }
        Text("For when a \(g.shownNoun) won't start or doesn't draw right. Change one setting at a time. Greyed-out settings say what they need.")
            .cardFooter()
    }

    @ViewBuilder
    private func advancedRows(_ game: Binding<Game>, _ c: SettingContext) -> some View {
        let g = game.wrappedValue
        SettingRow("reportNVIDIA", context: c) { _ in
            Toggle(c.title("reportNVIDIA"), isOn: game.settings.reportNVIDIA)
        }
        SettingRow("hideROV", context: c, indent: true) { label in
            Toggle(isOn: game.settings.hideROV) {
                label
            }
                .disabled(c.needs("hideROV") != nil)
        }
        if c.applies("hideROV") && g.rovSeen && !g.settings.hideROV {
            SettingNote(Text("Ferry saw this \(g.shownNoun) draw with ROV, which D3DMetal can show as black. Hide ROV support is recommended."))
        }
        SettingRow("nativeXAudio2", context: c) { _ in
            Toggle(c.title("nativeXAudio2"), isOn: game.settings.nativeXAudio2)
        }
        let onRosetta = c.onRosetta
        SettingRow("mullionRosetta", context: c) { label in
            PickerRow(label) {
                Picker(selection: game.settings.mullionRosetta) {
                    Text("FEX").tag(false)
                    Text("Rosetta 2").tag(true)
                } label: {
                    label
                }
            }
            .disabled(c.needs("mullionRosetta") != nil && !g.settings.mullionRosetta)
        }
        if c.applies("mullionRosetta") && c.intelMullionInstalled && g.settings.mullionRosetta && !c.rosettaAvailable {
            SettingNote(Text("Rosetta 2 isn't available on this Mac, so Mullion uses FEX."))
        }
        SettingRow("metalSharpBackend", context: c) { label in
            PickerRow(label) {
                Picker(c.title("metalSharpBackend"), selection: game.settings.metalSharpBackend) {
                    Text("Automatic (Mullion)").tag("")
                    Text(g.arch == .x86 ? "DXVK (64-bit only)" : "DXVK").tag("dxvk")
                    Text("WineD3D").tag("wine")
                    Text("VKD3D-Proton (DirectX 12)").tag("vkd3d")
                }
            }
        }
        SettingRow("metalSharpOpenGL", context: c) { label in
            PickerRow(label) {
                Picker(c.title("metalSharpOpenGL"), selection: game.settings.metalSharpOpenGL) {
                    Text("WineMetalGL (default)").tag("")
                    Text("Apple's OpenGL").tag("wine")
                }
            }
        }
        SettingRow("mullionVulkan", context: c) { label in
            PickerRow(label) {
                Picker(selection: Binding(
                    get: { onRosetta ? "" : game.wrappedValue.settings.mullionVulkan },
                    set: { if !onRosetta { game.wrappedValue.settings.mullionVulkan = $0 } })) {
                    Text("MoltenVK (default)").tag("")
                    Text("KosmicKrisp (from Mach9)").tag("kosmickrisp")
                } label: {
                    label
                }
            }
            .disabled(c.needs("mullionVulkan") != nil)
        }
        let vkNeeds = c.needs("ferryVulkanDriver")
        SettingRow("ferryVulkanDriver", context: c) { label in
            PickerRow(label) {
                Picker(selection: Binding(
                    get: { vkNeeds != nil ? "" : game.wrappedValue.settings.ferryVulkanDriver },
                    set: { if vkNeeds == nil { game.wrappedValue.settings.ferryVulkanDriver = $0 } })) {
                    Text("MoltenVK (built in)").tag("")
                    Text("MetalVulkan's MoltenVK").tag("metalvulkan")
                } label: {
                    label
                }
            }
            .disabled(vkNeeds != nil)
        }
        let dx12Needs = c.needs("ferryVKD3D")
        SettingRow("ferryVKD3D", context: c) { label in
            Toggle(isOn: Binding(
                get: { dx12Needs == nil && game.wrappedValue.settings.ferryVKD3D },
                set: { if dx12Needs == nil { game.wrappedValue.settings.ferryVKD3D = $0 } })) {
                label
            }
            .disabled(dx12Needs != nil)
        }
        SettingRow("mach9Direct3D", context: c) { label in
            PickerRow(label) {
                Picker(c.title("mach9Direct3D"), selection: game.settings.mach9Direct3D) {
                    Text("Metal: mtld3d, DXMT (default)").tag("")
                    Text("WineD3D").tag("wined3d")
                }
            }
        }
        let d3d8Needs = c.needs("mach9D3D8Metal")
        SettingRow("mach9D3D8Metal", context: c) { label in
            Toggle(isOn: game.settings.mach9D3D8Metal) { label }
                .disabled(d3d8Needs != nil && !g.settings.mach9D3D8Metal)
        }
        let capsNeeds = c.needs("reportMultiplyAdd")
        SettingRow("reportMultiplyAdd", context: c) { label in
            Toggle(isOn: game.settings.reportMultiplyAdd) { label }
                .disabled(capsNeeds != nil)
        }
        let allNeeds = c.needs("reportAllDX9Features")
        SettingRow("reportAllDX9Features", context: c, indent: true) { label in
            Toggle(isOn: game.settings.reportAllDX9Features) { label }
                .disabled(allNeeds != nil && !g.settings.reportAllDX9Features)
        }
        let tessNeeds = c.needs("maxTessellation")
        let learned = g.learnedTessellation ?? AppModel.autoTessellationStart
        SettingRow("maxTessellation", context: c) { label in
            PickerRow(label) {
                Picker(selection: game.settings.maxTessellation) {
                    Text("Automatic (\(learned))").tag(0)
                    Divider()
                    ForEach(AppModel.tessellationLevels, id: \.self) { level in
                        Text(level == AppModel.tessellationLevels[0] ? "\(level) (lowest)" : level == 64 ? "64 (the \(g.shownNoun)'s full detail)" : "\(level)").tag(level)
                    }
                } label: {
                    label
                }
            }
            .disabled(tessNeeds != nil)
        }
        SettingRow("fullMemory32", context: c) { _ in
            Toggle(c.title("fullMemory32"), isOn: game.settings.fullMemory32)
        }
        SettingRow("windowsMenusInMenuBar", context: c) { label in
            Toggle(isOn: game.settings.windowsMenusInMenuBar) {
                label
            }
            .disabled(c.needs("windowsMenusInMenuBar") != nil)
        }
        SettingRow("dxvkD3D9", context: c) { label in
            Toggle(isOn: game.settings.dxvkD3D9) { label }
                .disabled(c.needs("dxvkD3D9") != nil && !g.settings.dxvkD3D9)
        }
        let betaNeeds = c.needs("dxvkBeta")
        SettingRow("dxvkBeta", context: c, indent: true) { label in
            Toggle(isOn: Binding(
                get: { betaNeeds == nil && game.wrappedValue.settings.dxvkBeta },
                set: { if betaNeeds == nil { game.wrappedValue.settings.dxvkBeta = $0 } })) {
                label
            }
            .disabled(betaNeeds != nil)
        }
        SettingRow("dxvkVideoMemory", context: c, indent: true) { label in
            PickerRow(label) {
                Picker(selection: game.settings.dxvkVideoMemory) {
                    Text(Platform.memoryGB <= 8 ? "Automatic (1 GB on this Mac)" : "Automatic (DXVK's own)").tag(0)
                    Text("512 MB").tag(512)
                    Text("1 GB").tag(1024)
                    Text("2 GB").tag(2048)
                    Text("4 GB").tag(4096)
                    Text("DXVK's own").tag(-1)
                } label: {
                    label
                }
            }
            .disabled(c.needs("dxvkVideoMemory") != nil)
        }
        SettingRow("drawCopies", context: c) { label in
            PickerRow(label) {
                Picker(selection: game.settings.drawCopies) {
                    Text(model.drawsCopies(g) ? "Automatic (on)" : "Automatic (off)").tag(Bool?.none)
                    Text("On").tag(Bool?.some(true))
                    Text("Off").tag(Bool?.some(false))
                } label: {
                    label
                }
            }
            .disabled(c.needs("drawCopies") != nil)
        }
        SettingRow("cncDdraw", context: c) { _ in
            Toggle(c.title("cncDdraw"), isOn: Binding(
                get: { game.wrappedValue.settings.cncDdraw },
                set: { game.wrappedValue.settings.cncDdraw = $0; if $0 { game.wrappedValue.settings.dgVoodoo = false } }))
        }
        SettingRow("dgVoodoo", context: c) { label in
            Toggle(isOn: Binding(
                get: { game.wrappedValue.settings.dgVoodoo },
                set: { game.wrappedValue.settings.dgVoodoo = $0; if $0 { game.wrappedValue.settings.cncDdraw = false } })) {
                label
            }
            .disabled(c.needs("dgVoodoo") != nil && !g.settings.dgVoodoo)
        }
        SettingRow("dxmtUpstream", context: c) { label in
            Toggle(isOn: game.settings.dxmtUpstream) { label }
                .disabled(c.needs("dxmtUpstream") != nil && !g.settings.dxmtUpstream)
        }
        SettingRow("wined3dVulkan", context: c) { label in
            PickerRow(label) {
                Picker(selection: game.settings.wined3dVulkan) {
                    Text("OpenGL (default)").tag(false)
                    Text("Vulkan").tag(true)
                } label: {
                    label
                }
            }
            .disabled(c.needs("wined3dVulkan") != nil)
        }
        SettingRow("wined3dSingleThread", context: c) { label in
            Toggle(isOn: game.settings.wined3dSingleThread) { label }
                .disabled(c.needs("wined3dSingleThread") != nil)
        }
        SettingRow("openGLBackingStore", context: c) { label in
            Toggle(isOn: game.settings.openGLBackingStore) { label }
                .disabled(c.needs("openGLBackingStore") != nil)
        }
    }

    @ViewBuilder
    private func compatibilityPage(_ game: Binding<Game>, _ c: SettingContext) -> some View {
        let g = game.wrappedValue
        SectionHeading(String(localized: "Compatibility"))
        Card {
            CardRows {
                SettingRow("windowsVersion", context: c) { label in
                    PickerRow(label) {
                        Picker(selection: game.settings.windowsVersion) {
                            Text("Windows 11").tag("win11")
                            Text("Windows 10").tag("win10")
                            Text("Windows 8.1").tag("win81")
                            Text("Windows 7").tag("win7")
                            Text("Windows XP").tag("winxp64")
                        } label: {
                            label
                        }
                    }
                    .disabled(c.needs("windowsVersion") != nil)
                }
                SettingRow("windowsLanguage", context: c) { label in
                    PickerRow(label) {
                        Picker(c.title("windowsLanguage"), selection: game.settings.windowsLanguage) {
                            Text("Same as this Mac").tag("")
                            Divider()
                            ForEach(GameSettings.windowsLanguages, id: \.code) { Text(translated($0.name)).tag($0.code) }
                        }
                    }
                }
                SettingRow("commandIsCtrl", context: c) { label in
                    Toggle(isOn: game.settings.commandIsCtrl) { label }
                        .disabled(c.needs("commandIsCtrl") != nil)
                }
                SettingRow("optionIsAlt", context: c) { label in
                    Toggle(isOn: game.settings.optionIsAlt) { label }
                        .disabled(c.needs("optionIsAlt") != nil)
                }
                SettingRow("captureFullscreen", context: c) { label in
                    Toggle(isOn: game.settings.captureFullscreen) { label }
                        .disabled(c.needs("captureFullscreen") != nil)
                }
                if c.applies("captureFullscreen") && c.sharedEnvironmentOwner == nil && g.settings.captureFullscreen && g.graphics == .unknown {
                    SettingNote(Text("Meant for games. In an app like this one, a maximized window can trap the mouse and stop resizing, so it's best left off."))
                }
                SettingRow("fastSync", context: c) { label in
                    Toggle(isOn: game.settings.fastSync) { label }
                        .disabled(c.needs("fastSync") != nil)
                }
                SettingRow("advertiseAVX", context: c) { _ in
                    Toggle(c.title("advertiseAVX"), isOn: game.settings.advertiseAVX)
                }
                SettingRow("macFilePanels", context: c) { label in
                    Toggle(isOn: game.settings.macFilePanels) { label }
                        .disabled(c.needs("macFilePanels") != nil)
                }
                SettingRow("explorerFileDialogs", context: c) { _ in
                    Toggle(c.title("explorerFileDialogs"), isOn: game.settings.explorerFileDialogs)
                }
                SettingRow("macNotifications", context: c) { label in
                    Toggle(isOn: game.settings.macNotifications) { label }
                        .disabled(c.needs("macNotifications") != nil)
                }
                SettingRow("nativeDirectMusic", context: c) { label in
                    Toggle(isOn: game.settings.nativeDirectMusic) { label }
                        .disabled(c.needs("nativeDirectMusic") != nil && !g.settings.nativeDirectMusic)
                }
                SettingRow("nativeDirectPlay", context: c) { label in
                    Toggle(isOn: game.settings.nativeDirectPlay) { label }
                        .disabled(c.needs("nativeDirectPlay") != nil && !g.settings.nativeDirectPlay)
                }
                SettingRow("showOnDiscord", context: c) { _ in
                    Toggle(c.title("showOnDiscord"), isOn: game.settings.showOnDiscord)
                }
                CardRowDivider()
                CardRow {
                    ArgsEditor(text: game.settings.arguments)
                        .id("args-\(gameID)")
                }
                CardRowDivider()
                CardRow {
                    EnvEditor(text: game.settings.extraEnv)
                        .id(gameID)
                }
                SettingRow("webView2", context: c) { label in
                    Toggle(isOn: game.settings.webView2) { label }
                        .disabled(c.needs("webView2") != nil)
                }
                SettingRow("vrMetalVR", context: c) { label in
                    Toggle(isOn: game.settings.vrMetalVR) { label }
                        .disabled(c.needs("vrMetalVR") != nil && !g.settings.vrMetalVR)
                }
                SettingRow("vrHeadset", context: c) { label in
                    PickerRow(label) {
                        Picker(selection: game.settings.vrHeadset) {
                            ForEach(MetalVR.Headset.allCases, id: \.rawValue) { Text(translated($0.label)).tag($0.rawValue) }
                        } label: {
                            label
                        }
                    }
                    .disabled(c.needs("vrHeadset") != nil)
                }
                SettingRow("vrHeadsetName", context: c) { label in
                    LabeledContent {
                        TextField("For example, 1234.client", text: game.settings.vrHeadsetName)
                            .textFieldStyle(.roundedBorder)
                            .disabled(c.needs("vrHeadsetName") != nil)
                    } label: {
                        label
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func toolsPage(_ game: Binding<Game>, _ c: SettingContext) -> some View {
        SectionHeading(String(localized: "Files"))
        Card {
            CardRow(symbol: "folder") {
                HStack {
                    Text((URL(fileURLWithPath: game.wrappedValue.exePath, isDirectory: false).deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                        .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Spacer()
                    Button { model.showGameInFinder(gameID) } label: { Label("Show in Finder", systemImage: "folder") }
                        .help("Opens the folder with this \(game.wrappedValue.shownNoun)'s files on your Mac")
                }
            }
        }

        SectionHeading(String(localized: "Windows"))
        Card {
            CardRow(symbol: "macwindow") {
                FlowRow {
                    Button { model.openDriveC(gameID) } label: { Label("Open C: Drive", systemImage: "internaldrive") }
                    Button { model.runTool(gameID, ["winecfg"]) } label: { Label("Wine Configuration", systemImage: "gearshape") }
                    Button { model.runTool(gameID, ["control", "joy.cpl"]) } label: { Label("Windows Controller Panel", systemImage: "dpad") }
                        .help("Wine's own game controller panel, to check that Windows sees the controller")
                    if !c.onLinuxEngine {
                        Button { model.addProgram(toEnvironmentOf: gameID) } label: { Label("Add Program to This Environment…", systemImage: "plus.app") }
                            .help("Add a game or app this launcher installed, so it can start straight from Ferry")
                    }
                }
            }
            if let game = Binding($draft), game.wrappedValue.groupedByRuntime, game.wrappedValue.sharedWith != nil {
                CardRowDivider()
                CardRow(symbol: "square.stack.3d.up") {
                    LabeledContent {
                        Button("Use a Separate Environment") { game.wrappedValue = model.giveOwnEnvironment(game.wrappedValue) }
                            .disabled(model.running.contains(gameID) || model.preparing.contains(gameID))
                    } label: {
                        Text("Shares \(model.environmentOwner(of: game.wrappedValue).name)'s Windows environment")
                        Text("Games on the same engine share one environment: its Windows version and installed libraries. A separate one is created the next time this starts. The shared one isn't changed.")
                    }
                }
            }
        }

        if c.isGDK && xboxSignedIn {
            SectionHeading(String(localized: "Xbox"))
            Card {
                CardRow(symbol: "checkmark.circle.fill", color: .green) {
                    VStack(alignment: .leading, spacing: FerryUI.captionGap) {
                        HStack {
                            Text("Signed in to Xbox.")
                            Spacer()
                            Button {
                                let g = game.wrappedValue
                                Task {
                                    xboxSignOutFailed = !(await model.signOutXbox(g))
                                    xboxSignedIn = model.xboxSignedIn(gameID)
                                }
                            } label: { Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right") }
                            .disabled(model.gdkGameActive)
                        }
                        .info(SettingsCatalog.xboxSignOutInfo)
                        if model.gdkGameActive {
                            Text("Quit the running Xbox game first.").font(.caption).foregroundStyle(.secondary)
                        } else if xboxSignOutFailed {
                            Text("Ferry couldn't remove the sign-in from your Keychain. Try again, or delete \"Ferry Xbox\" in Keychain Access.")
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
            }
        }

        SectionHeading(String(localized: "Fix Problems"))
        Card {
            CardRow(symbol: "wrench.and.screwdriver") {
                FlowRow {
                    Button {
                        if let draft { model.saveSettings(draft, openedAs: opened) }
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.troubleshootGame = gameID }
                    } label: { Label("Troubleshoot…", systemImage: "stethoscope") }
                    if !c.onLinuxEngine {
                        Button { model.reinstallLibraries(gameID) } label: { Label("Reinstall Windows Libraries", systemImage: "arrow.clockwise") }
                            .help("Visual C++, DirectX, .NET, XNA and OpenAL")
                    }
                    Button { model.showLog(gameID, "game") } label: { Label("Show Log", systemImage: "doc.text") }
                    Button { model.showLog(gameID, "setup") } label: { Label("Show Setup Log", systemImage: "doc.text.magnifyingglass") }
                }
            }
        }

        SectionHeading(String(localized: "Mac"))
        Card {
            CardRow(symbol: "laptopcomputer") {
                FlowRow {
                    Button { model.makeShortcut(gameID) } label: { Label("Make Mac Shortcut", systemImage: "macwindow.badge.plus") }
                    Button { openWindow(id: "controller") } label: { Label("Controller Settings…", systemImage: "gamecontroller") }
                        .help("Ferry's Controller window: rebind buttons for every game and app, or play with the controller as a keyboard and mouse")
                }
            }
        }

        SectionHeading(String(localized: "Saves and Caches"))
        Card {
            CardRow(symbol: "externaldrive") {
                FlowRow {
                    Button { model.backupSaves(gameID) } label: { Label("Back Up Saves", systemImage: "tray.and.arrow.down") }
                    Button { model.openSavesFolder(gameID) } label: { Label("Open Saves Folder", systemImage: "folder") }
                    Button { model.clearShaderCache(gameID) } label: { Label("Clear Shader Cache", systemImage: "trash") }
                        .help("Clear it if a game flickers or glitches after an update. It stutters briefly while the cache rebuilds.")
                }
            }
        }
        Text("Saves are shared by every engine, so switching engines never hides them. Backups go to Documents ▸ Ferry Backups.")
            .cardFooter()
    }
}

struct ArgsEditor: View {
    @Binding var text: String
    @State private var rows: [Row] = []

    struct Row: Identifiable, Equatable {
        let id = UUID()
        var value = ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent(translated(SettingsCatalog.entry("arguments")!.title)) {
                Button { rows.append(Row()) } label: {
                    Label("Add Argument", systemImage: "plus.circle")
                }
                .buttonStyle(.borderless)
                .fixedSize()
            }
            ForEach($rows) { $row in
                HStack(spacing: 4) {
                    TextField("For example, -windowed", text: $row.value)
                    Button { rows.removeAll { $0.id == row.id } } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove this argument")
                }
                .font(.system(.body, design: .monospaced))
                .labelsHidden()
            }
        }
        .help(translated(SettingsCatalog.entry("arguments")!.info))
        .onAppear { rows = ArgsText.options(text).map { Row(value: $0) } }
        .onChange(of: rows) {
            text = rows.map { $0.value.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        }
    }
}

struct EnvEditor: View {
    @Binding var text: String
    @State private var rows: [Row] = []

    struct Row: Identifiable, Equatable {
        let id = UUID()
        var key = ""
        var value = ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent(translated(SettingsCatalog.entry("extraEnv")!.title)) {
                Button { rows.append(Row()) } label: {
                    Label("Add Variable", systemImage: "plus.circle")
                }
                .buttonStyle(.borderless)
                .fixedSize()
            }
            ForEach(rows) { row in
                HStack(spacing: 4) {
                    TextField("VARIABLE_NAME", text: field(row.id, \.key))
                        .frame(minWidth: 200, maxWidth: .infinity)
                    Text("=").foregroundStyle(.secondary)
                    TextField("Value", text: field(row.id, \.value))
                        .frame(width: 80)
                    Button { rows.removeAll { $0.id == row.id }; commit() } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove this variable")
                }
                .font(.system(.body, design: .monospaced))
                .labelsHidden()
            }
        }
        .help(translated(SettingsCatalog.entry("extraEnv")!.info))
        .onAppear { load(text) }
    }

    private func field(_ id: Row.ID, _ part: WritableKeyPath<Row, String>) -> Binding<String> {
        Binding(
            get: { rows.first { $0.id == id }?[keyPath: part] ?? "" },
            set: { value in
                guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
                rows[i][keyPath: part] = value
                commit()
            })
    }

    private func commit() {
        text = EnvText.text(rows.map { ($0.key, $0.value) })
        if rows.contains(where: { $0.key.contains("=") }) { load(text) }
    }

    private func load(_ s: String) {
        rows = EnvText.pairs(s).map { Row(key: $0.key, value: $0.value) }
    }
}
