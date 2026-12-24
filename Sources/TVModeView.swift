import SwiftUI

struct TVModeView: View {
    @ObservedObject var tv: TVModeController
    @ObservedObject var art: TVArtwork
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var runtimes: RuntimeManager
    @AppStorage(TVMode.scaleKey) private var percent = 100
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var unit: CGFloat { TVMode.unit(screen: tv.screenSize, percent: percent) }
    private func u(_ points: CGFloat) -> CGFloat { points * unit }
    private var focused: Game? { tv.focusedGame.flatMap(model.game) }

    var body: some View {
        ZStack {
            background
            VStack(alignment: .leading, spacing: u(28)) {
                tabs
                if tv.section == .library { library } else { install }
                hints
            }
            .padding(.horizontal, u(80))
            .padding(.vertical, u(48))
            .accessibilityHidden(model.tvPrompt != nil || tv.menuFocus != nil)
            if let prompt = model.tvPrompt { panel { promptBody(prompt) } } else if let row = tv.menuFocus { panel { menu(row) } }
        }
        .font(.system(size: u(28)))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    private var background: some View {
        ZStack {
            Color(white: 0.07)
            if tv.section == .library, let g = focused {
                Group {
                    if let hero = art.hero, hero.game == g.id {
                        fill(Image(nsImage: hero.image))
                    } else if let icon = art.covers[g.id] ?? model.icon(for: g) {
                        fill(Image(nsImage: icon)).blur(radius: u(90), opaque: true).opacity(0.6)
                    }
                }
                .id("\(g.id)\(art.hero?.game == g.id)")
                .transition(.opacity)
            }
            LinearGradient(colors: [.black.opacity(0.45), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: tv.focusedGame)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: art.hero?.game)
        .accessibilityHidden(true)
    }

    private func fill(_ image: Image) -> some View {
        Color.clear.overlay { image.resizable().scaledToFill() }.clipped()
    }

    private var tabs: some View {
        HStack(spacing: u(28)) {
            glyph(.previousTab)
            tab("Library", .library)
            tab("Install", .install)
            glyph(.nextTab)
            Spacer()
            if let status = model.status ?? runtimes.task {
                ProgressView().controlSize(.small)
                Text(status).lineLimit(1).foregroundStyle(.secondary)
            }
        }
    }

    private func tab(_ title: LocalizedStringKey, _ section: TVModeController.Section) -> some View {
        Button { tv.show(section) } label: {
            Text(title).font(.system(size: u(32), weight: .semibold)).opacity(tv.section == section ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tv.section == section ? .isSelected : [])
    }

    // MARK: Library

    @ViewBuilder private var library: some View {
        let games = tv.games
        if let g = focused {
            VStack(alignment: .leading, spacing: u(6)) {
                Text(g.name).font(.system(size: u(64), weight: .bold)).lineLimit(1).minimumScaleFactor(0.5)
                Text(model.subtitle(for: g)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        if games.isEmpty {
            Spacer()
            Text("Games and programs you add show up here.").frame(maxWidth: .infinity)
            Spacer()
        } else {
            ScrollViewReader { scroll in
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: u(28)), count: TVModeController.columns), spacing: u(28)) {
                        ForEach(games) { g in tile(g).id(g.id) }
                    }
                    .padding(u(16))
                }
                .padding(.horizontal, -u(16))
                .onAppear { if let id = tv.focusedGame { scroll.scrollTo(id, anchor: .center) } }
                .onChange(of: percent) { if let id = tv.focusedGame { scroll.scrollTo(id, anchor: .center) } }
                .onChange(of: tv.focusedGame) { _, id in
                    guard let id else { return }   // an optional never matches the tiles' ids
                    scroll.scrollTo(id, anchor: .center)   // inside withAnimation it doesn't scroll at all
                }
            }
        }
    }

    private func tile(_ g: Game) -> some View {
        let on = tv.focusedGame == g.id
        let shape = RoundedRectangle(cornerRadius: u(14), style: .continuous)
        return Button { tv.play(g.id) } label: {
            Color(white: 0.16).aspectRatio(2 / 3, contentMode: .fit)
                .overlay {
                    if let cover = art.covers[g.id] {
                        Image(nsImage: cover).resizable().scaledToFill()
                    } else {
                        VStack(spacing: u(18)) {
                            if let icon = model.icon(for: g) {
                                Image(nsImage: icon).resizable().scaledToFit().frame(width: u(110), height: u(110))
                            } else {
                                Image(systemName: "gamecontroller").font(.system(size: u(80))).foregroundStyle(.secondary)
                            }
                            Text(g.name).font(.system(size: u(24), weight: .medium)).lineLimit(3).multilineTextAlignment(.center)
                        }
                        .padding(u(14))
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if model.preparing.contains(g.id) {
                        ProgressView().padding(u(12))
                    } else if model.running.contains(g.id) {
                        Image(systemName: "play.circle.fill").font(.system(size: u(40))).foregroundStyle(.green).padding(u(10))
                    }
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white, lineWidth: on ? u(6) : 0))
                .scaleEffect(on ? 1.05 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(g.name)
        .accessibilityAddTraits(on ? .isSelected : [])
        .onAppear { art.want(g) }
    }

    // MARK: Install

    @ViewBuilder private var install: some View {
        VStack(alignment: .leading, spacing: u(6)) {
            Text(tv.folders.last.map(name) ?? String(localized: "Install a game or app")).font(.system(size: u(52), weight: .bold)).lineLimit(1)
            Text("Choose a Windows game, app or installer").foregroundStyle(.secondary)
            Text("In an installer, the left stick moves the pointer and the bottom button clicks.").foregroundStyle(.secondary)
        }
        if tv.rows.isEmpty {
            Spacer()
            Text("No Windows programs here (.exe, .msi or .bat).").frame(maxWidth: .infinity).foregroundStyle(.secondary)
            Spacer()
        } else {
            ScrollViewReader { scroll in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: u(10)) {
                        ForEach(Array(tv.rows.enumerated()), id: \.offset) { i, row in
                            Button { tv.choose(i) } label: { rowLabel(row, on: i == tv.focusedRow) }
                                .buttonStyle(.plain)
                                .id(i)
                        }
                    }
                }
                .onChange(of: tv.focusedRow) { _, i in scroll.scrollTo(i) }
            }
        }
    }

    private func name(_ url: URL) -> String { FileManager.default.displayName(atPath: url.path) }

    private func rowLabel(_ row: TVModeController.InstallRow, on: Bool) -> some View {
        let title: String, symbol: String
        switch row {
        case .steam: (title, symbol) = (String(localized: "Install Steam"), "arrow.down.circle")
        case .folder(let url): (title, symbol) = (name(url), "folder")
        case .program(let url): (title, symbol) = (url.lastPathComponent, "app")
        }
        return choice(Label(title, systemImage: symbol).lineLimit(1), on: on)
    }

    private func choice(_ label: some View, on: Bool) -> some View {
        label
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, u(24))
            .padding(.vertical, u(16))
            .foregroundStyle(on ? .black : .white)
            .background(RoundedRectangle(cornerRadius: u(12), style: .continuous).fill(.white.opacity(on ? 1 : 0.1)))
            .contentShape(Rectangle())
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Menu, prompts and hints

    private func panel(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack {
            Color.black.opacity(0.6)
            VStack(alignment: .leading, spacing: u(20)) { content() }
                .padding(u(44))
                .frame(width: min(u(1000), tv.screenSize.width * 0.9))
                .background(RoundedRectangle(cornerRadius: u(24), style: .continuous).fill(Color(white: 0.15)))
        }
        .accessibilityAddTraits(.isModal)
    }

    @ViewBuilder private func menu(_ row: Int) -> some View {
        Text("Controller Mode").font(.system(size: u(40), weight: .bold))
        Button { tv.chooseMenu(0) } label: {
            choice(HStack {
                Text("Interface size")
                Spacer()
                Image(systemName: "chevron.left")
                Text(verbatim: "\(percent)%").monospacedDigit()
                Image(systemName: "chevron.right")
            }, on: row == 0)
        }
        .buttonStyle(.plain)
        Button { tv.chooseMenu(1) } label: { choice(Text("Close Controller Mode"), on: row == 1) }
            .buttonStyle(.plain)
    }

    @ViewBuilder private func promptBody(_ prompt: TVPrompt) -> some View {
        Text(prompt.title).font(.system(size: u(38), weight: .bold)).fixedSize(horizontal: false, vertical: true)
        Text(prompt.message).font(.system(size: u(25))).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        ForEach(Array(prompt.choices.enumerated()), id: \.offset) { i, c in
            Button { tv.answer(prompt, i) } label: { choice(Text(c.title), on: i == tv.focus(in: prompt)) }
                .buttonStyle(.plain)
        }
    }

    private var hints: some View {
        let running = focused.map { model.running.contains($0.id) } ?? false
        let library = tv.section == .library
        return HStack(spacing: u(36)) {
            if library {
                hint(.select, running ? "Resume" : "Play")
                if running { hint(.stop, "Stop") }
            } else {
                hint(.select, "Open")
                hint(.back, "Back")
            }
            hint(.menu, "Menu")
            Spacer()
        }
        .foregroundStyle(.white.opacity(0.85))
    }

    private func hint(_ command: TVMode.Command, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: u(10)) { glyph(command); Text(title) }
    }

    private func glyph(_ command: TVMode.Command) -> some View {
        Image(systemName: tv.symbol(command)).font(.system(size: u(34))).accessibilityHidden(true)
    }
}

struct TVModeSettings: View {
    @AppStorage(TVMode.homeKey) private var home = true
    @AppStorage(TVMode.connectKey) private var connect = false
    @AppStorage(TVMode.soundsKey) private var sounds = true
    @AppStorage(TVMode.displayKey) private var display = ""
    @AppStorage(TVMode.scaleKey) private var percent = 100
    @State private var screens: [(id: String, name: String)] = []

