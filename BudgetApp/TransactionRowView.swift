import SwiftUI

struct TransactionRowView: View {
    @EnvironmentObject var store: AppDataStore
    let transaction: AppTransaction

    var category: BudgetCategory? {
        store.category(for: transaction.categoryId)
    }

    var linkedCard: WalletCard? {
        store.card(for: transaction.cardId)
    }

    /// Extra details stay behind a long press, so the list is easy to read.
    private var details: [String] {
        var list = [transaction.locationName, transaction.notes, transaction.statementDescriptor, transaction.merchantCategoryCode, transaction.institutionName].compactMap { $0 }.filter { !$0.isEmpty }
        if let balance = transaction.runningAccountBalance { list.append("\(store.l("Balance")): \(store.money(balance))") }
        return list
    }

    private var caption: String {
        let card = linkedCard.map { "••\($0.last4)" } ?? H2L10n.t(transaction.paymentMethod.rawValue)
        return [category?.name, card].compactMap { $0 }.joined(separator: " · ")
    }

    private var amount: String {
        store.isPrivacyMode ? "••••" : (transaction.type == .income ? "+" : "") + store.money(transaction.amount)
    }

    var body: some View {
        let colour = category?.color ?? store.activeAccent.primary
        HStack(spacing: 14) {
            Image(systemName: category?.iconName ?? (transaction.type == .income ? "arrow.down.left" : "cart.fill"))
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(colour, in: .circle)
                .overlay(alignment: .bottomTrailing) {
                    if transaction.isRecurring || transaction.splitId != nil {
                        Image(systemName: transaction.splitId != nil ? "person.2.fill" : "repeat")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(H2Theme.obsidianBlack)
                            .frame(width: 22, height: 22)
                            .background(H2Theme.primaryText, in: .circle)
                            .offset(x: 4, y: 4)
                    }
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.title)
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(H2Theme.primaryText)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(caption).lineLimit(1)
                    if transaction.clearingStatus?.localizedCaseInsensitiveContains("Pending") == true {
                        Text(store.l("Pending")).foregroundStyle(H2Theme.pop(BuddyPlace.money.tint))
                    }
                }
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(amount)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(transaction.type == .income ? Color.green : H2Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 7)
        .contentShape(.rect)
        .contextMenu {
            Text(transaction.date.formatted(date: .complete, time: .shortened))
            ForEach(details, id: \.self) { Text($0) }
        }
        .accessibilityElement(children: .combine)
    }
}
