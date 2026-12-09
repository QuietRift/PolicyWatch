import SwiftUI

enum ProfileTab: String, CaseIterable, Identifiable {
    case record = "Statements"
    case votes = "Votes"
    case money = "Funding"
    case timeline = "Timeline"

    var id: Self { self }
}

/// The same template for every official, laid out like the Lo-Fi wireframe.
/// Compiled from records, never run by the official. Real officials come from the
/// bundled roster; the Phase 10 fixtures stay fictional.
struct ProfileScreen: View {
    let official: Official
    @State private var tab = ProfileTab.record
    @State private var topic: Topic?
    @State private var search = ""
    @State private var shownCount = 50
    @AppStorage("profile.follows.v1") private var followData = Data()

    private var follows: ProfileFollows { ProfileFollows.decode(followData) }
    private var isFollowing: Bool { follows.contains(official.id) }
    private var rows: [MoneyEntry] { official.money.entries(cycle: 2026) }
    private var shownVotes: [RollCallVote] {
        ProfileMath.filter(official.votes, topic: topic, search: search)
    }

    /// Phase 17: a real member of Congress gets their roll-call votes when the profile opens.
    init(official: Official) {
        self.official = official.withRecordedVotes()
    }

    private var hasTopics: Bool { official.votes.contains { $0.topic != nil } }

    /// Phase 18: this member's FEC totals, when the money file has them.
    private var totals: CampaignTotals? { MoneyBook.current?.totals(for: official) }

