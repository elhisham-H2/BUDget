import CryptoKit
import Foundation

/// Paying a bill or a debt is money spent, so it adds one purchase. Undoing it takes that purchase away.
/// Every version of the app builds the same purchase ID, so two devices can't add it twice. See `shared/SPEC.md`, section 5.3.
enum BillPayment {
    /// Matches no category, so the app shows the purchase without one.
    static let none = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    static func purchaseID(for id: UUID, cycleStartDay: Int, now: Date = Date(), timeZone: TimeZone = .current) -> UUID {
        let cycle = CloudBudget.Cycle(containing: CloudBudget.Day(now, in: timeZone), startDay: min(max(cycleStartDay, 1), 28))
        return purchaseID(for: id, cycleStart: cycle.start)
    }

    static func purchaseID(for id: UUID, cycleStart: CloudBudget.Day) -> UUID {
        let space = UUID(uuidString: "6F1D3C52-8A57-4C0E-9B1E-2D7F4A90C3B8")!.uuid
        var data = withUnsafeBytes(of: space) { Data($0) }
        data.append(Data("paid:\(CloudMigration.cloudID(id)):\(cycleStart.description)".utf8))
        var b = Array(Insecure.SHA1.hash(data: data).prefix(16))
        b[6] = (b[6] & 0x0f) | 0x50
        b[8] = (b[8] & 0x3f) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    /// The first category whose name fits, in the order the words are listed.
    static func category(_ group: String, in categories: [BudgetCategory]) -> UUID {
        let words = switch group.lowercased() {
        case "shelter": ["shelter", "housing", "السكن"]
        case "utility": ["utilit", "bills", "housing", "الفواتير"]
        case "subscription": ["subscription", "bills", "الفواتير"]
        case "debt": ["debt", "الديون"]
        default: ["bills", "الفواتير"]
        }
        for word in words {
            if let match = categories.first(where: { $0.name.localizedCaseInsensitiveContains(word) }) { return match.id }
        }
        return none
    }

    static func purchase(for bill: MonthlyBill, id: UUID, categories: [BudgetCategory]) -> AppTransaction {
        AppTransaction(
            id: id, title: bill.name, amount: bill.amount, type: .expense, categoryId: category(bill.group, in: categories),
            notes: bill.reimbursement > 0 ? "Reimbursement due: \(bill.reimbursement.formattedCurrency)" : "Monthly Bill",
            isRecurring: true, paymentMethod: .card
        )
    }

    /// Never more than what's still owed.
    static func purchase(for debt: DebtItem, id: UUID, categories: [BudgetCategory]) -> AppTransaction {
        AppTransaction(
            id: id, title: debt.name, amount: min(debt.monthlyPayment, max(0, debt.totalBalance)), type: .expense,
            categoryId: category("debt", in: categories), notes: "Monthly debt payment", isRecurring: true, paymentMethod: .eTransfer
        )
    }
}
