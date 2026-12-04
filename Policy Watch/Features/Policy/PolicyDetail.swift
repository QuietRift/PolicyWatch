import SwiftUI

/// Bill detail, laid out like the Lo-Fi wireframe.
struct PolicyDetail: View {
    @EnvironmentObject var library: Library
    let item: Policy
    @State private var showsOfficialTitle = false

    private var history: PolicyHistory? { PolicyHistory.sample(for: item) }
    private var following: Bool { library.contains(item, on: .watch) }
    private var saved: Bool { library.contains(item, on: .saved) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                titleBlock
                ImpactCard(impact: item.impact)
                summary
                timeline
                votes
                source
            }
            .loFiScreen()
            .padding(.top, 8)
        }
        .background(LoFi.background)
        .safeAreaInset(edge: .bottom) { followBar }
        .navigationTitle(item.headline)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    library.toggle(item, on: .saved)
                } label: {
                    Image(systemName: saved ? "star.fill" : "star")
                }
                .accessibilityLabel(saved ? "Saved. Remove bookmark" : "Save policy")
                ShareLink(item: item.source?.absoluteString ?? (item.headline + " · " + item.place)) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share")
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                LoFiBadge(text: LoFiMath.level(of: item))
                StageBadge(label: item.stageLabel, stage: item.stage)
                if item.isSample {
                    LoFiBadge(text: "Sample")
                }
            }
            Text(item.headline)
                .font(.title2.bold())
                .foregroundStyle(LoFi.ink)
                .accessibilityAddTraits(.isHeader)
            if item.headline != item.title {
                DisclosureGroup("Official title", isExpanded: $showsOfficialTitle) {
                    Text(item.title)
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .font(.footnote)
                .tint(LoFi.secondary)
            }
            if item.place != LoFiMath.level(of: item) {
                Text(item.place)
                    .font(.footnote)
                    .foregroundStyle(LoFi.secondary)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            LoFiHeader(item.isSample ? "What this means" : "Summary")
            Text(item.summary)
                .font(.subheadline)
                .foregroundStyle(LoFi.ink)
            if !item.isSample {
                Text("Publisher abstract.")
                    .font(.caption)
                    .foregroundStyle(LoFi.muted)
            }
        }
    }

    private var timeline: some View {
        let steps = LoFiMath.steps(for: item, history: history)
        return VStack(alignment: .leading, spacing: 10) {
            LoFiHeader("Timeline")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    LoFiTimelineStep(step: step, isLast: index == steps.count - 1)
                }
            }
            NavigationLink {
                RecordHistory(item: item)
            } label: {
                Text("Full timeline and votes ›")
                    .font(.subheadline)
                    .foregroundStyle(LoFi.secondary)
            }
        }
    }

    private var votes: some View {
        VStack(alignment: .leading, spacing: 10) {
            LoFiHeader("How members voted")
            if let motion = history?.motion {
                Text(motion.body + " · " + motion.question + " · " + motion.outcome)
                    .font(.caption)
                    .foregroundStyle(LoFi.secondary)
                ForEach(motion.votes) { vote in
                    HStack(spacing: 12) {
                        LoFiPlaceholder(size: 28, circle: true)
                        Text(vote.member)
                            .font(.subheadline)
                            .foregroundStyle(LoFi.ink)
                        Spacer()
                        ChoiceBadge(choice: vote.choice)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("A committee motion is not a vote on the policy itself.")
                    .font(.caption)
                    .foregroundStyle(LoFi.muted)
            } else {
                Text("Individual votes: unknown. The source has not supplied them.")
                    .font(.subheadline)
                    .foregroundStyle(LoFi.secondary)
            }
        }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 6) {
            LoFiHeader("Source")
            Group {
                if let source = item.source {
                    if let agency = item.agency {
                        Text("Issuing agency: " + agency)
                    }
                    Text("Published: " + (item.published ?? "Undated"))
                    Link("Read the published document ›", destination: source)
                        .foregroundStyle(LoFi.ink)
                    Text("Federal Register. The summary above is the publisher's abstract.")
                } else {
                    Text("Sample record · fictional. No government record exists for it.")
                }
            }
            .font(.footnote)
            .foregroundStyle(LoFi.secondary)
        }
    }

    private var followBar: some View {
        Button {
            library.toggle(item, on: .watch)
        } label: {
            Text(following ? "Following · Tap to unfollow" : "Follow this bill")
        }
        .buttonStyle(LoFiPrimaryButtonStyle())
        .accessibilityValue(following ? "On" : "Off")
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(LoFi.background)
    }
}

#Preview {
    NavigationStack {
        PolicyDetail(item: Policy.samples[0])
    }
    .environmentObject(Library())
}
