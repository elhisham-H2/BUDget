import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - BUDget Wrapped Story Recap Engine

nonisolated enum WrappedPeriod: String, CaseIterable, Identifiable, Sendable {
    case thisMonth = "This Month"
    case last30Days = "Last 30 Days"
    case thisYear = "This Year"

    var id: String { rawValue }
}

nonisolated struct BudgetWrappedReport: Hashable, Sendable {
    let period: WrappedPeriod
    let transactionCount: Int
    let totalIncome: Double
    let totalSpent: Double
    let netSaved: Double
    let savingsRatePercent: Double
    let topCategoryName: String
    let topCategoryAmount: Double
    let topCategoryIcon: String
    let topMerchantName: String
    let topMerchantVisits: Int
    let topMerchantAmount: Double
    let longestNoSpendStreak: Int
    let quietNoSpendDays: Int
    let bestCardName: String
    let bestCardRate: Double
    let estimatedCashback: Double
    let passesTotalValue: Double
    let personalityTitle: String
    let personalityEmoji: String
    let personalityNote: String
}

enum BudgetWrappedEngine {
    static func generate(
        period: WrappedPeriod = .thisMonth,
        transactions: [AppTransaction],
        categories: [BudgetCategory],
        cards: [WalletCard],
        vaultItems: [VaultItem],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> BudgetWrappedReport {
        let startDate: Date
        let dayCountForStreak: Int
        let startOfToday = calendar.startOfDay(for: referenceDate)

        switch period {
        case .thisMonth:
            let comps = calendar.dateComponents([.year, .month], from: startOfToday)
            startDate = calendar.date(from: comps) ?? startOfToday
            dayCountForStreak = max(1, calendar.component(.day, from: startOfToday))
        case .last30Days:
            startDate = calendar.date(byAdding: .day, value: -29, to: startOfToday) ?? startOfToday
            dayCountForStreak = 30
        case .thisYear:
            let year = calendar.component(.year, from: startOfToday)
            startDate = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? startOfToday
            let dayOfYear = calendar.ordinality(of: .day, in: .year, for: startOfToday) ?? 30
            dayCountForStreak = max(1, min(dayOfYear, 366))
        }

        let filtered = transactions.filter { $0.date >= startDate && $0.date <= referenceDate }
        let income = filtered.filter { $0.type == .income }.reduce(0.0) { $0 + max(0, $1.amount) }
        let expenses = filtered.filter { $0.type == .expense && $0.amount > 0 }
        let spent = expenses.reduce(0.0) { $0 + $1.amount }
        let netSaved = income - spent
        let savingsRate = income > 0 ? (netSaved / income) * 100.0 : 0.0

        // Top category
        let catTotals = Dictionary(grouping: expenses, by: \.categoryId)
            .mapValues { list in list.reduce(0.0) { $0 + $1.amount } }
        let topCatPair = catTotals.max { $0.value < $1.value }
        let topCategory = categories.first { $0.id == topCatPair?.key }
        let topCategoryName = topCategory?.name ?? "Everyday"
        let topCategoryAmount = topCatPair?.value ?? 0
        let topCategoryIcon = topCategory?.iconName ?? "bag.fill"

        // Top merchant
        let merchantGroups = Dictionary(grouping: expenses) { tx -> String in
            let cleaned = tx.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? "Merchant" : cleaned
        }
        let topMerchant = merchantGroups.max { lhs, rhs in
            let lhsSum = lhs.value.reduce(0.0) { $0 + $1.amount }
            let rhsSum = rhs.value.reduce(0.0) { $0 + $1.amount }
            if abs(lhsSum - rhsSum) > 0.01 { return lhsSum < rhsSum }
            return lhs.value.count < rhs.value.count
        }
        let topMerchantName = topMerchant?.key ?? "No Spend Yet"
        let topMerchantVisits = topMerchant?.value.count ?? 0
        let topMerchantAmount = topMerchant?.value.reduce(0.0) { $0 + $1.amount } ?? 0

        // Quiet no-spend days & streak within period up to today
        let spendDays = Set(expenses.map { calendar.startOfDay(for: $0.date) })
        var quietDays = 0
        var longestStreak = 0
        var currentStreak = 0
        for offset in 0..<dayCountForStreak {
            let day = calendar.date(byAdding: .day, value: -offset, to: startOfToday) ?? startOfToday
            if day < startDate { continue }
            if spendDays.contains(day) {
                currentStreak = 0
            } else {
                quietDays += 1
                currentStreak += 1
                if currentStreak > longestStreak {
                    longestStreak = currentStreak
                }
            }
        }

        // Card rewards & Vault value
        let topCard = CardRewardsOptimizer.bestCard(for: .everyday, in: cards)
        let bestCardName = topCard?.card.nickname ?? cards.first?.nickname ?? "Add a Card"
        let bestCardRate = topCard?.effectiveRate ?? cards.first?.cashbackPercent ?? 0
        let cashbackEarned = expenses.reduce(0.0) { partial, tx in
            let rate = cards.first { $0.id == tx.cardId }?.cashbackPercent
                ?? (tx.paymentMethod == .applePay ? max(1.0, bestCardRate) : 0.0)
            return partial + (tx.amount * rate / 100.0)
        }
        let passesSummary = VaultPointsValuation.summarize(vaultItems)

        // Money personality archetype
        let personality: (title: String, emoji: String, note: String)
        if savingsRate >= 25 {
            personality = ("Vault Builder", "🏛️", "You kept more than a quarter of your income untouched — elite momentum.")
        } else if longestStreak >= 4 {
            personality = ("Quiet-Day Strategist", "🧘", "Multi-day no-spend streaks kept impulse spending effortlessly low.")
        } else if cashbackEarned >= 15 || bestCardRate >= 2.0 {
            personality = ("Rewards Optimizer", "💳", "You make every swipe work harder with cashback and points stacking.")
        } else if expenses.count >= 20 {
            personality = ("Mindful Tracker", "📊", "Consistent daily logging keeps every single dollar visible and intentional.")
        } else {
            personality = ("Fresh Canvas", "🌱", "A clean, focused start with full room to steer your cash flow.")
        }

        return BudgetWrappedReport(
            period: period,
            transactionCount: filtered.count,
            totalIncome: income,
            totalSpent: spent,
            netSaved: netSaved,
            savingsRatePercent: savingsRate,
            topCategoryName: topCategoryName,
            topCategoryAmount: topCategoryAmount,
            topCategoryIcon: topCategoryIcon,
            topMerchantName: topMerchantName,
            topMerchantVisits: topMerchantVisits,
            topMerchantAmount: topMerchantAmount,
            longestNoSpendStreak: longestStreak,
            quietNoSpendDays: quietDays,
            bestCardName: bestCardName,
            bestCardRate: bestCardRate,
            estimatedCashback: cashbackEarned,
            passesTotalValue: passesSummary.combinedEstimatedValue,
            personalityTitle: personality.title,
            personalityEmoji: personality.emoji,
            personalityNote: personality.note
        )
    }
}

// MARK: - Insights Entry Banner

struct BudgetWrappedCard: View {
    @EnvironmentObject var store: AppDataStore
    @State private var showingWrapped = false

