import Combine
import StoreKit
import SwiftUI

/// Bronze is free. Silver, Gold & Diamond are paid. Each one includes everything below it.
enum Plan: Int, CaseIterable, Comparable, Identifiable {
    case bronze, silver, gold, diamond

    var id: Int { rawValue }
    static func < (a: Plan, b: Plan) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .bronze: "Bronze"
        case .silver: "Silver"
        case .gold: "Gold"
        case .diamond: "Diamond"
        }
    }

    var icon: String {
        switch self {
        case .bronze: "medal.fill"
        case .silver: "medal.star.fill"
        case .gold: "crown.fill"
        case .diamond: "diamond.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .bronze: [Color(red: 0.80, green: 0.50, blue: 0.20), Color(red: 0.55, green: 0.32, blue: 0.13)]
        case .silver: [Color(red: 0.85, green: 0.87, blue: 0.91), Color(red: 0.55, green: 0.58, blue: 0.64)]
        case .gold: [Color(red: 1.00, green: 0.84, blue: 0.35), Color(red: 0.80, green: 0.58, blue: 0.10)]
        case .diamond: [Color(red: 0.72, green: 0.95, blue: 1.00), Color(red: 0.40, green: 0.62, blue: 0.98)]
        }
    }

    var badge: String? { switch self { case .silver: "Recommended"; case .gold: "Best value"; default: nil } }

    var perks: [String] {
        switch self {
        case .bronze: ["Budgets, bills, goals & unlimited logging", "Cards, Card & ID Vault, friends & bill splits", "Widgets, Apple Watch, PIN & Face ID lock", "Optional faith sections & calendar", "Exports & backups"]
        case .silver: ["Buddy H², your money coach", "Can I Afford It? & Weekly Recap", "Places: go back, or find gas, food & fun", "Subscription Radar & free trial alerts", "My Car: gas, fuel use & service reminders", "Receipt keeper with return & warranty alerts", "Merchant Rules"]
        case .gold: ["Work & Taxes: pay, trips & receipts", "Payday Mode & Save for a Date", "Investing & gold", "Monthly PDF Report"]
        case .diamond: ["Connected Personal, Family & Business accounts", "BUDget Cloud: web & other devices"]
        }
    }

    /// Canadian dollars. Enter the same prices in App Store Connect. Once plans are for sale, the app shows Apple's price instead.
    func plannedPrice(_ period: PlanPeriod) -> Double? {
        switch (self, period) {
        case (.bronze, _): nil
        case (.silver, .weekly): 1.99
        case (.silver, .monthly): 4.99
        case (.silver, .yearly): 47.99
        case (.gold, .weekly): 2.99
        case (.gold, .monthly): 8.99
        case (.gold, .yearly): 79.99
        case (.diamond, .weekly): 4.99
        case (.diamond, .monthly): 14.99
        case (.diamond, .yearly): 119.99
        }
    }

    /// The free trial to set up in App Store Connect.
    var trialDays: Int? { switch self { case .bronze: nil; case .silver: 7; case .gold: 14; case .diamond: 30 } }

    func plannedSaving(_ period: PlanPeriod) -> Int? {
        guard period != .weekly, let price = plannedPrice(period) else { return nil }
        let shorter: PlanPeriod = period == .yearly ? .monthly : .weekly
        guard let other = plannedPrice(shorter) else { return nil }
        return PlanStore.saving(price: price, perYear: period.perYear, comparedTo: other, otherPerYear: shorter.perYear)
    }

    private var key: String { switch self { case .bronze: "bronze"; case .silver: "silver"; case .gold: "gold"; case .diamond: "diamond" } }
    func productID(_ period: PlanPeriod) -> String { "ca.sheridancollege.BudgetApp.\(key).\(period.rawValue)" }

    static func from(productID: String) -> Plan? {
        allCases.first { plan in plan != .bronze && PlanPeriod.allCases.contains { plan.productID($0) == productID } }
    }
}

/// Apple has no two-week period.
enum PlanPeriod: String, CaseIterable, Identifiable {
    case weekly, monthly, yearly

    var id: String { rawValue }
    var title: String { switch self { case .weekly: "Weekly"; case .monthly: "Monthly"; case .yearly: "Yearly" } }
    var perYear: Double { switch self { case .weekly: 52; case .monthly: 12; case .yearly: 1 } }
    var unit: String { switch self { case .weekly: "a week"; case .monthly: "a month"; case .yearly: "a year" } }
}

