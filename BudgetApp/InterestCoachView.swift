import SwiftUI

/// Helps people pay on time so cards, loans & lines of credit cost no interest, or as little as possible.
struct InterestCoachView: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(NotificationAndSecurityService.cardRemindersKey) private var remindersAreOn = false
    @State private var remindersWereRefused = false
    @State private var showingAddDebt = false
    @State private var debtToEdit: DebtItem? = nil
    @State private var cardToEdit: WalletCard? = nil

    private var cards: [InterestCoach.CardPlan] { InterestCoach.cards(store.cards) }
    private var debts: [InterestCoach.DebtPlan] { InterestCoach.debts(store.debts) }
    private var clearedDebts: [DebtItem] { store.debts.filter { $0.totalBalance <= 0 } }
    private var year: Int { Calendar.current.component(.year, from: Date()) }

    var body: some View {
        VStack(spacing: 16) {
            summary
            if !cards.isEmpty { cardList }
            if !store.debts.isEmpty { debtList }
            if !store.debts.isEmpty || store.cards.contains(where: { $0.isCredit && $0.currentBalance > 0 }) {
                PayoffSimulatorCard()
            }
            rules
        }
        .task(id: store.cards.map { "\($0.id)\($0.dueDayOfMonth)\($0.nickname)" }) {
            if remindersAreOn { await scheduleReminders() }
        }
        .sheet(isPresented: $showingAddDebt) {
            AddEditDebtSheet()
                .h2Sheet(store)
        }
        .sheet(item: $debtToEdit) { debt in
            AddEditDebtSheet(debtToEdit: debt)
                .h2Sheet(store)
        }
        .sheet(item: $cardToEdit) { card in
            AddEditWalletCardSheet(cardToEdit: card)
                .h2Sheet(store)
        }
    }

    private var summary: some View {
        let atRisk = cards.reduce(0) { $0 + $1.costIfUnpaid } + debts.reduce(0) { $0 + $1.costPerMonth }
        let owed = cards.reduce(0) { $0 + max(0, $1.balance) }
        let cash = max(0, store.totalCardCashBalances)
        return HalalCard {
            Label(store.l("Interest-free coach"), systemImage: "shield.checkered").font(.system(.title3, design: .rounded, weight: .heavy))
            if let days = InterestCoach.interestFreeDays(store.transactions) {
                Text("\(days)").font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(.green)
                Text(store.l("days without a recorded interest charge")).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                LabeledAmount("Interest paid this year", InterestCoach.interest(.expense, in: store.transactions, year: year))
                LabeledAmount("Possible interest a month", atRisk)
            }
            if owed > 0 {
                Label(
                    cash >= owed ? store.l("Your debit card cash covers your credit cards.") : "\(store.l("To clear your credit cards you need another")) \(store.money(owed - cash))",
                    systemImage: cash >= owed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                )
                .font(.subheadline)
                .foregroundStyle(cash >= owed ? .green : .orange)
            }
            if cards.isEmpty && store.debts.isEmpty {
                Text(store.l("Add your credit cards in Wallet, and loans or lines of credit in Plan, to see what to pay first."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    showingAddDebt = true
                } label: {
                    Label(store.l("Add Loan or Line of Credit"), systemImage: "plus.circle.fill")
                        .font(.subheadline.bold())
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)
            }
        }
    }

    private var cardList: some View {
        HalalCard {
            Label(store.l("Credit cards"), systemImage: "creditcard.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            ForEach(cards) { card in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(card.name).font(.subheadline.bold())
                        Spacer()
                        if card.isClear {
                            Label(store.l("Paid off"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Pair(card.daysLeft == 0 ? "Due today" : "Days left", card.daysLeft == 0 ? "" : "\(card.daysLeft)")
                                .foregroundStyle(card.isUrgent ? .red : .secondary)
                        }
                        if let rawCard = store.cards.first(where: { $0.id == card.id }) {
                            Button {
                                cardToEdit = rawCard
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                    .padding(6)
                                    .background(store.activeAccent.primary.opacity(0.16))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l("Edit"))
                        }
                    }
                    if !card.isClear {
                        LabeledContent { Text(store.money(card.balance)) } label: {
                            Pair("Pay in full by", card.dueDate.formatted(.dateTime.month().day().locale(store.activeAppLocale)))
                        }
                        .bold()
                        LabeledContent(store.l("Interest in 30 days if you don't"), value: store.money(card.costIfUnpaid)).foregroundStyle(H2Theme.notice)
                    }
                }
                .font(.caption)
                if card.id != cards.last?.id { Divider() }
            }
            Toggle(store.l("Remind me 3 days before each due date"), isOn: $remindersAreOn)
                .font(.subheadline)
                .tint(store.activeAccent.primary)
                .onChange(of: remindersAreOn) { _, isOn in
                    Task {
                        if isOn { await scheduleReminders() } else { await NotificationAndSecurityService.clearCardReminders() }
                    }
                }
            if remindersWereRefused {
                Text(store.l("Turn on notifications for BUDget in the Settings app first.")).font(.caption).foregroundStyle(H2Theme.notice)
            }
            Text(store.l("Paying at least the statement balance by the due date usually means no interest on purchases. Paying the full balance shown here covers it."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var debtList: some View {
        HalalCard {
            HStack {
                Label(store.l("Loans and lines of credit"), systemImage: "building.columns.fill").font(.system(.title3, design: .rounded, weight: .heavy))
                Spacer()
                Button {
                    showingAddDebt = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.l("Add Loan or Line of Credit"))
            }
            ForEach(debts) { debt in
                let rawDebt = store.debts.first(where: { $0.id == debt.id })
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(debt.name).font(.subheadline.bold())
                            if let rawDebt {
                                Text(store.l(rawDebt.kind.rawValue))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(store.money(debt.balance)).font(.subheadline.bold())
                        if let rawDebt {
                            Button {
                                debtToEdit = rawDebt
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.caption.bold())
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                    .padding(6)
                                    .background(store.activeAccent.primary.opacity(0.16))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l("Edit"))
                        }
                    }
                    if debt.costPerMonth == 0 {
                        Label(store.l("Interest-free. Just keep your payments on time."), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        LabeledContent { Text(store.money(debt.costPerMonth)) } label: { Pair("Interest a month", "(\(debt.rate.formatted())%)") }
                            .foregroundStyle(H2Theme.notice)
                        if debt.id == debts.first?.id {
                            Label(store.l("Put extra money here first. It has the highest rate."), systemImage: "arrow.up.circle.fill")
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        if debt.isGrowing {
                            Text(store.l("Your payment doesn't cover the interest, so this debt is growing.")).foregroundStyle(.red)
                        }
                    }
                }
                .font(.caption)
                .contentShape(Rectangle())
                .onTapGesture {
                    if let rawDebt { debtToEdit = rawDebt }
                }
                if debt.id != debts.last?.id || !clearedDebts.isEmpty { Divider() }
            }
            ForEach(clearedDebts) { debt in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(debt.name).font(.subheadline.bold())
                        Text("\(store.l(debt.kind.rawValue))\(debt.creditLimit > 0 ? " • \(store.money(debt.availableCredit)) \(store.l("available"))" : "")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label(store.l("Paid off"), systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                    Button {
                        debtToEdit = debt
                    } label: {
                        Image(systemName: "pencil")
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .padding(6)
                            .background(store.activeAccent.primary.opacity(0.16))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(store.l("Edit"))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    debtToEdit = debt
                }
                if debt.id != clearedDebts.last?.id { Divider() }
            }
            Text(store.l("Loans and lines of credit usually charge interest every day, with no free period. Each early payment lowers the cost. Check for prepayment fees first."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var rules: some View {
        HalalCard {
            Label(store.l("Ways to avoid interest"), systemImage: "list.bullet.clipboard.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            ForEach([
                "Turn on automatic payment of the full statement balance, not the minimum.",
                "Treat your credit card like a debit card: only spend cash you already have.",
                "Never take cash out on a credit card. Interest starts that day.",
                "Build a small emergency fund so a surprise bill doesn't go on credit.",
                "Can't pay in full? Pay as much as you can now, stop using the card, and ask your bank about a lower rate or hardship plan.",
                "Need to borrow? Ask about a qard hasan (interest-free loan) from family, a mosque or a community fund.",
                "For a home or car, compare halal financing, such as murabaha or shared ownership, and have a scholar check the contract.",
            ], id: \.self) { Label(store.l($0), systemImage: "checkmark.circle") }
                .font(.subheadline)
        }
    }

    private func scheduleReminders() async {
        remindersWereRefused = await !NotificationAndSecurityService.scheduleCardReminders(
            for: store.cards.filter(\.isCredit), title: store.l("Pay your card in full"), body: store.l("is due in about 3 days. Pay the full balance to avoid interest.")
        )
        if remindersWereRefused { remindersAreOn = false }
    }
}

/// Finds interest received, so it can be given away & kept out of halal income.
struct HalalIncomeCard: View {
    @EnvironmentObject private var store: AppDataStore
    private var year: Int { Calendar.current.component(.year, from: Date()) }

    var body: some View {
        let received = InterestCoach.interest(.income, in: store.transactions, year: year)
        let left = max(0, received - (store.growth.interestGivenAway[year] ?? 0))
        HalalCard {
            Label(store.l("Halal income check"), systemImage: "checkmark.seal.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            if left > 0 {
                LabeledContent(store.l("Interest you received this year"), value: store.money(received))
                LabeledContent(store.l("Still to give away"), value: store.money(left)).bold().foregroundStyle(H2Theme.notice)
                Button(store.l("I gave it to charity")) { store.growth.interestGivenAway[year] = received }
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)
            } else {
                Label(store.l(received > 0 ? "You've given away this year's interest." : "No interest income found this year."), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            Text(store.l("Looks for the word \"interest\" in your income. Many scholars advise giving interest away without counting it as charity or zakat."))
                .font(.caption)
                .foregroundStyle(.secondary)
            DisclosureGroup(store.l("Keeping income and savings halal")) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach([
                        "Earn from honest work, trade, rent or profit sharing, and avoid interest, gambling and harmful products.",
                        "Ask your bank for a no-interest account, or use a profit-sharing account checked by scholars.",
                        "Regular savings accounts, GICs, CDs and bonds pay interest. Sukuk and halal funds are common alternatives.",
                        "Set money aside for saving and charity on payday, before you spend.",
                    ], id: \.self) { Label(store.l($0), systemImage: "checkmark.circle") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .bold()
            .tint(store.activeAccent.inkHighlight)
        }
        .font(.subheadline)
    }
}
