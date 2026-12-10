import SwiftUI

enum FerryUI {
    static let cornerRadius: CGFloat = 12
    static let fill = Color.secondary.opacity(0.07)
    static let stroke = Color.secondary.opacity(0.12)
    static let padding: CGFloat = 14
    static let spacing: CGFloat = 10
    static let rowHorizontal: CGFloat = 12
    static let rowVertical: CGFloat = 10
    static let headerSpacing: CGFloat = 12
    static let smallSpacing: CGFloat = 6
    static let controlSpacing: CGFloat = 8
    static let textGap: CGFloat = 2
    static let captionGap: CGFloat = 4
    static let pagePadding: CGFloat = 20
    static let tileSize: CGFloat = 36
    static let iconColumn: CGFloat = 22
    static let popoverWidth: CGFloat = 320
    static let subSettingIndent: CGFloat = 18
    static let emptyStateWidth: CGFloat = 360

    static var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }
}

extension Color {
    init(_ kind: FerryStatus.Kind) {
        switch kind {
        case .ok: self = .green
        case .attention: self = .orange
        case .problem: self = .red
        case .neutral, .working: self = .secondary
        }
    }
}

struct Card<Content: View>: View {
    private let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FerryUI.cardShape.fill(FerryUI.fill))
            .clipShape(FerryUI.cardShape)
            .overlay(FerryUI.cardShape.stroke(FerryUI.stroke))
    }
}

struct CardRow<Content: View>: View {
    private let symbol: String?
    private let color: Color
    private let content: Content

    init(symbol: String? = nil, color: Color = .secondary, @ViewBuilder _ content: () -> Content) {
        self.symbol = symbol
        self.color = color
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .center, spacing: FerryUI.spacing) {
            if let symbol {
                Image(systemName: symbol).foregroundStyle(color).frame(width: FerryUI.iconColumn)
            }
            content
        }
        .padding(.horizontal, FerryUI.rowHorizontal)
        .padding(.vertical, FerryUI.rowVertical)
    }
}

struct CardDivider: View {
    var inset: CGFloat = 44
    var body: some View { Divider().padding(.leading, inset) }
}

struct CardRows: Layout {
    private func shown(_ subviews: Subviews) -> [Bool] {
        var rowShown = false
        return subviews.map { view in
            if view[CardRowDividerKey.self] { return rowShown }
            rowShown = true
            return true
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var size = CGSize.zero
        for (view, show) in zip(subviews, shown(subviews)) where show {
            let s = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            size.width = max(size.width, s.width)
            size.height += s.height
        }
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (view, show) in zip(subviews, shown(subviews)) {
            guard show else { view.place(at: bounds.origin, proposal: .zero); continue }
            let height = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            view.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height
        }
    }
}

private struct CardRowDividerKey: LayoutValueKey { static let defaultValue = false }

struct CardRowDivider: View {
    var inset: CGFloat = FerryUI.rowHorizontal
    var body: some View {
        VStack(spacing: 0) { CardDivider(inset: inset) }
            .layoutValue(key: CardRowDividerKey.self, value: true)
    }
}

struct CardPage<Content: View>: View {
    private let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FerryUI.spacing) { content }
                .padding(FerryUI.pagePadding)
        }
        .toggleStyle(.cardSwitch)
        .labeledContentStyle(.card)
    }
}

extension View {
    func cardFooter() -> some View {
        font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, FerryUI.captionGap)
    }
}

struct CardSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { CardSwitch(configuration: configuration) }
}

extension ToggleStyle where Self == CardSwitchStyle {
    static var cardSwitch: CardSwitchStyle { CardSwitchStyle() }
}

private struct CardSwitch: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @AppStorage(Theme.key) private var stored = ""

    var body: some View {
        HStack(spacing: FerryUI.controlSpacing) {
            configuration.label
                .foregroundStyle(isEnabled ? .primary : .tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            Toggle(configuration)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .tint(Theme.tint(stored))
                .id(stored)
        }
    }
}

struct CardLabeledContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View { CardLabeled(configuration: configuration) }
}

extension LabeledContentStyle where Self == CardLabeledContentStyle {
    static var card: CardLabeledContentStyle { CardLabeledContentStyle() }
}

private struct CardLabeled: View {
    let configuration: LabeledContentStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: FerryUI.controlSpacing) {
            VStack(alignment: .leading, spacing: FerryUI.textGap) { configuration.label }
                .foregroundStyle(isEnabled ? .primary : .tertiary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: FerryUI.controlSpacing)
            configuration.content
        }
    }
}

