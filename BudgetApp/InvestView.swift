import Charts
import SwiftUI

/// Registered accounts, gold, halal funds & the calculators that go with them.
struct InvestView: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(Faith.islamic.key) private var islamic = false
    @State private var editingAccount: InvestmentAccount?
    @State private var editingGold: GoldHolding?
    @State private var goldPrice = ""

    private var year: Int { Calendar.current.component(.year, from: Date()) }
    private var currencyCode: String { store.activeProfile?.currency.code ?? "CAD" }

    var body: some View {
        VStack(spacing: 16) {
            total
            accounts
            gold
            GrowthExampleCard()
            if islamic {
                HalalFundsCard()
                StockScreenCard()
                ZakatCard()
                GivingCard()
                PurificationCard()
            }
            Text(store.l("General information, not financial, tax or religious advice. Prices can fall. Ask a qualified adviser or scholar about your situation."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 24)
        }
        .sheet(item: $editingAccount) { AccountEditor(account: $0, year: year, currencyCode: currencyCode).h2Sheet(store) }
        .sheet(item: $editingGold) { GoldEditor(holding: $0).h2Sheet(store) }
        .onAppear(perform: showSavedGoldPrice)
        // The saved price can change elsewhere: a new currency, a restored backup or another profile.
        .onChange(of: store.growth.goldPricePerGram) { _, price in
            if let text = GoldPriceField.textToShow(typed: goldPrice, saved: price) { goldPrice = text }
        }
    }

    private func showSavedGoldPrice() {
        goldPrice = GoldPriceField.text(for: store.growth.goldPricePerGram)
    }

    private var total: some View {
        HalalCard {
            Text(store.l("Total invested"))
                .font(.caption.bold())
                .foregroundStyle(store.activeAccent.highlight)
            Text(store.money(store.growth.total))
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(H2Theme.primaryText)
            HStack {
                LabeledAmount("Accounts", store.growth.accountsTotal)
                LabeledAmount("Gold", store.growth.goldValue)
            }
            Text(store.l("Saved on this device and in your backups. It doesn't sync to the web or Android."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Accounts

    private var accounts: some View {
        HalalCard {
            CardHeader("Investment accounts", systemImage: "building.columns.fill") {
                editingAccount = InvestmentAccount(kind: InvestmentAccountKind.available(currencyCode: currencyCode)[0], name: "", contributionYear: year)
            }
            if store.growth.accounts.isEmpty {
                Text(store.l(currencyCode == "USD" ? "Add your 401(k), IRA or Roth IRA to track how much room you have left." : "Add your TFSA, FHSA or RRSP to track how much room you have left."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(store.growth.accounts) { account in
                Button { editingAccount = account } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.name.isEmpty ? store.l(account.kind.title) : account.name).font(.subheadline.bold())
                            if !account.name.isEmpty { Text(store.l(account.kind.title)).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Text(store.money(account.balance)).font(.subheadline.bold())
                        Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(H2Theme.primaryText)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            let limits = ContributionLimits.status(store.growth.accounts, year: year, currencyCode: currencyCode)
            if !limits.isEmpty {
                Divider()
                Pair("Contribution room", year.formatted(.number.grouping(.never))).font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(limits) { status in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(status.group.title)
                            Spacer()
                            if status.over > 0 {
                                Pair("Over by", store.money(status.over)).foregroundStyle(.red)
                            } else {
                                Pair("Left", store.money(status.left)).foregroundStyle(.green)
                            }
                        }
                        .font(.caption.bold())
                        ProgressView(value: status.progress).tint(status.over > 0 ? .red : .green)
                    }
                }
                Text(store.l("Uses the general yearly limit unless you enter your own. Check your exact room with the CRA or IRS before adding money."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Gold

    private var gold: some View {
        HalalCard {
            CardHeader("Gold", systemImage: "circle.hexagongrid.fill") { editingGold = GoldHolding(name: "", grams: 0) }
            AmountRow("Price of 1 gram of 24K gold", text: $goldPrice)
                .onChange(of: goldPrice) { _, text in
                    if let price = GoldPriceField.priceToSave(typed: text, saved: store.growth.goldPricePerGram) {
                        store.growth.goldPricePerGram = price
                    }
                }
            ForEach(store.growth.gold) { holding in
                Button { editingGold = holding } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(holding.name.isEmpty ? store.l("Gold") : holding.name).font(.subheadline.bold())
                            Text("\(holding.grams.plainNumber) \(store.l("g")) • \(store.karat(holding.karat))").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(store.money(holding.pureGrams * store.growth.goldPricePerGram)).font(.subheadline.bold())
                        Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(H2Theme.primaryText)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            DisclosureGroup(store.l("Buying gold the halal way")) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach([
                        "Pay the full price right away. Don't buy with instalments, borrowed money or a credit card balance you'll carry.",
                        "Take the gold the same day, or get proof that specific gold is set aside in your name.",
                        "Avoid gold futures, margin trading and accounts that only track the price.",
                        "When swapping gold for gold, the pure weight must match.",
                        "Compare the dealer's price with the market price, and ask about storage and selling fees.",
                        "Gold can lose value and pays no income, so many people keep it as only part of their savings.",
                    ], id: \.self) { Label(store.l($0), systemImage: "checkmark.circle") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.subheadline.bold())
            .tint(store.activeAccent.highlight)
        }
    }
}

// MARK: - Cards

struct HalalFundsCard: View {
    @EnvironmentObject private var store: AppDataStore

    private let funds: [(ticker: String, name: String, about: String)] = [
        ("SPUS", "SP Funds S&P 500 Sharia", "S&P 500 companies that pass a Sharia screen. US-listed."),
        ("HLAL", "Wahed FTSE USA Shariah", "Large and mid-size US companies that pass a Sharia screen. US-listed."),
        ("WSHR", "Wealthsimple Shariah World Equity", "Screened companies from many countries. Canadian-listed."),
        ("SPSK", "SP Funds Dow Jones Global Sukuk", "Sukuk, which pay a share of income from real assets instead of bond interest. US-listed."),
    ]

    var body: some View {
        HalalCard {
            Label(store.l("Halal funds to look into"), systemImage: "leaf.fill").font(.headline)
            Text(store.l("The regular S&P 500 includes banks, alcohol and companies with a lot of debt. A Sharia version leaves those out."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ForEach(funds, id: \.ticker) { fund in
                HStack(alignment: .top, spacing: 12) {
                    Text(fund.ticker).font(.caption.bold()).foregroundStyle(store.activeAccent.highlight).frame(width: 48, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fund.name).font(.subheadline.bold())
                        Text(store.l(fund.about)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Text(store.l("Examples, not recommendations. Before buying, check the fund's current Sharia certificate, fees and holdings."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct StockScreenCard: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var marketValue = ""
    @State private var debt = ""
    @State private var deposits = ""
    @State private var revenue = ""
    @State private var impure = ""

    var body: some View {
        HalalCard {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.l("First, the main business must be halal: no banking, insurance, alcohol, pork, gambling, tobacco, weapons or adult content. Then enter these from the company's yearly report, all in the same unit."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    AmountRow("Market value", text: $marketValue)
                    AmountRow("Debt with interest", text: $debt)
                    AmountRow("Cash earning interest", text: $deposits)
                    AmountRow("Total revenue", text: $revenue)
                    AmountRow("Non-halal income", text: $impure)
                    if let result = HalalMath.screen(marketValue: value(marketValue), debt: value(debt), interestDeposits: value(deposits),
                                                     revenue: value(revenue), impureIncome: value(impure)) {
                        line("Debt under 30%", result.debtPercent, result.debtPasses)
                        line("Interest-earning cash under 30%", result.interestDepositsPercent, result.depositsPass)
                        line("Non-halal income under 5%", result.impureIncomePercent, result.incomePasses)
                        Label(store.l(result.passes ? "Passes the number checks" : "Doesn't pass"), systemImage: result.passes ? "checkmark.seal.fill" : "xmark.seal.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(result.passes ? .green : .red)
                    }
                    Text(store.l("Uses the AAOIFI limits. Other scholars and funds use slightly different ones."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 8)
            } label: {
                Label(store.l("Check if a stock is halal"), systemImage: "magnifyingglass").font(.headline).foregroundStyle(H2Theme.primaryText)
            }
        }
    }

    private func value(_ text: String) -> Double { HalalMath.amount(text) ?? 0 }

    private func line(_ title: String, _ percent: Double, _ passes: Bool) -> some View {
        HStack {
            Image(systemName: passes ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(passes ? .green : .red)
            Text(store.l(title))
            Spacer()
            Text("\(percent.formatted(.number.precision(.fractionLength(1))))%")
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
        .accessibilityValue(store.l(passes ? "Pass" : "Fail"))
    }
}

private struct GrowthExampleCard: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var monthly = "100"
    @State private var years = 10
    @State private var growth = 5.0

    var body: some View {
        let result = HalalMath.projection(start: store.growth.accountsTotal, monthly: HalalMath.amount(monthly) ?? 0, years: years, yearlyGrowthPercent: growth)
        HalalCard {
            Label(store.l("What regular investing could do"), systemImage: "chart.line.uptrend.xyaxis").font(.headline)
            AmountRow("Added every month", text: $monthly)
            Stepper(value: $years, in: 1...40) { Pair("Years", "\(years)") }
            Stepper(value: $growth, in: -5...10, step: 1) { Pair("Growth per year", "\(growth.formatted())%") }
            HStack {
                LabeledAmount("You put in", result.paidIn)
                LabeledAmount("Could become", result.total)
            }
            Text(store.l("An example that starts from your accounts. Real returns go up and down, and you could get back less than you put in."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }
}

struct ZakatCard: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var includesInvestments = true
    @State private var otherAssets = ""
    @State private var debtsDue = ""

    var body: some View {
        let assets = max(0, store.totalCardCashBalances) + store.totalSavingsAccumulated + store.growth.goldValue
            + (includesInvestments ? store.growth.accountsTotal : 0) + (HalalMath.amount(otherAssets) ?? 0)
        HalalCard {
            Label(store.l("Zakat estimate"), systemImage: "heart.circle.fill").font(.headline)
            LabeledContent(store.l("Cash on debit cards"), value: store.money(max(0, store.totalCardCashBalances)))
            LabeledContent(store.l("Savings Goals"), value: store.money(store.totalSavingsAccumulated))
            LabeledContent(store.l("Gold"), value: store.money(store.growth.goldValue))
            Toggle(isOn: $includesInvestments) {
                LabeledContent(store.l("Investment accounts"), value: store.money(store.growth.accountsTotal))
            }
            AmountRow("Other zakatable money", text: $otherAssets)
            AmountRow("Debts due now", text: $debtsDue)
            Divider()
            if let zakat = HalalMath.zakat(assets: assets, debtsDueNow: HalalMath.amount(debtsDue) ?? 0, goldPricePerGram: store.growth.goldPricePerGram) {
                LabeledContent(store.l("Nisab (85 g of gold)"), value: store.money(zakat.nisab))
                LabeledContent(store.l(zakat.isDue ? "Zakat (2.5%)" : "Below nisab, so nothing is due"), value: store.money(zakat.due))
                    .bold()
            } else {
                Text(store.l("Enter today's gold price above to work out nisab.")).foregroundStyle(.orange)
            }
            Text(store.l("Zakat is due once you've held at least nisab for a lunar year. Scholars differ on retirement accounts, jewellery and silver nisab."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }
}

struct PurificationCard: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var dividends = ""
    @State private var percent = ""

    var body: some View {
        HalalCard {
            Label(store.l("Purify dividends"), systemImage: "drop.fill").font(.headline)
            AmountRow("Dividends you received", text: $dividends)
            AmountRow("Non-halal share (%)", text: $percent)
            LabeledContent(store.l("Give to charity"), value: store.money(HalalMath.purification(dividends: HalalMath.amount(dividends) ?? 0, impurePercent: HalalMath.amount(percent) ?? 0)))
                .bold()
            Text(store.l("Halal funds publish their non-halal share. Give that part away without counting it as zakat."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }
}

// MARK: - Editors

private struct AccountEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var account: InvestmentAccount
    let year: Int
    let currencyCode: String
    @State private var balance = ""
    @State private var contributed = ""
    @State private var ownLimit = ""

    private var exists: Bool { store.growth.accounts.contains { $0.id == account.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(store.l("Type"), selection: $account.kind) {
                        ForEach(kinds) { Text(store.l($0.title)).tag($0) }
                    }
                    TextField(store.l("Name (optional)"), text: $account.name)
                } footer: {
                    Text(store.l(account.kind.explanation))
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    AmountRow("Balance now", text: $balance)
                    if account.kind.limitGroup != nil {
                        AmountRow("Added this year", text: $contributed)
                        AmountRow("Your own limit (optional)", text: $ownLimit)
                    }
                } footer: {
                    if account.kind.limitGroup != nil {
                        Text(store.l("Your room can differ because of unused room, income, age or work. Enter your own limit if you know it."))
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete account"), role: .destructive) {
                        store.growth.accounts.removeAll { $0.id == account.id }
                        dismiss()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Investment account", canSave: true) {
                account.name = account.name.trimmingCharacters(in: .whitespaces)
                account.balance = HalalMath.amount(balance) ?? 0
                account.contributed = HalalMath.amount(contributed) ?? 0
                account.contributionYear = year
                account.ownLimit = HalalMath.amount(ownLimit)
                if let index = store.growth.accounts.firstIndex(where: { $0.id == account.id }) {
                    store.growth.accounts[index] = account
                } else {
                    store.growth.accounts.append(account)
                }
                dismiss()
            }
        }
        .onAppear {
            guard exists else { return }
            balance = account.balance.plainNumber
            contributed = account.contributed(in: year).plainNumber
            ownLimit = account.ownLimit?.plainNumber ?? ""
        }
    }

    private var kinds: [InvestmentAccountKind] {
        let available = InvestmentAccountKind.available(currencyCode: currencyCode)
        return available.contains(account.kind) ? available : available + [account.kind]
    }
}

private struct GoldEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var holding: GoldHolding
    @State private var weight = ""
    @State private var isOunces = false

    private var exists: Bool { store.growth.gold.contains { $0.id == holding.id } }
    private var grams: Double { (HalalMath.amount(weight) ?? 0) * (isOunces ? GoldHolding.gramsPerTroyOunce : 1) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Name, such as 10 g bar"), text: $holding.name)
                    AmountRow("Weight", text: $weight)
                    Picker(store.l("Unit"), selection: $isOunces) {
                        Text(store.l("Grams")).tag(false)
                        Text(store.l("Troy ounces")).tag(true)
                    }
                    Picker(store.l("Purity"), selection: $holding.karat) {
                        ForEach(GoldHolding.karats, id: \.self) { Text(store.karat($0)).tag($0) }
                    }
                } footer: {
                    Text(store.l("Count only gold you own outright. The value leaves out dealer fees."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete gold"), role: .destructive) {
                        store.growth.gold.removeAll { $0.id == holding.id }
                        dismiss()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Gold", canSave: grams > 0) {
                holding.name = holding.name.trimmingCharacters(in: .whitespaces)
                holding.grams = grams
                if let index = store.growth.gold.firstIndex(where: { $0.id == holding.id }) {
                    store.growth.gold[index] = holding
                } else {
                    store.growth.gold.append(holding)
                }
                dismiss()
            }
        }
        .onAppear { if holding.grams > 0 { weight = holding.grams.plainNumber } }
    }
}

// MARK: - Shared pieces

struct HalalCard<Content: View>: View {
    @EnvironmentObject private var store: AppDataStore
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .foregroundStyle(H2Theme.primaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
            .padding(.horizontal)
    }
}

struct CardHeader: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    let systemImage: String
    let add: () -> Void

    init(_ title: String, systemImage: String, add: @escaping () -> Void) {
        (self.title, self.systemImage, self.add) = (title, systemImage, add)
    }

    var body: some View {
        HStack {
            Label(store.l(title), systemImage: systemImage).font(.headline)
            Spacer()
            Button(action: add) { Label(store.l("Add"), systemImage: "plus.circle.fill").font(.subheadline.bold()) }
                .buttonStyle(.plain)
                .foregroundStyle(store.activeAccent.highlight)
                .accessibilityLabel("\(store.l("Add")) \(store.l(title))")
        }
    }
}

struct AmountRow: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    @Binding var text: String

    init(_ title: String, text: Binding<String>) { (self.title, _text) = (title, text) }

    var body: some View {
        HStack {
            Text(store.l(title))
            Spacer()
            TextField("0", text: $text)
                .h2DecimalKeyboard()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 130)
                .accessibilityLabel(store.l(title))
        }
        .font(.subheadline)
    }
}

/// A label & its value side by side. Joining them in one string puts them in the wrong order in Arabic.
struct Pair: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    let value: String

    init(_ title: String, _ value: String) { (self.title, self.value) = (title, value) }

    var body: some View {
        HStack(spacing: 6) { Text(store.l(title)); Text(value) }.accessibilityElement(children: .combine)
    }
}

struct LabeledAmount: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    let amount: Double

    init(_ title: String, _ amount: Double) { (self.title, self.amount) = (title, amount) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(store.l(title)).font(.caption).foregroundStyle(.secondary)
            Text(store.money(amount)).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension InvestmentAccountKind.LimitGroup {
    var title: String {
        switch self {
        case .tfsa: "TFSA"
        case .fhsa: "FHSA"
        case .rrsp: "RRSP"
        case .k401: "401(k)"
        case .ira: "IRA"
        }
    }
}

extension AppDataStore {
    /// "24K" in English, "عيار 24" in Arabic.
    func karat(_ value: Int) -> String { String(format: l("%ldK"), value) }

    func money(_ amount: Double) -> String { amount.formattedCurrency(privacyHidden: isPrivacyMode, localeIdentifier: activeLocaleIdentifier) }
}

extension Double {
    /// For filling a text field: "12.5", never "12,5" or "12.50".
    var plainNumber: String {
        let text = String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), self)
        return text.replacing(/\.?0+$/, with: "")
    }
}

/// Keeps the gold price field and the saved price in step, without one overwriting the other.
enum GoldPriceField {
    static func text(for price: Double) -> String { price > 0 ? price.plainNumber : "" }

    /// The price to save after typing, or `nil` when the saved price already reads this way.
    /// Showing a converted price rounds it, and that alone mustn't change what's saved.
    static func priceToSave(typed: String, saved: Double) -> Double? {
        let price = HalalMath.amount(typed) ?? 0
        return price == saved || typed == text(for: saved) ? nil : price
    }

    /// The text to show once the saved price changed elsewhere, or `nil` to keep what was typed,
    /// such as Arabic digits for the same amount.
    static func textToShow(typed: String, saved: Double) -> String? {
        (HalalMath.amount(typed) ?? 0) == saved || typed == text(for: saved) ? nil : text(for: saved)
    }
}

extension View {
    func h2Sheet(_ store: AppDataStore) -> some View {
        environmentObject(store)
            .preferredColorScheme(store.preferredColorScheme)
            .environment(\.locale, store.activeAppLocale)
            .environment(\.layoutDirection, store.activeLayoutDirection)
    }

    func h2Editor(_ store: AppDataStore, title: String, canSave: Bool, save: @escaping () -> Void) -> some View {
        modifier(EditorChrome(store: store, title: title, canSave: canSave, save: save))
    }
}

private struct EditorChrome: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let store: AppDataStore
    let title: String
    let canSave: Bool
    let save: () -> Void

    func body(content: Content) -> some View {
        content
            .h2HideScrollBackground()
            .background { H2Theme.obsidianBackdrop(accent: store.activeAccent) }
            .navigationTitle(store.l(title))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(store.l("Save"), action: save).disabled(!canSave) }
            }
    }
}