    var body: some View {
        CardPage {
            SectionHeading(String(localized: "Controller Mode"))
            Card {
                CardRow(symbol: "gamecontroller") {
                    LabeledContent {
                        Button("Open") { TVModeController.shared.open() }
                    } label: {
                        Text("Your library on a TV").info(String(localized: "Game artwork comes from Steam. Turn off Look up games online when needed in General to use none."))
                    }
                }
                CardDivider()
                CardRow(symbol: "house.circle") {
                    Toggle("Open with the PS or Xbox button", isOn: $home)
                        .info(String(localized: "Works while Ferry is open, even behind other apps, and brings Controller Mode back from a game you started in it."))
                }
                CardDivider()
                CardRow(symbol: "dot.radiowaves.left.and.right") {
                    Toggle("Open when a controller connects", isOn: $connect)
                        .info(String(localized: "Works while Ferry is open and no game is running."))
                }
                CardDivider()
                CardRow(symbol: "speaker.wave.2") {
                    Toggle("Sound effects", isOn: $sounds)
                }
            }
            SectionHeading(String(localized: "Display"))
            Card {
                CardRow(symbol: "tv") {
                    LabeledContent {
                        Picker("Display", selection: $display) {
                            Text("Automatic").tag("")
                            ForEach(screens, id: \.id) { Text($0.name).tag($0.id) }
                            if !display.isEmpty && !screens.contains(where: { $0.id == display }) { Text("Not connected").tag(display) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    } label: {
                        Text("Show on").info(String(localized: "Automatic uses the first external display. Games open on the main display, so this one is the main display while Controller Mode or a game started from it is open."))
                    }
                }
                CardDivider()
                CardRow(symbol: "textformat.size") {
                    LabeledContent("Interface size") {
                        Picker("Interface size", selection: $percent) {
                            ForEach(TVMode.scales, id: \.self) { Text(verbatim: "\($0)%").tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
            }
        }
        .onAppear(perform: readScreens)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in readScreens() }
    }

    private func readScreens() { screens = NSScreen.screens.compactMap { s in s.displayUUID.map { ($0, s.localizedName) } } }
}