struct FlowRow: Layout {
    var spacing: CGFloat = FerryUI.controlSpacing

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> [[(index: Int, size: CGSize)]] {
        var lines: [[(index: Int, size: CGSize)]] = [[]]
        var x: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            if size.width == 0 && size.height == 0 { continue }
            if !lines[lines.count - 1].isEmpty && x + spacing + size.width > width {
                lines.append([])
                x = 0
            }
            x += (lines[lines.count - 1].isEmpty ? 0 : spacing) + size.width
            lines[lines.count - 1].append((i, size))
        }
        return lines.filter { !$0.isEmpty }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var width: CGFloat = 0
        var height: CGFloat = 0
        for line in lines(proposal.width ?? .infinity, subviews) {
            var lineWidth: CGFloat = 0
            var lineHeight: CGFloat = 0
            for item in line {
                lineWidth += (lineWidth == 0 ? 0 : spacing) + item.size.width
                lineHeight = max(lineHeight, item.size.height)
            }
            width = max(width, lineWidth)
            height += (height == 0 ? 0 : spacing) + lineHeight
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(bounds.width, subviews) {
            let height: CGFloat = line.map { $0.size.height }.max() ?? 0
            var x = bounds.minX
            for item in line {
                subviews[item.index].place(at: CGPoint(x: x, y: y + (height - item.size.height) / 2), proposal: .unspecified)
                x += item.size.width + spacing
            }
            y += height + spacing
        }
    }
}

struct SectionHeading: View {
    private let title: String
    private let info: String?
    init(_ title: String, info: String? = nil) {
        self.title = title
        self.info = info
    }

    var body: some View {
        HStack(spacing: FerryUI.smallSpacing) {
            Text(title).font(.headline)
            if let info { InfoButton(text: info) }
        }
        .padding(.top, FerryUI.spacing)
        .padding(.horizontal, FerryUI.captionGap)
    }
}

struct StatusDot: View {
    private let status: FerryStatus
    init(_ status: FerryStatus) { self.status = status }

    var body: some View {
        HStack(spacing: FerryUI.smallSpacing) {
            if status.kind == .working {
                ProgressView().controlSize(.mini)
            } else {
                Circle().fill(Color(status.kind)).frame(width: 8, height: 8)
            }
            Text(status.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct Badge: View {
    private let text: String
    private let color: Color
    init(_ text: String, kind: FerryStatus.Kind) { self.init(text, color: Color(kind)) }
    init(_ text: String, color: Color) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.12)))
    }
}

struct StatusCard<Actions: View, Secondary: View, Notes: View>: View {
    private let symbol: String
    private let tint: Color
    private let title: String
    private let status: FerryStatus
    private let actions: Actions
    private let secondary: Secondary
    private let notes: Notes

    init(symbol: String, tint: Color, title: String, status: FerryStatus,
         @ViewBuilder actions: () -> Actions, @ViewBuilder secondary: () -> Secondary, @ViewBuilder notes: () -> Notes) {
        self.symbol = symbol
        self.tint = tint
        self.title = title
        self.status = status
        self.actions = actions()
        self.secondary = secondary()
        self.notes = notes()
    }

    var body: some View {
        Card {
            StatusHeaderLayout {
                IconTile(symbol: symbol, tint: tint)
                VStack(alignment: .leading, spacing: FerryUI.textGap) {
                    Text(title).font(.headline)
                    StatusDot(status)
                }
                HStack { actions }
            }
            .padding(FerryUI.padding)
            if Secondary.self != EmptyView.self || Notes.self != EmptyView.self {
                CardDivider(inset: FerryUI.padding)
                VStack(alignment: .leading, spacing: FerryUI.controlSpacing) {
                    if Secondary.self != EmptyView.self {
                        FlowRow { secondary }
                    }
                    notes
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(FerryUI.padding)
            }
        }
    }
}

private struct StatusHeaderLayout: Layout {
    private let spacing = FerryUI.headerSpacing
    private let titleRoom: CGFloat = 160

    private struct Plan { var oneRow: Bool; var heading: CGSize; var actions: CGSize; var tile: CGSize; var size: CGSize }

