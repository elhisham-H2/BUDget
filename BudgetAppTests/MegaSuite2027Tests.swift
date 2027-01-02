import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct MegaSuite2027Tests {
    private func makeDate(year: Int, month: Int, day: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func payoffSimulatorAvalancheSavesInterestAndExtraSpeedsPayoff() {
        let highAPR = DebtPayoffAccount(id: UUID(), name: "Store Card", balance: 3000, aprPercent: 24.99, minimumPayment: 90)
        let lowAPRSmall = DebtPayoffAccount(id: UUID(), name: "Line of Credit", balance: 800, aprPercent: 6.99, minimumPayment: 35)

        let result = PayoffSimulatorEngine.simulate(
            accounts: [highAPR, lowAPRSmall],
            extraMonthlyPayment: 120,
            referenceDate: makeDate(year: 2027, month: 1, day: 1)
        )

        #expect(result.avalanche.totalInterestPaid <= result.snowball.totalInterestPaid + 0.01)
        #expect(result.monthsSavedByExtra > 0)
        #expect(result.avalanche.monthsToPayoff < result.baselineMonths)
        #expect(result.avalanche.points.first?.remainingTotalDebt == 3800)
        #expect((result.avalanche.points.last?.remainingTotalDebt ?? 999) < 0.02)
    }

    @Test func billAnomalyDetectorFlagsSignificantSpikeAndBuildsScript() {
        let catId = UUID()
        let older = AppTransaction(
            title: "Rogers Fiber",
            amount: 70.00,
            type: .expense,
            categoryId: catId,
            date: makeDate(year: 2027, month: 1, day: 15)
        )
        let newer = AppTransaction(
            title: "Rogers Fiber",
            amount: 94.50,
            type: .expense,
            categoryId: catId,
            date: makeDate(year: 2027, month: 2, day: 15)
        )
        let steady = AppTransaction(
            title: "Spotify",
            amount: 11.99,
            type: .expense,
            categoryId: catId,
            date: makeDate(year: 2027, month: 2, day: 10)
        )

        let alerts = BillAnomalyDetector.detect(transactions: [older, newer, steady], bills: [], thresholdPercent: 10)
        #expect(alerts.count == 1)
        let alert = alerts[0]
        #expect(alert.merchantKey == "rogers fiber")
        #expect(abs(alert.percentIncrease - 35.0) < 0.1)
        #expect(abs(alert.annualizedExtraCost - 294.0) < 0.1)
        #expect(alert.negotiationScript.contains("Rogers Fiber"))
    }

    @Test func paycheckAllocatorBalancesAllTemplatesToPaycheckTotal() {
        for template in PaycheckAllocationTemplate.allCases {
            let breakdown = PaycheckAllocatorEngine.allocate(
                paycheckAmount: 3200,
                upcomingBillsTotal: 1100,
                template: template
            )
            let totalAllocated = breakdown.billsReserved
                + breakdown.charityOrZakat
                + breakdown.savingsGoalContribution
                + breakdown.debtExtraPaydown
                + breakdown.guiltFreeSpending

            #expect(abs(totalAllocated - 3200.0) < 0.02, "Mismatch for \(template.rawValue)")
            #expect(breakdown.billsReserved == 1100.0)
            if template == .halalZakatEmergency {
                #expect(abs(breakdown.charityOrZakat - 80.0) < 0.01) // 2.5% of 3200
            }
            if template == .debtCrusher {
                #expect(breakdown.debtExtraPaydown > 900)
            }
        }
    }

    @Test func receiptItemizerExtractsItemsAndIgnoresTotals() {
        let ocr = """
        FRESH MARKET GROCERY
        Organic Apples $6.49 A
        Oat Milk 4.99
        Coffee Beans 14.50
        Subtotal 25.98
        HST 3.38
        Total 29.36
        Visa 29.36
        """

        let items = ReceiptItemizer.parseLineItems(from: ocr)
        #expect(items.count == 3)
        #expect(items.map(\.name) == ["Organic Apples", "Oat Milk", "Coffee Beans"])
        let sum = items.reduce(0.0) { $0 + $1.price }
        #expect(abs(sum - 25.98) < 0.01)
    }

    @Test func envelopeRolloverEnginePersistsModesAndComputesSurplus() {
        let suiteName = "MegaSuite2027.Rollover.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let groceries = BudgetCategory(name: "Groceries", budgetLimit: 500, colorHex: "10B981", iconName: "cart.fill", isEssential: true)
        let dining = BudgetCategory(name: "Dining", budgetLimit: 200, colorHex: "F59E0B", iconName: "fork.knife", isEssential: false)

        EnvelopeRolloverEngine.setMode(.rollover, for: groceries.id, defaults: defaults)
        EnvelopeRolloverEngine.setMode(.sweepToGoal, for: dining.id, defaults: defaults)

        #expect(EnvelopeRolloverEngine.mode(for: groceries.id, defaults: defaults) == .rollover)
        #expect(EnvelopeRolloverEngine.mode(for: dining.id, defaults: defaults) == .sweepToGoal)

        let previews = EnvelopeRolloverEngine.preview(
            categories: [groceries, dining],
            spentProvider: { id in
                id == groceries.id ? 340 : 250 // Dining overspent -> 0 surplus
            },
            targetGoalName: "Hajj Fund",
            defaults: defaults
        )

        #expect(previews.count == 2)
        let g = previews.first { $0.id == groceries.id }!
        let d = previews.first { $0.id == dining.id }!
        #expect(abs(g.surplus - 160.0) < 0.01)
        #expect(g.mode == .rollover)
        #expect(d.surplus == 0)
        #expect(d.targetGoalName == "Hajj Fund")
    }

    @Test func impulseVaultCooldownLifecycleAndGoalSweep() {
        let suiteName = "MegaSuite2027.Vault.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let vault = ImpulseVaultStore(defaults: defaults, storageKey: "test_impulse_v1")
        let frozen = vault.freezeItem(
            title: "Noise-Canceling Headphones",
            price: 249.0,
            merchant: "Apple Store",
            cooldownHours: 48,
            scheduleNotification: false
        )
        #expect(frozen != nil)
        #expect(vault.activeCoolingItems.count == 1)

        if let item = frozen {
            #expect(!item.isReady(at: item.createdAt.addingTimeInterval(3600)))
            #expect(item.isReady(at: item.unlockAt.addingTimeInterval(5)))
            vault.markSkippedAndSave(itemId: item.id, targetGoal: nil, store: nil)
        }

        #expect(vault.activeCoolingItems.isEmpty)
        #expect(vault.skippedItems.count == 1)
        #expect(abs(vault.totalSavedBySkipping - 249.0) < 0.01)
    }

    @Test func backupDiffSummaryAndAccountantTaxZipPackaging() {
        let cat = BudgetCategory(name: "Office & Work", budgetLimit: 400, colorHex: "3B82F6", iconName: "briefcase.fill", isEssential: false)
        let tx1 = AppTransaction(title: "Client Lunch & Workspace", amount: 85.0, type: .expense, categoryId: cat.id, date: makeDate(year: 2027, month: 5, day: 12))
        let tx2 = AppTransaction(title: "Cinema Night", amount: 22.0, type: .expense, categoryId: cat.id, date: makeDate(year: 2027, month: 5, day: 14))
        let txOld = AppTransaction(title: "Old Expense", amount: 10.0, type: .expense, categoryId: cat.id, date: makeDate(year: 2026, month: 12, day: 1))

        let archive = BudgetBackupArchive(
            accountName: "Test Household",
            categories: [cat],
            transactions: [tx1, tx2, txOld],
            monthlyBills: [
                MonthlyBill(name: "Fiber", amount: 80, dayOfMonth: 1, group: "Utilities"),
                MonthlyBill(name: "Water", amount: 45, dayOfMonth: 10, group: "Utilities")
            ],
            incomeSources: [],
            debts: [],
            savingsGoals: []
        )

        let diff = BackupDiffSummary.compare(
            archive: archive,
            currentTx: [tx1],
            currentBills: [MonthlyBill(name: "Fiber", amount: 80, dayOfMonth: 1, group: "Utilities")],
            currentCategories: [cat],
            currentCards: [],
            currentGoals: [],
            currentDebts: []
        )
        #expect(diff.txDelta == 2)
        #expect(diff.billsDelta == 1)
        #expect(diff.categoriesDelta == 0)

        let ledgerCSV = AccountantTaxExportService.buildYearLedgerCSV(
            transactions: [tx1, tx2, txOld],
            categories: [cat],
            year: 2027
        )
        #expect(ledgerCSV.contains("Client Lunch & Workspace"))
        #expect(ledgerCSV.contains("Cinema Night"))
        #expect(!ledgerCSV.contains("Old Expense"))

        let dedCSV = AccountantTaxExportService.buildWorkDeductionsCSV(
            transactions: [tx1, tx2, txOld],
            categories: [cat],
            year: 2027
        )
        #expect(dedCSV.contains("Client Lunch & Workspace"))

        // Verify IEEE 802.3 CRC-32 standard vector + PKZIP STORE container framing
        let crc = AccountantTaxExportService.crc32(Data("123456789".utf8))
        #expect(crc == 0xCBF43926)

        let zip = AccountantTaxExportService.makeZipData(files: [
            ("Ledger-2027.csv", Data(ledgerCSV.utf8)),
            ("Work-Deductions-2027.csv", Data(dedCSV.utf8))
        ])
        #expect(zip.count > 64)
        // Local file header magic PK\x03\x04
        #expect([zip[0], zip[1], zip[2], zip[3]] == [0x50, 0x4B, 0x03, 0x04])
        // End of central directory magic PK\x05\x06 at trailer
        let eocdStart = zip.count - 22
        #expect([zip[eocdStart], zip[eocdStart + 1], zip[eocdStart + 2], zip[eocdStart + 3]] == [0x50, 0x4B, 0x05, 0x06])
    }

    @Test func spotlightSearchFindsNew2027Commands() {
        let queriesAndIds: [(String, String)] = [
            ("payoff", "payoff"),
            ("receipt", "receipt-split"),
            ("rollover", "rollover"),
            ("freeze", "impulse-vault"),
            ("tax", "tax-export")
        ]

        for (query, expectedId) in queriesAndIds {
            let results = SpotlightSearchEngine.search(
                query: query,
                tools: PowerTool.allCases,
                transactions: [],
                bills: [],
                debts: [],
                goals: [],
                cards: [],
                vaultItems: [],
                subscriptions: [],
                plannerEntries: [],
                notes: []
            )
            #expect(results.contains(where: { $0.commandId == expectedId }), "Missing command \(expectedId) for query '\(query)'")
        }
    }
}