    var body: some View {
        Button {
            H2Haptic.cardPop()
            showingWrapped = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [store.activeAccent.primary, store.activeAccent.inkHighlight],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 52, height: 52)
                    Image(systemName: "sparkles.tv.fill")
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(store.l("BUDget Wrapped"))
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                            .foregroundStyle(H2Theme.primaryText)
                        Text("STORY")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(store.activeAccent.primary.opacity(0.28), in: Capsule())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    Text(store.l("Swipe your money story, no-spend streak & privacy-safe share card"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent, glow: 0.25)
        }
        .buttonStyle(.h2Press)
        .sheet(isPresented: $showingWrapped) {
            BudgetWrappedView()
                .h2Sheet(store)
        }
    }
}

// MARK: - Interactive Story Sheet & Share Card Renderer

struct BudgetWrappedView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared

    @State private var period: WrappedPeriod = .thisMonth
    @State private var slideIndex: Int = 0
    @State private var hideAmountsForSharing: Bool = false
    @State private var shareImageURL: URL? = nil

    private let slideCount = 5

    private var report: BudgetWrappedReport {
        BudgetWrappedEngine.generate(
            period: period,
            transactions: store.transactions,
            categories: store.categories,
            cards: store.cards,
            vaultItems: vault.visibleItems
        )
    }

    private func moneyOrMasked(_ value: Double) -> String {
        value.formattedCurrency(
            privacyHidden: store.isPrivacyMode || hideAmountsForSharing,
            localeIdentifier: store.activeLocaleIdentifier
        )
    }

