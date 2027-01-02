import SwiftUI

/// Lists recurring charges detected in the ledger, flags price hikes / duplicates / overlapping services,
/// and converts them into tracked monthly bills in one tap.
struct SubscriptionRadarView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State private var justTracked: Set<String> = []
    @State private var removing: DetectedSubscription?

    private var subscriptions: [DetectedSubscription] { store.detectedSubscriptions }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 16) {
                        summaryCard
                        BillAnomalyCard()
                        overlapCard
                        if subscriptions.isEmpty {
                            ContentUnavailableView(
                                "No Recurring Charges Yet",
                                systemImage: "dot.radiowaves.left.and.right",
                                description: Text("Subscriptions appear once a known service (Netflix, Spotify, gym, phone…) is logged, or any merchant repeats weekly, monthly or yearly. Importing a bank statement adds history fast.")
                            )
                            .padding(.top, 30)
                        }
                        ForEach(subscriptions) { sub in
                            row(sub)
                        }
                        removedCard
                    }
                    .padding()
                }
            }
            .navigationTitle("Subscription Radar")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    let untracked = subscriptions.filter { !$0.isTrackedAsBill }
                    Button("Track All") {
                        for sub in untracked {
                            store.trackSubscriptionAsBill(sub)
                            justTracked.insert(sub.merchantKey)
                        }
                    }
                    .disabled(untracked.isEmpty)
                }
            }
            .alert(removing?.displayName ?? "", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { sub in
                if !SubscriptionRadarService.bills(for: sub, in: store.monthlyBills).isEmpty {
                    Button(store.l("Remove & delete its bill"), role: .destructive) { remove(sub, deletingBill: true) }
                    Button(store.l("Remove, keep the bill")) { remove(sub, deletingBill: false) }
                } else {
                    Button(store.l("Remove"), role: .destructive) { remove(sub, deletingBill: false) }
                }
                Button(store.l("Cancel"), role: .cancel) {}
            } message: { _ in
                Text(store.l("This only changes BUDget. To stop the charges, cancel with the company."))
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func remove(_ sub: DetectedSubscription, deletingBill: Bool) {
        store.removeSubscription(sub, deletingBill: deletingBill)
        justTracked.remove(sub.merchantKey)
    }

    @ViewBuilder
    private var removedCard: some View {
        let removed = store.removedSubscriptions
        if !removed.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.l("Removed")).font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(.secondary)
                ForEach(removed) { sub in
                    HStack {
                        Text(sub.displayName).font(.subheadline)
                        Spacer()
                        Button(store.l("Put back")) { store.restoreSubscription(sub) }
                            .font(.caption.weight(.bold))
                            .buttonStyle(.bordered)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
        }
    }

    private var summaryCard: some View {
        let monthly = subscriptions.reduce(0) { $0 + $1.monthlyEquivalent }
        let hikes = subscriptions.filter(\.isPriceHike).count
        let dupes = subscriptions.filter(\.hasDuplicateCharge).count
        return VStack(alignment: .leading, spacing: 8) {
            Text("RECURRING SPEND")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)
            Text("\(monthly.formattedCurrency(privacyHidden: store.isPrivacyMode))/mo")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(H2Theme.primaryText)
            Text("\((monthly * 12).formattedCurrency(privacyHidden: store.isPrivacyMode)) per year across \(subscriptions.count) charges")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                if hikes > 0 { badge("\(hikes) price hike\(hikes == 1 ? "" : "s")", color: .red, icon: "arrow.up.right") }
                if dupes > 0 { badge("\(dupes) double charge\(dupes == 1 ? "" : "s")", color: .orange, icon: "exclamationmark.2") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent, glow: 0.2)
    }

    @ViewBuilder
    private var overlapCard: some View {
        let overlaps = SubscriptionRadarService.overlappingFamilies(in: subscriptions)
        if !overlaps.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Overlapping services", systemImage: "square.on.square")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(H2Theme.notice)
                ForEach(overlaps.keys.sorted(), id: \.self) { family in
                    let subs = overlaps[family] ?? []
                    let total = subs.reduce(0) { $0 + $1.monthlyEquivalent }
                    Text("\(family): \(subs.map(\.displayName).joined(separator: " + ")) — \(total.formattedCurrency)/mo. Keeping one could save \((total - (subs.map(\.monthlyEquivalent).max() ?? 0)).formattedCurrency)/mo.")
                        .font(.caption)
                        .foregroundStyle(H2Theme.primaryText.opacity(0.9))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
        }
    }

    private func row(_ sub: DetectedSubscription) -> some View {
        let tracked = sub.isTrackedAsBill || justTracked.contains(sub.merchantKey)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: sub.iconName)
                    .font(.headline)
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .frame(width: 38, height: 38)
                    .background(store.activeAccent.primary.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(sub.displayName)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text("\(sub.cadence.rawValue) • \(sub.occurrences)× • last \(sub.lastChargeDate.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(sub.latestAmount.formattedCurrency(privacyHidden: store.isPrivacyMode))
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(H2Theme.primaryText)
                    if let next = sub.nextExpectedDate {
                        Text("next ~\(next.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Button { removing = sub } label: {
                    Image(systemName: "trash").font(.subheadline).foregroundStyle(.secondary).frame(width: 34, height: 38)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.l("Remove"))
            }
            HStack(spacing: 6) {
                if sub.isPriceHike, let prev = sub.previousAmount {
                    badge("Up \(sub.priceChange.formattedCurrency) from \(prev.formattedCurrency)", color: .red, icon: "arrow.up.right")
                }
                if sub.hasDuplicateCharge {
                    badge("Charged twice in one cycle", color: .orange, icon: "exclamationmark.2")
                }
                if let family = sub.serviceFamily {
                    badge(family, color: store.activeAccent.inkHighlight, icon: "tag.fill")
                }
            }
            if tracked {
                Label("Tracked as a monthly bill", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.green)
            } else {
                Button {
                    store.trackSubscriptionAsBill(sub)
                    justTracked.insert(sub.merchantKey)
                } label: {
                    Label("Track as Bill (\(sub.monthlyEquivalent.formattedCurrency)/mo, day \(min(max(sub.dayOfMonth, 1), 28)))", systemImage: "calendar.badge.plus")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private func badge(_ text: String, color: Color, icon: String) -> some View {
        Label(H2L10n.t(text), systemImage: icon)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.16))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}
