import Combine
import Foundation
import SwiftUI

/// The market price of gold in every currency, from the same free service as the exchange rates.
/// Only asks for a public price list. Nothing about the person is sent.
@MainActor
final class GoldMarket: ObservableObject {
    static let shared = GoldMarket()

    struct Prices: Codable, Equatable, Sendable {
        var date: String
        /// The price of one troy ounce of pure gold, by currency code.
        var ounce: [String: Double]
        func gram(_ code: String) -> Double? { ounce[code].map { $0 / GoldHolding.gramsPerTroyOunce } }
    }

    @Published private(set) var today: Prices?
    @Published private(set) var monthAgo: Prices?
    @Published private(set) var yearAgo: Prices?
    @Published private(set) var isLoading = false
    private static let key = "h2_gold_prices_v1"
    private var checked: Date?

    init() {
        let saved = (UserDefaults.standard.data(forKey: Self.key)).flatMap { try? JSONDecoder().decode([Prices?].self, from: $0) } ?? []
        if saved.count == 3 { (today, monthAgo, yearAgo) = (saved[0], saved[1], saved[2]) }
    }

    /// The list changes once a day, so once an hour is plenty.
    func refresh(now: Date = Date()) async {
        guard !isLoading, checked.map({ now.timeIntervalSince($0) > 3_600 }) ?? true else { return }
        isLoading = true
        defer { isLoading = false }
        guard let latest = await Self.fetch("latest") else { return }
        checked = now
        if latest.date != today?.date || monthAgo == nil || yearAgo == nil {
            async let month = Self.fetch(Self.day(-30, from: now))
            async let year = Self.fetch(Self.day(-365, from: now))
            (monthAgo, yearAgo) = (await month ?? monthAgo, await year ?? yearAgo)
        }
        today = latest
        UserDefaults.standard.set(try? JSONEncoder().encode([today, monthAgo, yearAgo]), forKey: Self.key)
    }

    /// How much the price moved, in percent.
    static func change(from old: Double?, to new: Double?) -> Double? {
        guard let old, let new, old > 0 else { return nil }
        return (new / old - 1) * 100
    }

    private nonisolated static func day(_ days: Int, from now: Date) -> String {
        now.addingTimeInterval(Double(days) * 86_400).formatted(.iso8601.year().month().day())
    }

    private nonisolated static func fetch(_ version: String) async -> Prices? {
        guard let url = URL(string: "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@\(version)/v1/currencies/xau.min.json") else { return nil }
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return decode(data)
    }

    nonisolated static func decode(_ data: Data) -> Prices? {
        struct Reply: Decodable { let date: String; let xau: [String: Double] }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return nil }
        let ounce = Dictionary(reply.xau.filter { $0.value > 0 && $0.key.count == 3 }.map { ($0.key.uppercased(), $0.value) }, uniquingKeysWith: { first, _ in first })
        return ounce["USD"] == nil ? nil : Prices(date: reply.date, ounce: ounce)
    }
}