    private func plan(_ width: CGFloat?, _ subviews: Subviews) -> Plan {
        let tile = subviews[0].sizeThatFits(.unspecified)
        let actions = subviews[2].sizeThatFits(.unspecified)
        let hasActions = actions.width > 0
        guard let width, width.isFinite else {
            let heading = subviews[1].sizeThatFits(.unspecified)
            let w = tile.width + spacing + heading.width + (hasActions ? spacing + actions.width : 0)
            return Plan(oneRow: true, heading: heading, actions: actions, tile: tile,
                        size: CGSize(width: w, height: max(tile.height, heading.height, actions.height)))
        }
        let oneRow = !hasActions || width >= tile.width + spacing + titleRoom + spacing + actions.width
        let headingWidth = max(0, width - tile.width - spacing - (oneRow && hasActions ? spacing + actions.width : 0))
        let heading = subviews[1].sizeThatFits(ProposedViewSize(width: headingWidth, height: nil))
        let top = max(tile.height, heading.height)
        let height = oneRow ? max(top, actions.height) : top + FerryUI.spacing + actions.height
        return Plan(oneRow: oneRow, heading: CGSize(width: headingWidth, height: heading.height), actions: actions, tile: tile,
                    size: CGSize(width: width, height: height))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plan(proposal.width, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let p = plan(bounds.width, subviews)
        let top = max(p.tile.height, p.heading.height)
        let rowHeight = p.oneRow ? p.size.height : top
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + (rowHeight - p.tile.height) / 2), proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.minX + p.tile.width + spacing, y: bounds.minY + (rowHeight - p.heading.height) / 2),
                          proposal: ProposedViewSize(width: p.heading.width, height: nil))
        if p.oneRow {
            subviews[2].place(at: CGPoint(x: bounds.maxX - p.actions.width, y: bounds.minY + (rowHeight - p.actions.height) / 2),
                              proposal: .unspecified)
        } else {
            subviews[2].place(at: CGPoint(x: bounds.minX, y: bounds.minY + top + FerryUI.spacing), proposal: .unspecified)
        }
    }
}

struct IconTile: View {
    let symbol: String
    var tint: Color? = nil
    var size: CGFloat = FerryUI.tileSize

    var body: some View {
        let style = tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint)
        let fill = tint.map { AnyShapeStyle($0.opacity(0.14)) } ?? AnyShapeStyle(.tint.opacity(0.14))
        Image(systemName: symbol)
            .font(size >= FerryUI.tileSize ? .title2 : .body)
            .foregroundStyle(style)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size / 4, style: .continuous).fill(fill))
            .accessibilityHidden(true)
    }
}

extension StatusCard where Notes == EmptyView {
    init(symbol: String, tint: Color, title: String, status: FerryStatus,
         @ViewBuilder actions: () -> Actions, @ViewBuilder secondary: () -> Secondary) {
        self.init(symbol: symbol, tint: tint, title: title, status: status, actions: actions, secondary: secondary, notes: { EmptyView() })
    }
}

extension StatusCard where Secondary == EmptyView, Notes == EmptyView {
    init(symbol: String, tint: Color, title: String, status: FerryStatus, @ViewBuilder actions: () -> Actions) {
        self.init(symbol: symbol, tint: tint, title: title, status: status, actions: actions, secondary: { EmptyView() }, notes: { EmptyView() })
    }
}

struct ChecklistStep<Extra: View>: View {
    private let number: Int
    private let done: Bool
    private let title: String
    private let caption: String?
    private let info: String?
    private let mark: AnyView?
    private let extra: Extra

    init(number: Int, done: Bool, title: String, caption: String? = nil, info: String? = nil, mark: AnyView? = nil,
         @ViewBuilder extra: () -> Extra) {
        self.number = number
        self.done = done
        self.title = title
        self.caption = caption
        self.info = info
        self.mark = mark
        self.extra = extra()
    }