    var body: some View {
        let currentReport = report
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [
                        Color.black,
                        store.activeAccent.deepTint.opacity(0.65),
                        Color.black
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                VStack(spacing: 14) {
                    // Story Progress Bars
                    HStack(spacing: 6) {
                        ForEach(0..<slideCount, id: \.self) { idx in
                            Capsule()
                                .fill(idx <= slideIndex ? store.activeAccent.inkHighlight : Color.white.opacity(0.22))
                                .frame(height: 4)
                                .animation(.snappy, value: slideIndex)
                        }
                    }
                    .padding(.horizontal)

                    // Period & Privacy Controls
                    HStack(spacing: 8) {
                        Picker(store.l("Period"), selection: $period) {
                            ForEach(WrappedPeriod.allCases) { p in
                                Text(store.l(p.rawValue)).tag(p)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: period) { _, _ in
                            H2Haptic.selection()
                            refreshShareImage(report: report)
                        }

                        Button {
                            H2Haptic.selection()
                            hideAmountsForSharing.toggle()
                            refreshShareImage(report: report)
                        } label: {
                            Image(systemName: hideAmountsForSharing ? "eye.slash.fill" : "eye.fill")
                                .font(.subheadline.bold())
                                .padding(8)
                                .background(hideAmountsForSharing ? Color.orange.opacity(0.26) : Color.white.opacity(0.14), in: Circle())
                                .foregroundStyle(hideAmountsForSharing ? .orange : .white)
                        }
                        .buttonStyle(.h2Press)
                        .accessibilityLabel(store.l("Privacy Mode (Hide Amounts)"))
                    }
                    .padding(.horizontal)

                    // Story Stage
                    TabView(selection: $slideIndex) {
                        storySlideOne(currentReport).tag(0)
                        storySlideTwo(currentReport).tag(1)
                        storySlideThree(currentReport).tag(2)
                        storySlideFour(currentReport).tag(3)
                        storySlideFive(currentReport).tag(4)
                    }
                    #if os(iOS)
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    #endif
                    .onChange(of: slideIndex) { _, _ in
                        H2Haptic.light(0.55)
                    }

                    // Bottom Navigation & Share CTA
                    HStack(spacing: 12) {
                        Button {
                            H2Haptic.tap()
                            withAnimation(.snappy) {
                                slideIndex = max(0, slideIndex - 1)
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.headline.bold())
                                .frame(width: 44, height: 44)
                                .background(Color.white.opacity(0.14), in: Circle())
                                .foregroundStyle(.white)
                        }
                        .disabled(slideIndex == 0)
                        .opacity(slideIndex == 0 ? 0.4 : 1)

                        if let shareImageURL {
                            ShareLink(item: shareImageURL, preview: SharePreview("BUDget Wrapped")) {
                                Label(store.l("Share Story Card"), systemImage: "square.and.arrow.up")
                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(store.activeAccent.primary, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.h2Press)
                        }

                        Button {
                            H2Haptic.tap()
                            withAnimation(.snappy) {
                                if slideIndex < slideCount - 1 {
                                    slideIndex += 1
                                } else {
                                    dismiss()
                                }
                            }
                        } label: {
                            Image(systemName: slideIndex < slideCount - 1 ? "chevron.right" : "checkmark")
                                .font(.headline.bold())
                                .frame(width: 44, height: 44)
                                .background(Color.white.opacity(0.14), in: Circle())
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 10)
                }
            }
            .navigationTitle(store.l("BUDget Wrapped"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Close")) { dismiss() }
                }
            }
            .onAppear {
                vault.loadOpenItems()
                refreshShareImage(report: report)
            }
        }
    }

    private func storySlideOne(_ r: BudgetWrappedReport) -> some View {
        storyFrame(eyebrow: store.l(r.period.rawValue).uppercased(), title: store.l("Your Cash Pulse"), tint: store.activeAccent.inkHighlight) {
            VStack(spacing: 14) {
                Text(r.personalityEmoji)
                    .font(.system(size: 64))
                Text(moneyOrMasked(r.netSaved))
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundStyle(r.netSaved >= 0 ? .green : H2Theme.overBudget)
                    .contentTransition(.numericText())
                Text(r.netSaved >= 0 ? store.l("Net Retained") : store.l("Net Outflow"))
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    wrappedMetricBox(label: store.l("Income"), value: moneyOrMasked(r.totalIncome), tint: .green)
                    wrappedMetricBox(label: store.l("Spent"), value: moneyOrMasked(r.totalSpent), tint: .orange)
                }
                Text(String(format: store.l("%ld logged entries • %.0f%% savings rate"), r.transactionCount, max(0, r.savingsRatePercent)))
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func storySlideTwo(_ r: BudgetWrappedReport) -> some View {
        storyFrame(eyebrow: store.l("TOP SPOTS"), title: store.l("Where Money Flowed"), tint: .orange) {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Image(systemName: r.topCategoryIcon)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.orange)
                    Text(store.l("Top Category"))
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(r.topCategoryName)
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(moneyOrMasked(r.topCategoryAmount))
                        .font(.title3.bold().monospacedDigit())
                        .foregroundStyle(.orange)
                }
                Divider().overlay(Color.white.opacity(0.15))
                VStack(spacing: 4) {
                    Text(store.l("Most Visited Merchant"))
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(r.topMerchantName)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text("\(r.topMerchantVisits)× • \(moneyOrMasked(r.topMerchantAmount))")
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
            }
        }
    }

    private func storySlideThree(_ r: BudgetWrappedReport) -> some View {
        storyFrame(eyebrow: store.l("QUIET DAYS"), title: store.l("No-Spend Discipline"), tint: .mint) {
            VStack(spacing: 16) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.mint)
                Text("\(r.longestNoSpendStreak) \(store.l(r.longestNoSpendStreak == 1 ? "Day" : "Days"))")
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .foregroundStyle(.mint)
                Text(store.l("Longest Zero-Spend Streak"))
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                Text(String(format: store.l("%ld total quiet days with zero expenses logged."), r.quietNoSpendDays))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func storySlideFour(_ r: BudgetWrappedReport) -> some View {
        storyFrame(eyebrow: store.l("REWARDS & PASSES"), title: store.l("Points & Wallet Power"), tint: .yellow) {
            VStack(spacing: 16) {
                Image(systemName: "creditcard.and.123")
                    .font(.system(size: 46))
                    .foregroundStyle(.yellow)
                VStack(spacing: 4) {
                    Text(store.l("MVP Wallet Card"))
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(r.bestCardName)
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    if r.bestCardRate > 0 {
                        Text(String(format: "%.1f%% rewards rate", r.bestCardRate))
                            .font(.caption.bold())
                            .foregroundStyle(.yellow)
                    }
                }
                HStack(spacing: 12) {
                    wrappedMetricBox(label: store.l("Cashback Earned"), value: moneyOrMasked(r.estimatedCashback), tint: .yellow)
                    wrappedMetricBox(label: store.l("Passes & Gift Value"), value: moneyOrMasked(r.passesTotalValue), tint: .green)
                }
            }
        }
    }

    private func storySlideFive(_ r: BudgetWrappedReport) -> some View {
        storyFrame(eyebrow: store.l("MONEY ARCHETYPE"), title: store.l(r.personalityTitle), tint: store.activeAccent.inkHighlight) {
            VStack(spacing: 14) {
                Text(r.personalityEmoji)
                    .font(.system(size: 68))
                Text(store.l(r.personalityNote))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                shareCardPreview(r)
                    .scaleEffect(0.92)
            }
        }
    }

    private func storyFrame<Content: View>(eyebrow: String, title: String, tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 16) {
            Text(eyebrow)
                .font(.system(size: 12, weight: .black, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Spacer(minLength: 4)
            content()
            Spacer(minLength: 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(tint.opacity(0.35), lineWidth: 1)
        )
        .padding(.horizontal)
    }

    private func wrappedMetricBox(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func shareCardPreview(_ r: BudgetWrappedReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("BUDget • \(store.l(r.period.rawValue))")
                    .font(.caption2.bold())
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Text("\(r.personalityEmoji) \(store.l(r.personalityTitle))")
                    .font(.caption2.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Saved"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(moneyOrMasked(r.netSaved))
                        .font(.headline.bold())
                        .foregroundStyle(.green)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Streak"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("\(r.longestNoSpendStreak)d")
                        .font(.headline.bold())
                        .foregroundStyle(.mint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Top Spot"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(r.topMerchantName)
                        .font(.headline.bold())
                        .lineLimit(1)
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.08, blue: 0.18), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(store.activeAccent.inkHighlight.opacity(0.4), lineWidth: 1)
        )
    }

    private func refreshShareImage(report r: BudgetWrappedReport) {
        let card = VStack(alignment: .leading, spacing: 14) {
            shareCardPreview(r)
            Text("H² Finance • Powered On-Device")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(20)
        .frame(width: 360)
        .background(Color.black)

        let renderer = ImageRenderer(content: card)
        #if os(iOS)
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { return }
        #elseif os(macOS)
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .png, properties: [:]) else { return }
        #else
        return
        #endif

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("BUDget-Wrapped-\(r.period.rawValue.replacingOccurrences(of: " ", with: "")).png")
        try? data.write(to: url, options: .atomic)
        shareImageURL = url
    }
}
