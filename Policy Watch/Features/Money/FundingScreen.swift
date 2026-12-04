import SwiftUI

/// Funding summary, laid out like the Lo-Fi wireframe.
/// The full Phase 9 screen (filters, saved views, timeline) is one tap away.
struct FundingScreen: View {
    let person: MoneyCandidate

    private var rows: [MoneyEntry] { person.entries(cycle: 2026) }
    private var shares: [FundingShare] { LoFiMath.shares(rows) }

    private func totalText(_ kind: MoneyKind) -> String {
        MoneyMath.total(of: kind, in: rows)?.formatted(.currency(code: "USD")) ?? "Unavailable"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    LoFiTitle("Funding")
                    Text(rows.isEmpty
                         ? "2026 cycle · coverage unavailable"
                         : "2026 cycle · " + MoneyCandidate.fixturePeriod)
                        .font(.caption)
                        .foregroundStyle(LoFi.secondary)
                    Text("Fictional demo data")
                        .font(.caption.bold())
                        .foregroundStyle(LoFi.secondary)
                }
                HStack(spacing: 10) {
                    LoFiStat(label: "Raised",
                             value: ProfileMath.raised(rows)?.formatted(.currency(code: "USD"))
                                ?? "Unavailable")
                    LoFiStat(label: "Spent", value: totalText(.spending))
                }
                VStack(alignment: .leading, spacing: 10) {
                    LoFiHeader("Where it comes from")
                    if shares.isEmpty {
                        LoFiNote("Unavailable. A share appears only when every amount is disclosed.")
                    }
                    ForEach(shares) { share in
                        HStack(spacing: 12) {
                            Text(share.label)
                                .font(.footnote)
                                .foregroundStyle(LoFi.ink)
                                .frame(width: 92, alignment: .leading)
                            LoFiBar(fraction: share.fraction)
                            Text(share.fraction.formatted(.percent.precision(.fractionLength(0))))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(LoFi.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    LoFiHeader("Disclosures")
                        .padding(.bottom, 6)
                    if rows.isEmpty {
                        LoFiNote("No disclosure coverage.")
                    }
                    ForEach(rows) { row in
                        NavigationLink {
                            MoneyDetail(row: row, person: person)
                        } label: {
                            LoFiListRow(row.kind.rawValue + " · " + row.amount, showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                NavigationLink {
                    MoneyScreen(person: person)
                } label: {
                    Text("Filters, saved views and timeline ›")
                }
                .buttonStyle(LoFiSecondaryButtonStyle())
                LoFiNote("Donations are public disclosures. They do not prove influence. "
                         + "Sources and filing dates are shown on each item.")
            }
            .loFiScreen()
            .padding(.top, 8)
        }
        .background(LoFi.background)
        .navigationTitle("Funding")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("")
            }
        }
    }
}

#Preview {
    NavigationStack {
        FundingScreen(person: MoneyCandidate.directory[0])
    }
}