    var body: some View {
        HStack(alignment: .center, spacing: FerryUI.headerSpacing) {
            ZStack {
                if done {
                    Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
                        .accessibilityLabel(String(localized: "Done"))
                } else if let mark {
                    mark.font(.title2)
                } else {
                    ZStack {
                        Circle().stroke(Color.secondary.opacity(0.5), lineWidth: 1.5)
                        Text(verbatim: "\(number)").font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .accessibilityLabel(String(localized: "Step \(number)"))
                }
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: FerryUI.captionGap) {
                HStack(spacing: FerryUI.smallSpacing) {
                    Text(title).fontWeight(.medium)
                    if let info { InfoButton(text: info, label: String(localized: "More about this step")) }
                }
                if let caption {
                    Text(caption).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                extra
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, FerryUI.rowHorizontal)
        .padding(.vertical, FerryUI.rowVertical)
    }
}

extension ChecklistStep where Extra == EmptyView {
    init(number: Int, done: Bool, title: String, caption: String? = nil, info: String? = nil, mark: AnyView? = nil) {
        self.init(number: number, done: done, title: title, caption: caption, info: info, mark: mark) { EmptyView() }
    }
}

struct ChecklistSubStep<Extra: View>: View {
    private let done: Bool
    private let title: String
    private let caption: String?
    private let info: String?
    private let extra: Extra

    init(done: Bool, title: String, caption: String? = nil, info: String? = nil, @ViewBuilder extra: () -> Extra) {
        self.done = done
        self.title = title
        self.caption = caption
        self.info = info
        self.extra = extra()
    }

    var body: some View {
        HStack(alignment: .center, spacing: FerryUI.controlSpacing) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: FerryUI.textGap) {
                HStack(spacing: FerryUI.smallSpacing) {
                    Text(title).font(.callout)
                    if let info { InfoButton(text: info, label: String(localized: "More about this step")) }
                }
                if let caption {
                    Text(caption).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            extra
        }
    }
}

extension ChecklistSubStep where Extra == EmptyView {
    init(done: Bool, title: String, caption: String? = nil, info: String? = nil) {
        self.init(done: done, title: title, caption: caption, info: info) { EmptyView() }
    }
}

extension View {
    func info(_ text: String) -> some View { modifier(InfoModifier(text: text)) }
}

struct InfoModifier: ViewModifier {
    let text: String

    func body(content: Content) -> some View {
        HStack(spacing: FerryUI.smallSpacing) {
            content
                .help(text)
                .accessibilityHint(text)
            InfoButton(text: text, label: String(localized: "About this setting"), tooltip: String(localized: "What this does"))
        }
    }
}

struct InfoButton: View {
    let text: String
    var label: String = String(localized: "More about this")
    var tooltip: String? = nil
    @State private var shown = false

    var body: some View {
        Button { shown.toggle() } label: {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tooltip ?? text)
        .accessibilityLabel(label)
        .popover(isPresented: $shown, arrowEdge: .trailing) {
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: FerryUI.popoverWidth, alignment: .leading)
                .padding(FerryUI.padding)
        }
    }
}

struct EmptyState: View {
    private let symbol: String
    private let title: String
    private let caption: String?
    init(symbol: String, title: String, caption: String? = nil) {
        self.symbol = symbol
        self.title = title
        self.caption = caption
    }

    var body: some View {
        VStack(spacing: FerryUI.controlSpacing) {
            Image(systemName: symbol)
                .font(.largeTitle.weight(.light))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(.secondary)
            if let caption { Text(caption).font(.callout).foregroundStyle(.secondary) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: FerryUI.emptyStateWidth)
        .padding(FerryUI.pagePadding)
        .accessibilityElement(children: .combine)
    }
}

struct Banner<Detail: View, Actions: View>: View {
    private let symbol: String
    private let kind: FerryStatus.Kind
    private let title: String
    private let text: String?
    private let detail: Detail
    private let actions: Actions

    init(symbol: String, kind: FerryStatus.Kind, title: String, text: String? = nil, @ViewBuilder detail: () -> Detail,
         @ViewBuilder actions: () -> Actions) {
        self.symbol = symbol
        self.kind = kind
        self.title = title
        self.text = text
        self.detail = detail()
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .center, spacing: FerryUI.spacing) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(kind == .neutral ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(kind)))
            VStack(alignment: .leading, spacing: FerryUI.textGap) {
                Text(title).font(.callout.weight(.semibold))
                if let text {
                    Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                detail
            }
            Spacer()
            actions
        }
        .padding(FerryUI.rowHorizontal)
        .background(FerryUI.cardShape.fill(kind == .neutral ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(Color(kind).opacity(0.12))))
    }
}

extension Banner where Detail == EmptyView {
    init(symbol: String, kind: FerryStatus.Kind, title: String, text: String?, @ViewBuilder actions: () -> Actions) {
        self.init(symbol: symbol, kind: kind, title: title, text: text, detail: { EmptyView() }, actions: actions)
    }
}
