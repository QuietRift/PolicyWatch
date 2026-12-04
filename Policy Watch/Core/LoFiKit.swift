import SwiftUI

/// The Lo-Fi wireframe layout (Phase 14) in the app's current colors.
/// Every color comes from Palette in FoundationKit.swift, so the brand kit stays the one source.
enum LoFi {
    static let ink = Palette.ink
    static let dark = Palette.ink
    static let accent = Palette.blue
    static let secondary = Palette.slate
    static let muted = Palette.slate.opacity(0.8)
    static let line = Palette.slate.opacity(0.3)
    static let placeholder = Palette.slate.opacity(0.15)
    static let divider = Palette.slate.opacity(0.2)
    static let fill = Palette.paper
    static let field = Palette.paper
    static let bar = Palette.paper
    static let card = Color.white
    static let background = Palette.paper
    static let radius: CGFloat = 10
}

extension View {
    /// The wireframe card: light fill, 1 pt slate border, rounded corners.
    func loFiCard(fill: Color = LoFi.card, radius: CGFloat = LoFi.radius) -> some View {
        self
            .background(fill, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(LoFi.line, lineWidth: 1))
    }

    /// Side margins and bottom space shared by every Lo-Fi screen.
    func loFiScreen() -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
    }
}

/// A big bold screen title, used where the navigation bar is hidden.
struct LoFiTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.largeTitle.bold())
            .foregroundStyle(LoFi.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A section heading with an optional trailing link.
struct LoFiHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(LoFi.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }
    }
}

extension LoFiHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.title = title
        self.trailing = EmptyView()
    }
}

/// A small slate label above a group of rows.
struct LoFiLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(LoFi.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Slate explanatory text in a card. Used for empty states and fairness notes.
struct LoFiNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(LoFi.secondary)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .loFiCard(fill: LoFi.bar)
    }
}

/// A box or circle standing in for an icon, seal or photo. Initials sit on an ink circle.
struct LoFiPlaceholder: View {
    var size: CGFloat = 36
    var circle = false
    var text: String? = nil

    var body: some View {
        ZStack {
            if circle && text != nil {
                Circle()
                    .fill(Palette.ink)
            } else if circle {
                Circle()
                    .fill(LoFi.placeholder)
                    .overlay(Circle().stroke(LoFi.line, lineWidth: 1))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LoFi.placeholder)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(LoFi.line, lineWidth: 1))
            }
            if let text {
                Text(text)
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(circle ? Palette.paper : LoFi.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A pill. Dark when selected.
struct LoFiChip: View {
    let title: String
    var selected = false

    var body: some View {
        Text(title)
            .font(.footnote.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.white : LoFi.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(selected ? LoFi.dark : LoFi.fill, in: Capsule())
            .overlay(Capsule().stroke(LoFi.line, lineWidth: 1))
    }
}

/// A row of chips that works like a segmented picker.
struct LoFiChipPicker<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    Button {
                        selection = option
                    } label: {
                        LoFiChip(title: label(option), selected: option == selection)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option == selection ? .isSelected : [])
                }
            }
            .padding(.vertical, 1)
        }
        .scrollIndicators(.hidden)
    }
}

/// Tabs inside a paper-colored bar, the selected one on a white pill.
struct LoFiTabs<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                } label: {
                    Text(label(option))
                        .font(.footnote.weight(option == selection ? .semibold : .regular))
                        .foregroundStyle(option == selection ? LoFi.ink : LoFi.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if option == selection {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.white)
                                    .overlay(RoundedRectangle(cornerRadius: 8)
                                        .stroke(LoFi.line, lineWidth: 1))
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == selection ? .isSelected : [])
            }
        }
        .padding(4)
        .loFiCard(fill: LoFi.field)
    }
}

/// A search box that filters as you type.
struct LoFiSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(LoFi.muted)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(LoFi.muted)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .loFiCard(fill: LoFi.field)
    }
}

/// Looks like a search box. Home wraps it in a link to Explore.
struct LoFiSearchPill: View {
    let prompt: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .accessibilityHidden(true)
            Text(prompt)
            Spacer()
        }
        .font(.subheadline)
        .foregroundStyle(LoFi.muted)
        .padding(.horizontal, 14)
        .frame(height: 40)
        .loFiCard(fill: LoFi.field)
        .accessibilityLabel(prompt)
        .accessibilityAddTraits(.isButton)
    }
}

/// A card row: leading icon, bold title, slate subtitle, optional trailing view.
struct LoFiCardRow<Leading: View, Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LoFi.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(LoFi.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .loFiCard()
    }
}

