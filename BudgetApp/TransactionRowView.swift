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
                        .foregroundStyle(H2Theme.primaryText)
                        .lineLimit(1)

                    if transaction.isRecurring {
                        Image(systemName: "repeat")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(store.activeAccent.inkHighlight)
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

                    if transaction.sourceChannel == .bankFeed || transaction.sourceChannel == .statementImport {
                        HStack(spacing: 3) {
                            Image(systemName: "building.columns.fill")
                                .font(.system(size: 8, weight: .bold))
                            Text(transaction.institutionName ?? transaction.sourceChannel.shortBadge)
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.cyan)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.cyan.opacity(0.15))
                        .clipShape(Capsule())
                    } else if transaction.sourceChannel == .applePay {
                        HStack(spacing: 2) {
                            Image(systemName: "applelogo")
                                .font(.system(size: 8, weight: .bold))
                            Text("Pay")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(store.activeAccent.primary.opacity(0.2))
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

                    if let status = transaction.clearingStatus, !status.isEmpty {
                        Text(H2L10n.t(status))
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(status.localizedCaseInsensitiveContains("Pending") ? .orange : .green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background((status.localizedCaseInsensitiveContains("Pending") ? Color.orange : Color.green).opacity(0.15))
                            .clipShape(Capsule())
                    }

                    if let loc = transaction.locationName, !loc.isEmpty {
                        Label(loc, systemImage: "location.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .lineLimit(1)
                    }
                }

                if let descriptor = transaction.statementDescriptor, !descriptor.isEmpty {
                    Text(descriptor)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let mcc = transaction.merchantCategoryCode, !mcc.isEmpty {
                    HStack(spacing: 6) {
                        Text(mcc)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary.opacity(0.9))
                            .lineLimit(1)
                        if let bal = transaction.runningAccountBalance {
                            Text("Bal: \(bal.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.cyan.opacity(0.9))
                        }
                    }
                } else if let notes = transaction.notes, !notes.isEmpty {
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
                    .foregroundStyle(transaction.type == .income ? Color.green : H2Theme.primaryText)

                HStack(spacing: 4) {
                    Image(systemName: transaction.paymentMethod.iconName)
                        .font(.system(size: 9))
                    if let card = linkedCard {
                        Text("••\(card.last4)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    } else {
                        Text(H2L10n.t(transaction.paymentMethod.rawValue))
                            .font(.system(size: 10, weight: .medium))
                    }
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