/// Today's price, what an amount buys, & the gold someone owns.
struct GoldCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var market = GoldMarket.shared
    @AppStorage("h2_gold_currency_v1") private var pickedCode = ""
    @State private var amount = ""
    @State private var karat = 24
    @State private var ownPrice = ""
    let edit: (GoldHolding) -> Void

    private var home: String { store.activeProfile?.currency.code ?? "CAD" }
    private var code: String { pickedCode.isEmpty ? home : pickedCode }
    /// Someone's own price only makes sense in their own currency.
    private var gram: Double? {
        if store.growth.usesOwnGoldPrice == true, code == home { return store.growth.goldPricePerGram }
        return market.today?.gram(code)
    }

    var body: some View {
        HalalCard {
            CardHeader("Gold", systemImage: "circle.hexagongrid.fill") { edit(GoldHolding(name: "", grams: 0)) }
            price
            if let gram, gram > 0 { calculator(gram) }
            holdings
            DisclosureGroup(store.l("Use my own price")) {
                Toggle(store.l("Set the price myself"), isOn: Binding(get: { store.growth.usesOwnGoldPrice ?? false }, set: { on in
                    store.growth.usesOwnGoldPrice = on ? true : nil
                    if !on { applyMarketPrice() }
                }))
                if store.growth.usesOwnGoldPrice == true {
                    AmountRow("Price of 1 gram of 24K gold", text: $ownPrice)
                        .onChange(of: ownPrice) { _, text in
                            if let price = GoldPriceField.priceToSave(typed: text, saved: store.growth.goldPricePerGram) { store.growth.goldPricePerGram = price }
                        }
                }
            }
            .font(.subheadline)
        }
        .task {
            ownPrice = GoldPriceField.text(for: store.growth.goldPricePerGram)
            await market.refresh()
            applyMarketPrice()
        }
        .onChange(of: home) { applyMarketPrice() }
        // The saved price can change elsewhere: a new currency, a restored backup or another profile.
        .onChange(of: store.growth.goldPricePerGram) { _, price in
            if let text = GoldPriceField.textToShow(typed: ownPrice, saved: price) { ownPrice = text }
        }
    }

    private func applyMarketPrice() {
        guard store.growth.usesOwnGoldPrice != true, let gram = market.today?.gram(home), abs(gram - store.growth.goldPricePerGram) > 0.0001 else { return }
        store.growth.goldPricePerGram = gram
    }

    private func money(_ value: Double) -> String { value.formatted(.currency(code: code).locale(store.activeAppLocale)) }

    @ViewBuilder private var price: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(gram.map(money) ?? "—").font(.system(size: 30, weight: .heavy, design: .rounded))
                Text(store.l("for 1 gram of pure gold")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Picker(store.l("Currency"), selection: Binding(get: { code }, set: { pickedCode = $0 == home ? "" : $0 })) {
                ForEach(([home] + ["CAD", "USD", "EUR", "GBP", "AED", "SAR", "OMR", "KWD", "INR", "PKR"]).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
        }
        if let today = market.today {
            HStack(spacing: 14) {
                change("30 days", market.monthAgo)
                change("1 year", market.yearAgo)
                Spacer()
            }
            Text("\(store.l("Market price from")) \(today.date)").font(.caption).foregroundStyle(.secondary)
        } else {
            Text(store.l(market.isLoading ? "Getting today's price…" : "Connect to the internet to see today's price.")).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func change(_ title: String, _ old: GoldMarket.Prices?) -> some View {
        if let percent = GoldMarket.change(from: old?.gram(code), to: market.today?.gram(code)) {
            Label("\(store.l(title)) \(percent.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always())))%", systemImage: percent < 0 ? "arrow.down.right" : "arrow.up.right")
                .font(.caption.bold())
                .foregroundStyle(percent < 0 ? .red : .green)
        }
    }

    @ViewBuilder private func calculator(_ gram: Double) -> some View {
        let value = HalalMath.amount(amount) ?? 0
        let pure = gram * Double(karat) / 24
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("How much would it buy?")).font(.subheadline.bold())
            HStack {
                ForEach([50, 100, 500, 1_000], id: \.self) { step in
                    Button(step.formatted()) { amount = "\(step)" }.buttonStyle(.bordered).font(.subheadline)
                }
            }
            AmountRow("\(code)", text: $amount)
            Picker(store.l("Purity"), selection: $karat) { ForEach(GoldHolding.karats, id: \.self) { Text(store.karat($0)).tag($0) } }.font(.subheadline)
            if value > 0 {
                HStack {
                    Text("≈ \((value / pure).formatted(.number.precision(.fractionLength(2)).locale(store.activeAppLocale))) g")
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                    Spacer()
                    Text(store.karat(karat)).foregroundStyle(.secondary)
                }
                if code == home, store.totalBudgetLimit > 0 {
                    let left = store.affordabilityCheck(amount: value)
                    Label(store.l(left.canAffordSafely ? "Fits in what's left of your budget" : "More than what's left of your budget"), systemImage: left.canAffordSafely ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(left.canAffordSafely ? .green : .orange)
                }
                Text(store.l("Shops charge more than the market price, and small bars and jewellery cost the most extra. Compare a few first.")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.yellow.opacity(0.1), in: .rect(cornerRadius: 14))
    }

    @ViewBuilder private var holdings: some View {
        ForEach(store.growth.gold) { holding in
            let worth = holding.pureGrams * store.growth.goldPricePerGram
            Button { edit(holding) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(holding.name.isEmpty ? store.l("Gold") : holding.name).font(.subheadline.bold())
                        Text("\(holding.grams.plainNumber) \(store.l("g")) • \(store.karat(holding.karat))").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(store.money(worth)).font(.subheadline.bold())
                        if let paid = holding.paid, paid > 0, store.growth.goldPricePerGram > 0 {
                            Text("\(worth < paid ? "−" : "+")\(store.money(abs(worth - paid)))").font(.caption.bold()).foregroundStyle(worth < paid ? .red : .green)
                        }
                    }
                    Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary)
                }
                .foregroundStyle(H2Theme.primaryText)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