enum PlanFeature {
    case coach, afford, recap, subscriptions, trials, rules, receipts, places, car
    case work, payday, dates, invest, report
    case connectedAccounts, cloud

    var plan: Plan {
        switch self {
        case .coach, .afford, .recap, .subscriptions, .trials, .rules, .receipts, .places, .car: .silver
        case .work, .payday, .dates, .invest, .report: .gold
        case .connectedAccounts, .cloud: .diamond
        }
    }
}

@MainActor
final class PlanStore: ObservableObject {
    static let shared = PlanStore()
    /// Turn on once the subscriptions exist in App Store Connect. Until then nothing is locked.
    static let isSelling = false

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var current = Plan.bronze
    @Published private(set) var canTryFree = false
    @Published private(set) var isBusy = false
    @Published var message: String?

    private var updates: Task<Void, Never>?

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    func allows(_ feature: PlanFeature) -> Bool { Self.allows(feature, on: current, isSelling: Self.isSelling) }

    /// What a longer period saves, as a whole percent, from the real prices. `nil` when it saves nothing.
    static func saving(price: Double, perYear: Double, comparedTo other: Double, otherPerYear: Double) -> Int? {
        guard price > 0, other > 0 else { return nil }
        let percent = Int((1 - price * perYear / (other * otherPerYear)) * 100)
        return percent > 0 ? percent : nil
    }

    /// Yearly next to monthly, & monthly next to weekly.
    func saving(_ plan: Plan, _ period: PlanPeriod) -> Int? {
        let shorter: PlanPeriod? = switch period { case .weekly: nil; case .monthly: .weekly; case .yearly: .monthly }
        guard let shorter, let product = products[plan.productID(period)], let other = products[plan.productID(shorter)] else { return nil }
        return Self.saving(price: NSDecimalNumber(decimal: product.price).doubleValue, perYear: period.perYear,
                           comparedTo: NSDecimalNumber(decimal: other.price).doubleValue, otherPerYear: shorter.perYear)
    }

    static func allows(_ feature: PlanFeature, on plan: Plan, isSelling: Bool) -> Bool { !isSelling || plan >= feature.plan }

    func load() async {
        guard products.isEmpty else { return }
        let ids = Plan.allCases.filter { $0 != .bronze }.flatMap { plan in PlanPeriod.allCases.map { plan.productID($0) } }
        let loaded = (try? await Product.products(for: ids)) ?? []
        products = Dictionary(loaded.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // One free trial per person, whichever plan it was.
        if let subscription = loaded.first?.subscription { canTryFree = await subscription.isEligibleForIntroOffer }
    }

    func refresh() async {
        var best = Plan.bronze
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement, transaction.revocationDate == nil,
                  let plan = Plan.from(productID: transaction.productID) else { continue }
            best = Swift.max(best, plan)
        }
        current = best
    }

    func buy(_ product: Product) async {
        isBusy = true
        defer { isBusy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                canTryFree = false
            case .success(.unverified):
                message = "Apple couldn't confirm that purchase. You weren't given the plan. Try Restore Purchases."
            case .pending:
                message = "Waiting for approval. The plan starts once it's approved."
            case .userCancelled: break
            @unknown default: break
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await AppStore.sync()
            await refresh()
            message = current == .bronze ? "No active plan was found for this Apple Account." : "Your plan is back."
        } catch StoreKitError.userCancelled {
        } catch {
            message = error.localizedDescription
        }
    }
}

/// Shows the feature, or the plans when it isn't included. What was already saved always stays.
struct PlanGate<Content: View>: View {
    @ObservedObject private var plans = PlanStore.shared
    let feature: PlanFeature
    @ViewBuilder var content: Content

    var body: some View {
        if plans.allows(feature) { content } else { PlansView(needed: feature.plan) }
    }
}