/// A plain row with a divider under it, like the numbered Most searched list.
struct LoFiListRow<Leading: View>: View {
    let title: String
    var showsChevron = false
    @ViewBuilder var leading: Leading

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                leading
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(LoFi.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(LoFi.muted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            Rectangle()
                .fill(LoFi.divider)
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

extension LoFiListRow where Leading == EmptyView {
    init(_ title: String, showsChevron: Bool = false) {
        self.title = title
        self.showsChevron = showsChevron
        self.leading = EmptyView()
    }
}

/// A capsule for the level, like Federal. Status uses StageBadge.
struct LoFiBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(LoFi.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(LoFi.fill, in: Capsule())
            .overlay(Capsule().stroke(LoFi.line, lineWidth: 1))
    }
}

/// A small rounded box, like "Voted Yes · Sample Insulin Cost Act".
struct LoFiVoteChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(LoFi.ink)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .loFiCard(fill: LoFi.fill, radius: 6)
    }
}

/// A number in a white tile, like Raised $625.
struct LoFiStat: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(LoFi.secondary)
            Text(value)
                .font(.title3.bold())
                .foregroundStyle(LoFi.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .loFiCard(fill: LoFi.card)
        .accessibilityElement(children: .combine)
    }
}

/// A bar. The blue part shows a share from 0 to 1.
struct LoFiBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LoFi.field)
                    .overlay(Capsule().stroke(LoFi.line, lineWidth: 1))
                Capsule()
                    .fill(LoFi.accent)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// One step in a timeline: a dot, a line down to the next step, title and date.
struct LoFiTimelineStep: View {
    let step: LoFiStep
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle()
                    .fill(step.done ? LoFi.dark : Color.white)
                    .overlay(Circle().stroke(LoFi.line, lineWidth: 1))
                    .frame(width: 14, height: 14)
                    .padding(.top, 2)
                if !isLast {
                    Rectangle()
                        .fill(LoFi.line)
                        .frame(width: 2)
                        .frame(minHeight: 22)
                }
            }
            Text(step.title)
                .font(.subheadline.weight(step.done ? .semibold : .regular))
                .foregroundStyle(LoFi.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, isLast ? 0 : 10)
            Spacer(minLength: 8)
            Text(step.date)
                .font(.caption)
                .foregroundStyle(LoFi.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(step.done ? "Done" : "Not yet")
    }
}

/// Statement on top, the linked vote under it. Never rated.
struct LoFiStatementCard: View {
    let statement: Statement
    let linked: [RollCallVote]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("“" + statement.quote + "”")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LoFi.ink)
                .multilineTextAlignment(.leading)
            Text("Said " + statement.day + " · " + statement.venue)
                .font(.caption)
                .foregroundStyle(LoFi.secondary)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    if linked.isEmpty {
                        LoFiVoteChip(text: "No linked vote yet")
                    }
                    ForEach(linked) { vote in
                        LoFiVoteChip(text: ProfileMath.recordText(vote) + " · " + vote.title)
                    }
                }
                Spacer(minLength: 8)
                Text("Source ›")
                    .font(.caption)
                    .foregroundStyle(LoFi.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .loFiCard()
        .accessibilityElement(children: .combine)
    }
}

/// The "How this affects me" box on Policy detail. Uses the Phase 13 Impact model.
struct ImpactCard: View {
    let impact: Impact?

    private var shown: Impact? {
        guard let impact, impact.isComplete else { return nil }
        return impact
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How this affects me")
                .font(.headline)
                .foregroundStyle(LoFi.ink)
                .accessibilityAddTraits(.isHeader)
            if let impact = shown {
                bullet("Taxes: " + impact.taxes.label)
                if let note = impact.taxNote {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                }
                bullet("Who it affects: " + impact.affects.joined(separator: ", "))
                if let cost = impact.costToYou {
                    bullet("Cost to you: " + cost)
                }
                Text("Based on " + impact.basis
                     + ". A plain-language reading of the record, not a rating.")
                    .font(.caption)
                    .foregroundStyle(LoFi.secondary)
            } else {
                Text("Not reviewed yet. Open the source to see who this affects "
                     + "and whether it changes any taxes or fees.")
                    .font(.subheadline)
                    .foregroundStyle(LoFi.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .loFiCard(fill: LoFi.card, radius: 12)
    }

    private func bullet(_ text: String) -> some View {
        Text("• " + text)
            .font(.subheadline)
            .foregroundStyle(LoFi.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The dark full-width button, like Follow this bill.
struct LoFiPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(LoFi.dark.opacity(configuration.isPressed ? 0.8 : 1),
                        in: RoundedRectangle(cornerRadius: LoFi.radius))
    }
}

/// The light button with a thin border, like Report error.
struct LoFiSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline)
            .foregroundStyle(LoFi.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .loFiCard(fill: configuration.isPressed ? LoFi.placeholder : LoFi.card)
    }
}

/// One timeline step on Policy detail.
struct LoFiStep: Identifiable, Hashable {
    let id: String
    let title: String
    let date: String
    let done: Bool
}

/// The Politicians filter chips.
enum ChamberFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case senate = "Senate"
    case house = "House"
    case president = "President"