    private var raisedText: String {
        ProfileMath.raised(rows)?.formatted(.currency(code: "USD")) ?? "Unavailable"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                buttons
                LoFiTabs(options: ProfileTab.allCases, selection: $tab) { $0.rawValue }
                switch tab {
                case .record: recordTab
                case .votes: votesTab
                case .money: moneyTab
                case .timeline: timelineTab
                }
                fundingSnapshot
                NavigationLink {
                    ProfileMethod()
                } label: {
                    Text("How profiles are built ›")
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                }
            }
            .loFiScreen()
            .padding(.top, 8)
        }
        .background(LoFi.background)
        .navigationTitle(official.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                PortraitView(official: official, size: 84)
                VStack(alignment: .leading, spacing: 4) {
                    Text(official.name)
                        .font(.title2.bold())
                        .foregroundStyle(LoFi.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(official.officeLine)
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                    if !official.party.isEmpty {
                        Text(official.party)
                            .font(.caption)
                            .foregroundStyle(LoFi.secondary)
                    }
                    Text("In office since " + official.since + " · " + official.upcoming)
                        .font(.caption)
                        .foregroundStyle(LoFi.secondary)
                }
            }
            if let credit = official.photoCredit {
                Text("Photo: " + credit)
                    .font(.caption2)
                    .foregroundStyle(LoFi.muted)
            }
            Text("Compiled by Policy Watch from public records. Not run by, or affiliated "
                 + "with, this official." + (official.fromRoster ? "" : " Fictional demo profile."))
                .font(.caption)
                .foregroundStyle(LoFi.muted)
            if let source = official.source {
                Link(source.host() == "openstates.org" ? "Open States profile ›"
                                                        : "Official biography ›",
                     destination: source)
                    .font(.caption)
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button(isFollowing ? "Following" : "Follow") {
                toggleFollow()
            }
            .buttonStyle(LoFiPrimaryButtonStyle())
            .accessibilityValue(isFollowing ? "On" : "Off")
            ShareLink(item: ProfileMath.correctionNote(profile: official.id,
                                                       record: "Whole profile")) {
                Text("Report error")
            }
            .buttonStyle(LoFiSecondaryButtonStyle())
        }
    }

    @ViewBuilder private var recordTab: some View {
        LoFiLabel("Statement vs. vote")
        if official.statements.isEmpty {
            LoFiNote("No statements reviewed yet.")
        }
        ForEach(official.statements) { statement in
            NavigationLink {
                StatementDetail(statement: statement, official: official)
            } label: {
                LoFiStatementCard(
                    statement: statement,
                    linked: ProfileMath.linkedVotes(for: statement, in: official.votes)
                )
            }
            .buttonStyle(.plain)
        }
        Text("Policy Watch shows statements beside the record. It does not rate them.")
            .font(.caption)
            .foregroundStyle(LoFi.muted)
    }

    @ViewBuilder private var votesTab: some View {
        if !official.chamber.castsRollCallVotes {
            LoFiNote(nonVoterNote)
        } else if official.fromRoster && official.votes.isEmpty {
            LoFiNote(VoteBook.current == nil
                     ? "Roll-call votes aren't in the app yet. Add the votes file from Phase 17."
                     : "No roll-call votes found for this member in this Congress yet.")
        } else {
            HStack(spacing: 10) {
                LoFiStat(label: "Votes cast", value: ProfileMath.castText(official.votes))
                LoFiStat(label: "Missed votes", value: ProfileMath.missedText(official.votes))
            }
            if hasTopics {
                Picker("Topic", selection: $topic) {
                    Text("All topics").tag(Topic?.none)
                    ForEach(Topic.allCases) { item in
                        Text(item.rawValue).tag(Optional(item))
                    }
                }
                .pickerStyle(.menu)
                .tint(LoFi.ink)
            }
            LoFiSearchField(prompt: "Search bill number or title", text: $search)
            LazyVStack(spacing: 16) {
                ForEach(shownVotes.prefix(shownCount)) { vote in
                    NavigationLink {
                        VoteDetail(vote: vote, official: official)
                    } label: {
                        LoFiCardRow(title: vote.bill + " · " + vote.title,
                                    subtitle: vote.day + " · " + vote.question) {
                            EmptyView()
                        } trailing: {
                            ChoiceBadge(choice: vote.choice)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.plain)
                }
            }
            if shownVotes.count > shownCount {
                Button("Show " + String(min(50, shownVotes.count - shownCount)) + " more") {
                    shownCount += 50
                }
                .buttonStyle(LoFiSecondaryButtonStyle())
            }
            if shownVotes.isEmpty {
                LoFiNote(official.votes.isEmpty
                         ? "No votes loaded for this demo profile."
                         : "No votes match this filter.")
            }
            if official.fromRoster {
                Text("Roll calls from the Clerk of the House and the U.S. Senate"
                     + (VoteBook.current?.throughText.map { ", through " + $0 } ?? "")
                     + ". Counts cover only votes taken while this person was a member. "
                     + "Attendance checks aren't counted.")
                    .font(.caption)
                    .foregroundStyle(LoFi.muted)
            }
        }
    }

    private var nonVoterNote: String {
        switch official.chamber {
        case .cabinet:
            "Cabinet members don't cast roll-call votes in Congress. The Vice President "
                + "votes only to break a Senate tie."
        case .stateSenate, .stateHouse:
            "State roll-call votes aren't in the app yet. They come from the legislature's "
                + "journals in a later phase."
        default:
            "Presidents don't cast roll-call votes. Bill signings and vetoes need "
                + "their own source and come in a later phase."
        }
    }

    @ViewBuilder private var moneyTab: some View {
        if official.fromRoster {
            realMoney
        } else {
            demoMoney
        }
    }

    @ViewBuilder private var realMoney: some View {
        if official.chamber.isState {
            LoFiNote("State campaigns report to the state, not the FEC. State campaign finance "
                     + "comes in a later phase.")
        } else if !official.chamber.castsRollCallVotes {
            LoFiNote("Campaign finance here covers members of Congress. Presidential campaigns "
                     + "file under their own committees and come in a later phase.")
        } else if let totals, let cycle = MoneyBook.current?.file.cycle {
            HStack(spacing: 10) {
                LoFiStat(label: "Raised", value: MoneyRules.dollars(totals.receipts))
                LoFiStat(label: "Spent", value: MoneyRules.dollars(totals.disbursements))
            }
            LoFiStat(label: "Cash on hand", value: MoneyRules.dollars(totals.cashOnHand))
            LoFiLabel("Where it came from")
            if totals.shares.isEmpty {
                LoFiNote("The FEC lists no breakdown for this cycle.")
            }
            ForEach(totals.shares) { share in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(share.label)
                        Spacer()
                        Text(MoneyRules.dollars(share.dollars))
                            .monospacedDigit()
                    }
                    .font(.subheadline)
                    .foregroundStyle(LoFi.ink)
                    LoFiBar(fraction: share.fraction)
                }
                .accessibilityElement(children: .combine)
            }
            Text("Shares of everything raised. Transfers, loans and refunds aren't shown, so "
                 + "the parts may not add up to the total.")
                .font(.caption)
                .foregroundStyle(LoFi.muted)
            Text("Campaign committees · " + MoneyRules.coverage(totals, cycle: cycle))
                .font(.caption)
                .foregroundStyle(LoFi.secondary)
            if let source = totals.sourceURL {
                Link("FEC filings ›", destination: source)
                    .font(.caption)
            }
            Text("Money and votes appear on separate tracks. A donation near a vote, or from a "
                 + "group with an interest in a bill, does not show influence.")
                .font(.caption)
                .foregroundStyle(LoFi.muted)
        } else {
            LoFiNote(MoneyBook.current == nil
                     ? "Campaign finance isn't in the app yet. Add the money file from Phase 18."
                     : "No FEC totals are matched to this member yet.")
        }
    }

    @ViewBuilder private var demoMoney: some View {
        HStack(spacing: 10) {
            LoFiStat(label: "Receipts", value: raisedText)
            LoFiStat(label: "Spending", value: MoneyMath.total(of: .spending, in: rows)?
                .formatted(.currency(code: "USD")) ?? "Unavailable")
        }
        Text(rows.isEmpty ? "Coverage unavailable for this profile." : MoneyCandidate.fixturePeriod)
            .font(.caption)
            .foregroundStyle(LoFi.secondary)
        Text("Money and votes appear on separate tracks. A nearby date or a shared "
             + "topic does not show influence.")
            .font(.caption)
            .foregroundStyle(LoFi.muted)
    }

    @ViewBuilder private var timelineTab: some View {
        let events = ProfileMath.timeline(for: official)
        LoFiLabel("Statements and votes · most recent first")
        if events.isEmpty {
            LoFiNote("No dated statements or votes.")
        }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(events) { event in
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.day + " · " + event.label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LoFi.secondary)
                    Text(event.text)
                        .font(.subheadline)
                        .foregroundStyle(LoFi.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(LoFi.divider).frame(height: 1)
                }
                .accessibilityElement(children: .combine)
            }
        }
        LoFiLabel("Financial disclosures · separate track")
        if rows.isEmpty {
            LoFiNote("No disclosure coverage.")
        }
        VStack(spacing: 0) {
            ForEach(rows.sorted { $0.day > $1.day }) { row in
                NavigationLink {
                    MoneyDetail(row: row, person: official.money)
                } label: {
                    LoFiListRow(row.day + " · " + row.kind.rawValue + " · " + row.amount,
                                showsChevron: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Always under the tabs, like the wireframe. Opens Funding for the demo profiles.
    private var fundingSnapshot: some View {
        VStack(alignment: .leading, spacing: 8) {
            LoFiLabel("Funding snapshot")
            if official.fromRoster {
                realFundingLink
            } else {
                demoFundingLink
            }
        }
        .padding(.top, 4)
    }

    /// Opens the Funding tab for a real member of Congress.
    @ViewBuilder private var realFundingLink: some View {
        if let totals {
            Button {
                tab = .money
            } label: {
                HStack(spacing: 12) {
                    LoFiBar(fraction: totals.shares.first?.fraction ?? 0)
                    Text(MoneyRules.dollars(totals.receipts) + " raised ›")
                        .font(.footnote)
                        .foregroundStyle(LoFi.ink)
                        .fixedSize()
                }
                .padding(14)
                .loFiCard()
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Funding: " + MoneyRules.dollars(totals.receipts) + " raised")
            }
            .buttonStyle(.plain)
        } else {
            LoFiNote(official.chamber.castsRollCallVotes ? "No FEC totals matched yet."
                     : official.chamber.isState ? "State campaign finance comes in a later phase."
                     : "Campaign finance covers members of Congress.")
        }
    }

    private var demoFundingLink: some View {
        Group {
            NavigationLink {
                FundingScreen(person: official.money)
            } label: {
                HStack(spacing: 12) {
                    LoFiBar(fraction: LoFiMath.shares(rows).first?.fraction ?? 0)
                    Text(raisedText + " raised ›")
                        .font(.footnote)
                        .foregroundStyle(LoFi.ink)
                        .fixedSize()
                }
                .padding(14)
                .loFiCard()
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Funding: " + raisedText + " raised")
            }
            .buttonStyle(.plain)
        }
    }

    private func toggleFollow() {
        var updated = follows
        updated.toggle(official.id)
        followData = updated.encoded()
    }
}

#Preview {
    NavigationStack {
        ProfileScreen(official: Official.vale)
    }
}