struct PlansView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var plans = PlanStore.shared
    var needed: Plan?
    @State private var period = PlanPeriod.monthly
    @State private var showingManage = false
    @State private var legal: LegalDocument?

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 16) {
                        if let needed {
                            Text("\(store.l("This is part of")) \(needed.title). \(store.l("Everything you've already saved stays yours."))")
                                .font(.subheadline)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                        Picker(store.l("Billing"), selection: $period) {
                            ForEach(PlanPeriod.allCases) { Text(store.l($0.title)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                        ForEach(Plan.allCases) { card($0) }
                        footer
                    }
                    .padding(.vertical)
                }
            }
            .navigationTitle(store.l("Plans"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } } }
        }
        .task { await plans.load() }
        #if os(iOS)
        .manageSubscriptionsSheet(isPresented: $showingManage)
        #endif
        .sheet(item: $legal) { LegalView(document: $0).h2Sheet(store) }
        .alert(store.l("Plans"), isPresented: Binding(get: { plans.message != nil }, set: { if !$0 { plans.message = nil } })) {
            Button(store.l("OK"), role: .cancel) {}
        } message: {
            Text(store.l(plans.message ?? ""))
        }
    }

    private func card(_ plan: Plan) -> some View {
        HalalCard {
            HStack {
                Image(systemName: plan.icon)
                    .font(.title2)
                    .foregroundStyle(LinearGradient(colors: plan.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .accessibilityHidden(true)
                Text(store.l(plan.title)).font(.system(.title3, design: .rounded, weight: .heavy))
                if plan == .bronze { Text(store.l("Free")).font(.subheadline.bold()).foregroundStyle(.secondary) }
                Spacer()
                if let badge = plan.badge, plan != plans.current || !PlanStore.isSelling { tag(store.l(badge), plan) }
                if plan == plans.current, PlanStore.isSelling {
                    Text(store.l("Your plan")).font(.caption.bold()).foregroundStyle(.green)
                }
            }
            if plan > .bronze { Text("\(store.l("Everything in")) \(Plan(rawValue: plan.rawValue - 1)?.title ?? "")").font(.caption.bold()).foregroundStyle(.secondary) }
            ForEach(plan.perks, id: \.self) { perk in
                Label(store.l(perk), systemImage: "checkmark").font(.subheadline)
            }
            if plan != .bronze, plan != plans.current, let product = plans.products[plan.productID(period)] {
                let trial = plans.canTryFree ? product.subscription?.introductoryOffer.flatMap { $0.paymentMode == .freeTrial ? $0.period : nil } : nil
                if let saving = plans.saving(plan, period) {
                    Text("\(store.l("Save")) \(saving)% \(store.l(period == .yearly ? "compared to monthly" : "compared to weekly"))").font(.subheadline.bold()).foregroundStyle(.green)
                }
                Button { Task { await plans.buy(product) } } label: {
                    Text(trial.map { "\(store.l("Try free for")) \(length($0))" } ?? store.l("Choose")).font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
                .disabled(plans.isBusy)
                Text("\(trial == nil ? "" : store.l("Then") + " ")\(product.displayPrice) \(store.l(period.unit)). \(store.l("Renews by itself until you cancel."))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if !PlanStore.isSelling, let price = plan.plannedPrice(period), let days = plan.trialDays {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(price, format: .currency(code: "CAD")).font(.system(.title2, design: .rounded, weight: .heavy))
                    Text(store.l(period.unit)).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if let saving = plan.plannedSaving(period) {
                        Text("\(store.l("Save")) \(saving)%").font(.subheadline.bold()).foregroundStyle(.green)
                    }
                }
                Text("\(days) \(store.l("days free first"))").font(.caption).foregroundStyle(.secondary)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(LinearGradient(colors: plan.colors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: plan.badge == nil ? 1.5 : 3)
                .padding(.horizontal)
                .allowsHitTesting(false)
        }
    }

    private func tag(_ text: String, _ plan: Plan) -> some View {
        Text(H2L10n.t(text))
            .font(.caption.bold())
            .foregroundStyle(.black)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(LinearGradient(colors: plan.colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: .capsule)
    }

    private func length(_ period: Product.SubscriptionPeriod) -> String {
        switch period.unit {
        case .day: "\(period.value) \(store.l("days"))"
        case .week: "\(period.value * 7) \(store.l("days"))"
        case .month: "\(period.value) \(store.l(period.value == 1 ? "month" : "months"))"
        case .year: "\(period.value) \(store.l(period.value == 1 ? "year" : "years"))"
        @unknown default: ""
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if PlanStore.isSelling {
                Button(store.l("Restore Purchases")) { Task { await plans.restore() } }.disabled(plans.isBusy)
                #if os(iOS)
                if plans.current != .bronze { Button(store.l("Manage or Cancel")) { showingManage = true } }
                #endif
                Text(store.l("Cancel at least a day before a trial or period ends and you won't be charged again. One free trial per person."))
            } else {
                Text(store.l("Plans aren't for sale yet. These are the planned prices in Canadian dollars. Until then, everything is unlocked."))
            }
            HStack(spacing: 20) {
                Button(store.l("Terms")) { legal = .terms }
                Button(store.l("Privacy")) { legal = .privacy }
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }
}