    var id: Self { self }

    func includes(_ chamber: Chamber) -> Bool {
        switch self {
        case .all: true
        case .senate: chamber == .senate
        case .house: chamber == .house
        case .president: chamber == .president
        }
    }
}

/// Share of disclosed receipts from one source.
struct FundingShare: Identifiable, Hashable {
    let kind: MoneyKind
    let dollars: Int
    let fraction: Double

    var id: MoneyKind { kind }

    var label: String {
        kind == .individual ? "Individuals" : "Committees"
    }
}

/// Small rules behind the Lo-Fi screens, kept out of views so they can be tested.
enum LoFiMath {
    static func greeting(hour: Int) -> String {
        switch hour {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    /// Federal, State or Local / City, read from the record's place.
    static func billLevel(of item: Policy) -> BillLevel {
        if item.place.hasPrefix("Federal") { return .federal }
        if item.place.localizedCaseInsensitiveContains("State") { return .state }
        return .local
    }

    /// The first part of the place, like "Federal" or "Riverbend".
    static func level(of item: Policy) -> String {
        item.place.components(separatedBy: " · ").first ?? item.place
    }

    /// The slate line under a bill's name in a card.
    static func metaLine(for item: Policy) -> String {
        var parts = [level(of: item), item.stageLabel]
        if item.isSample {
            parts.append("Sample")
        }
        return parts.joined(separator: " · ")
    }

    /// Done steps oldest first, then one open step for what happens next.
    static func steps(for item: Policy, history: PolicyHistory?) -> [LoFiStep] {
        var steps: [LoFiStep] = []
        if let history {
            steps = history.events.reversed().map { event in
                LoFiStep(id: event.id, title: event.text, date: event.date, done: true)
            }
        } else if let last = item.lastAction {
            let parts = last.components(separatedBy: " · ")
            let hasDate = parts.count > 1
            steps = [LoFiStep(
                id: "last",
                title: hasDate ? parts.dropFirst().joined(separator: " · ") : last,
                date: hasDate ? parts[0] : "",
                done: true
            )]
        }
        steps.append(LoFiStep(id: "next", title: item.next, date: "Next", done: false))
        return steps
    }

    /// Individuals and committees as shares of disclosed receipts.
    /// A kind with any undisclosed amount is left out, never counted as zero.
    static func shares(_ rows: [MoneyEntry]) -> [FundingShare] {
        let totals: [(MoneyKind, Int)] = [MoneyKind.individual, .committee].compactMap { kind in
            MoneyMath.total(of: kind, in: rows).map { (kind, $0) }
        }
        let sum = totals.reduce(0) { $0 + $1.1 }
        guard sum > 0 else { return [] }
        return totals.map { kind, dollars in
            FundingShare(kind: kind, dollars: dollars, fraction: Double(dollars) / Double(sum))
        }
    }

    /// Words that put a record under an Explore topic tile.
    static func keywords(for topic: Topic) -> [String] {
        switch topic {
        case .healthCare: ["health", "insulin", "medic"]
        case .energy: ["energy", "fuel", "power"]
        case .transportation: ["bus", "road", "highway", "transit", "street"]
        case .taxes: ["tax"]
        }
    }

    static func matches(_ item: Policy, topic: Topic) -> Bool {
        if topic == .taxes, let impact = item.impact, impact.taxes != .noChange {
            return true
        }
        let text = [item.title, item.shortTitle ?? "", item.summary].joined(separator: " ")
        return keywords(for: topic).contains { text.localizedCaseInsensitiveContains($0) }
    }

    static func matches(_ item: Policy, query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return true }
        let fields = [item.title, item.shortTitle ?? "", item.place, item.id, item.summary,
                      item.agency ?? ""] + (item.impact?.affects ?? [])
        return fields.contains { $0.localizedCaseInsensitiveContains(term) }
    }

    static func explore(_ catalog: [Policy], query: String, level: BillLevel?,
                        topic: Topic?) -> [Policy] {
        catalog.filter { item in
            (level == nil || billLevel(of: item) == level)
                && (topic.map { matches(item, topic: $0) } ?? true)
                && matches(item, query: query)
        }
    }

    /// Keeps the first copy of each record ID.
    static func unique(_ items: [Policy]) -> [Policy] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }
}
