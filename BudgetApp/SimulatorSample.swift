import Foundation

#if DEBUG && targetEnvironment(simulator)
/// Made-up numbers, so every page has something on it in the simulator. Never part of the real app.
enum SimulatorSample {
    @MainActor static func fill(_ store: AppDataStore) {
        guard store.profiles.isEmpty, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        UserDefaults.standard.set(AppIconChoice.black.rawValue, forKey: AppIconChoice.key)
        _ = store.createFreshAccount(displayName: "Sam", username: "sam", email: "", password: "", role: .personal, avatarEmoji: "🌱", currency: .cad, themeAccent: .plainBlack, includeStarterCategories: false)
        let categories = [
            BudgetCategory(name: "Rent", budgetLimit: 1_100, colorHex: "3F7BF0", iconName: "house.fill"),
            BudgetCategory(name: "Groceries", budgetLimit: 600, colorHex: "1FA558", iconName: "cart.fill"),
            BudgetCategory(name: "Eating out", budgetLimit: 80, colorHex: "EE7324", iconName: "fork.knife"),
            BudgetCategory(name: "Transport", budgetLimit: 260, colorHex: "16A394", iconName: "car.fill"),
            BudgetCategory(name: "Fun", budgetLimit: 200, colorHex: "A061F5", iconName: "gamecontroller.fill")
        ]
        store.categories = categories
        store.cards = [
            WalletCard(nickname: "Everyday", issuer: "Bank", network: .visa, last4: "4821", isCredit: false, creditLimit: 0, currentBalance: 1_466.95, colorStartHex: "4338CA", colorEndHex: "312E81"),
            WalletCard(nickname: "Travel Visa", issuer: "Bank", network: .visa, last4: "1111", isCredit: true, creditLimit: 1_000, currentBalance: 120, colorStartHex: "0F766E", colorEndHex: "134E4A"),
            WalletCard(nickname: "Savings", issuer: "Bank", network: .visa, last4: "7702", isCredit: false, creditLimit: 0, currentBalance: 2_300, colorStartHex: "BE185D", colorEndHex: "831843")
        ]
        let day = 86_400.0, now = Date()
        let spent: [(String, Double, Int, Double)] = [("Coffee", 6.40, 2, 0), ("Lunch", 24.50, 2, 1), ("Gas", 48, 3, 1), ("Groceries", 122.55, 1, 2), ("Movie night", 28, 4, 2), ("Bus", 3.30, 3, 4), ("Books", 52, 4, 5), ("Dinner", 61, 2, 8), ("Groceries", 84.20, 1, 12), ("Train", 34, 3, 16), ("Rent", 1_100, 0, 26)]
        store.transactions = spent.map { AppTransaction(title: $0.0, amount: $0.1, type: .expense, categoryId: categories[$0.2].id, date: now.addingTimeInterval(-$0.3 * day)) }
            + [AppTransaction(title: "Paycheque", amount: 2_840, type: .income, categoryId: categories[0].id, date: now.addingTimeInterval(-10 * day))]
        let today = Calendar.current.component(.day, from: now)
        store.monthlyBills = [MonthlyBill(name: "Phone", amount: 45, dayOfMonth: min(28, today + 1)), MonthlyBill(name: "Music", amount: 11.99, dayOfMonth: 3), MonthlyBill(name: "Internet", amount: 60, dayOfMonth: 14)]
        store.incomeSources = [IncomeSource(name: "Work", amount: 2_840)]
        store.debts = [DebtItem(name: "Student loan", monthlyPayment: 120, totalBalance: 4_200, interestRateAPR: 5)]
        store.savingsGoals = [SavingsGoal(name: "Trip", targetAmount: 1_500, currentAmount: 900)]
    }
}
#endif
