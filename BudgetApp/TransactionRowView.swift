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

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                (category?.color ?? store.activeAccent.primary).opacity(0.85),
                                category?.color ?? store.activeAccent.deepTint
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                    .shadow(color: (category?.color ?? store.activeAccent.primary).opacity(0.32), radius: 6, x: 0, y: 3)

                Image(systemName: category?.iconName ?? (transaction.type == .income ? "arrow.down.left" : "cart.fill"))
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(transaction.title)
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if transaction.isRecurring {
                        Image(systemName: "repeat")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(store.activeAccent.highlight)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(store.activeAccent.primary.opacity(0.22))
                            .clipShape(Capsule())
                    }

                    if transaction.splitId != nil {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.pink)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.pink.opacity(0.18))
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 6) {
                    if let cat = category {
                        Text(cat.name)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(cat.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(cat.color.opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }

                    Text(transaction.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    if let loc = transaction.locationName, !loc.isEmpty {
                        Label(loc, systemImage: "location.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(store.activeAccent.highlight)
                            .lineLimit(1)
                    }
                }

                if let notes = transaction.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .italic()
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                let prefix = transaction.type == .income ? "+" : "-"
                let formatted = transaction.amount.formattedCurrency(
                    privacyHidden: store.isPrivacyMode,
                    localeIdentifier: store.activeLocaleIdentifier
                )
                Text(store.isPrivacyMode ? "••••" : "\(prefix)\(formatted)")
                    .font(.system(.callout, design: .rounded, weight: .bold))
                    .foregroundStyle(transaction.type == .income ? Color.green : Color.white)

                HStack(spacing: 4) {
                    Image(systemName: transaction.paymentMethod.iconName)
                        .font(.system(size: 9))
                    if let card = linkedCard {
                        Text("••\(card.last4)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    } else {
                        Text(transaction.paymentMethod.rawValue)
                            .font(.system(size: 10, weight: .medium))
                    }
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
