import SwiftUI

struct WalletAndBudgetsHubView: View {
    @EnvironmentObject var store: AppDataStore
    @State private var selectedSection = 0 // 0 = Cards, 1 = Passes & Points, 2 = Budgets

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                VStack(spacing: 0) {
                    PillPicker(
                        selection: $selectedSection,
                        options: [
                            (0, store.l("Cards")),
                            (1, store.l("Passes & Points")),
                            (2, store.l("Budgets"))
                        ]
                    )
                    .padding(.vertical, 8)

                    if selectedSection == 0 {
                        WalletCardsView(onOpenPasses: {
                            withAnimation(.snappy) { selectedSection = 1 }
                        })
                    } else if selectedSection == 1 {
                        PassesAndPointsWalletView()
                    } else {
                        CategoriesBudgetView(embeddedInNavigationStack: true)
                    }
                }
            }
            .navigationTitle(store.l(selectedSection == 0 ? "Wallet" : (selectedSection == 1 ? "Passes & Points" : "Budgets")))
            .h2InlineNavigationTitle()
            .onChange(of: store.requestedWalletSection, initial: true) { _, next in
                guard let next else { return }
                selectedSection = min(max(next, 0), 2)
                store.requestedWalletSection = nil
            }
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    H2LogoSettingsButton(size: 30)
                }
                ToolbarItem(placement: .topBarLeading) { AskBuddyButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    HealthCardQuickTrigger {
                        Image(systemName: "cross.case.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(Color(red: 0.96, green: 0.34, blue: 0.38))
                    }
                    .accessibilityLabel(store.l("Health Card"))
                }
                #else
                ToolbarItem(placement: .navigation) {
                    H2LogoSettingsButton(size: 28)
                }
                ToolbarItem(placement: .navigation) { AskBuddyButton() }
                ToolbarItem(placement: .automatic) {
                    HealthCardQuickTrigger {
                        Image(systemName: "cross.case.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(Color(red: 0.96, green: 0.34, blue: 0.38))
                    }
                    .accessibilityLabel(store.l("Health Card"))
                }
                #endif
            }
        }
    }
}

struct CategoriesBudgetView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    var embeddedInNavigationStack: Bool = false

    @State private var showingAddCategorySheet = false
    @State private var showingRolloverSheet = false
    @State private var categoryToEdit: BudgetCategory? = nil

    var body: some View {
        Group {
            if embeddedInNavigationStack {
                mainListContent
            } else {
                NavigationStack {
                    ZStack {
                        H2Theme.obsidianBackdrop(accent: store.activeAccent)
                        mainListContent
                    }
                    .navigationTitle("Categories & Budgets")
                    .h2InlineNavigationTitle()
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Button {
                    H2Haptic.tap()
                    showingRolloverSheet = true
                } label: {
                    Image(systemName: "arrow.trianglehead.2.counterclockwise.rotate.90")
                        .font(.subheadline)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .help(store.l("Envelope Rollover Rules"))

                Button {
                    H2Haptic.cardPop()
                    showingAddCategorySheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
            }
        }
        .sheet(isPresented: $showingAddCategorySheet) {
            AddCategorySheet()
                .h2Sheet(store)
        }
        .sheet(isPresented: $showingRolloverSheet) {
            EnvelopeRolloverSheet()
                .h2Sheet(store)
        }
        .sheet(item: $categoryToEdit) { cat in
            AddCategorySheet(categoryToEdit: cat)
                .h2Sheet(store)
        }
    }

    private var mainListContent: some View {
        List {
            if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                Section {
                    BuddyBudCompactBanner()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Total Monthly Budgets")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                            Text(store.totalBudgetLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                .font(.system(size: 28, weight: .heavy, design: .rounded))
                                .contentTransition(.numericText())
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                                .foregroundStyle(H2Theme.primaryText)
                        }
                        Spacer(minLength: 8)

                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Spent So Far")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                            Text(store.totalExpense.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .contentTransition(.numericText())
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .foregroundStyle(store.overallBudgetProgress >= 1.0 ? H2Theme.overBudget : H2Theme.primaryText)
                        }
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(H2Theme.trackFill)
                                .frame(height: 10)

                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: store.overallBudgetProgress >= 1.0
                                            ? [.orange, H2Theme.overBudget]
                                            : [store.activeAccent.inkHighlight, store.activeAccent.primary],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(0, min(geo.size.width * CGFloat(store.overallBudgetProgress), geo.size.width)), height: 10)
                                .animation(reducesMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8), value: store.overallBudgetProgress)
                        }
                    }
                    .frame(height: 10)

                    HStack {
                        let remaining = max(0, store.totalBudgetLimit - store.totalExpense)
                        Text(store.totalExpense > store.totalBudgetLimit ? "Exceeded overall monthly budget" : "\(remaining.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) remaining across categories")
                            .font(.system(size: 14, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(store.totalExpense > store.totalBudgetLimit ? H2Theme.overBudget : Color.secondary)
                        Spacer(minLength: 8)
                        Text(String(format: "%.0f%%", store.overallBudgetProgress * 100))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(store.overallBudgetProgress >= 1.0 ? H2Theme.overBudget : store.activeAccent.inkHighlight)
                    }

                    let essentialLimit = store.categories.filter { $0.isEssential }.reduce(0) { $0 + $1.budgetLimit }
                    let discretionaryLimit = max(0, store.totalBudgetLimit - essentialLimit)
                    if store.totalBudgetLimit > 0 {
                        HStack(spacing: 12) {
                            Label("Needs: \(essentialLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))", systemImage: "shield.lefthalf.filled")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(store.activeAccent.inkHighlight)
                            Spacer(minLength: 8)
                            Label("Lifestyle: \(discretionaryLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))", systemImage: "sparkles")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(.pink)
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowBackground(H2Theme.obsidianSurface)

            Section(header: Text("CATEGORIES (\(store.categories.count))").font(.system(.caption, design: .rounded, weight: .bold)).foregroundStyle(store.activeAccent.inkHighlight)) {
                if store.categories.isEmpty {
                    VStack(spacing: 12) {
                        Text("No Categories Found")
                            .font(.headline)
                            .foregroundStyle(H2Theme.primaryText)
                        Text("Create custom categories or load starter categories to track limits.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)

                        Button("Load Starter Categories") {
                            H2Haptic.success()
                            store.resetToFresh()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .listRowBackground(H2Theme.obsidianSurface)
                } else {
                    ForEach(store.categories) { cat in
                        CategoryBudgetCard(category: cat)
                            .listRowBackground(H2Theme.obsidianSurface)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                H2Haptic.tap()
                                categoryToEdit = cat
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    H2Haptic.warning()
                                    store.deleteCategory(id: cat.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }

                                Button {
                                    H2Haptic.tap()
                                    categoryToEdit = cat
                                } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                                .tint(store.activeAccent.primary)
                            }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .contentMargins(.bottom, 76, for: .scrollContent)
        #endif
        .h2HideScrollBackground()
        .h2ReadableWidth(860)
    }
}

struct CategoryBudgetCard: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let category: BudgetCategory

    var spent: Double {
        store.spentForCategory(id: category.id)
    }

    /// A category that only collects income has no budget, so it shows what came in.
    var received: Double {
        category.budgetLimit == 0 && spent == 0 ? store.receivedForCategory(id: category.id) : 0
    }

    var progress: Double {
        guard category.budgetLimit > 0 else { return 0 }
        return min(spent / category.budgetLimit, 1.0)
    }

    var isOverBudget: Bool {
        spent > category.budgetLimit
    }

    var statusColor: Color {
        let ratio = category.budgetLimit > 0 ? (spent / category.budgetLimit) : 0
        if ratio >= 1.0 { return H2Theme.overBudget }
        if ratio >= 0.8 { return .orange }
        return category.color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(category.color.opacity(0.22))
                        .frame(width: 42, height: 42)

                    Image(systemName: category.iconName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(category.color)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(category.name)
                            .font(.system(.body, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                        if category.isEssential {
                            Text("NEED")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(store.activeAccent.inkHighlight)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(store.activeAccent.primary.opacity(0.2))
                                .clipShape(Capsule())
                        }
                    }

                    Text("Limit: \(category.budgetLimit.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    if received > 0 {
                        Text("+" + received.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                            .font(.system(.callout, design: .rounded, weight: .bold))
                            .foregroundStyle(.green)
                    } else {
                    Text(spent.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                        .font(.system(.callout, design: .rounded, weight: .bold))
                        .foregroundStyle(isOverBudget ? H2Theme.overBudget : H2Theme.primaryText)

                    Text(String(format: "%.0f%%", category.budgetLimit > 0 ? (spent / category.budgetLimit) * 100 : 0))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(statusColor)
                    }
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(H2Theme.trackFill)
                        .frame(height: 7)

                    RoundedRectangle(cornerRadius: 6)
                        .fill(statusColor)
                        .frame(width: geo.size.width * CGFloat(progress), height: 7)
                        .animation(reducesMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8), value: progress)
                }
            }
            .frame(height: 7)

            HStack {
                if isOverBudget {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 13))
                        Text("Over budget by \((spent - category.budgetLimit).formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(H2Theme.overBudget)
                } else {
                    let remaining = category.budgetLimit - spent
                    Text("\(remaining.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier)) remaining")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "pencil")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary.opacity(0.6))
            }
        }
        .padding(.vertical, 6)
    }
}

struct AddCategorySheet: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: AppDataStore

    var categoryToEdit: BudgetCategory? = nil

    @State private var name: String = ""
    @State private var limit: Double = 300.0
    @State private var selectedColorHex: String = "7C3AED"
    @State private var selectedIcon: String = "cart.fill"
    @State private var isEssential: Bool = false

    private let colors = [
        "7C3AED", // Royal Purple
        "A855F7", // Amethyst
        "C084FC", // Orchid
        "10B981", // Emerald
        "F59E0B", // Amber
        "EF4444", // Red
        "EC4899", // Pink
        "6366F1", // Indigo
        "06B6D4", // Cyan
        "94A3B8"  // Slate
    ]

    private let icons = [
        "cart.fill", "house.fill", "car.fill", "bag.fill",
        "gamecontroller.fill", "heart.fill", "fork.knife", "cup.and.saucer.fill",
        "airplane", "gift.fill", "tv.fill", "book.fill",
        "cross.case.fill", "wrench.and.screwdriver.fill", "pawprint.fill", "dollarsign.circle.fill"
    ]

    init(categoryToEdit: BudgetCategory? = nil) {
        self.categoryToEdit = categoryToEdit
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    Section(header: Text("LIVE PREVIEW").font(.system(.caption, design: .rounded, weight: .bold))) {
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color(hex: selectedColorHex) ?? store.activeAccent.primary)
                                    .frame(width: 52, height: 52)
                                    .shadow(color: (Color(hex: selectedColorHex) ?? store.activeAccent.primary).opacity(0.45), radius: 8, x: 0, y: 3)

                                Image(systemName: selectedIcon)
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundStyle(.white)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(name.isEmpty ? "Category Name" : name)
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(name.isEmpty ? Color.secondary : H2Theme.primaryText)

                                Text("Monthly Budget: \(limit.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))")
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(header: Text("CATEGORY DETAILS").font(.system(.caption, design: .rounded, weight: .bold))) {
                        TextField("Category Name (e.g. Groceries)", text: $name)
                            .font(.system(.body, design: .rounded))

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Monthly Budget Limit:")
                                    .font(.system(.subheadline, design: .rounded))
                                Spacer()
                                Text(limit.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier))
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }

                            Slider(value: $limit, in: 25...3000, step: 25) {
                                Text("Limit")
                            }
                            .tint(store.activeAccent.primary)
                            .onChange(of: limit) { _, _ in
                                H2Haptic.selection()
                            }
                        }
                        .padding(.vertical, 4)

                        Toggle(isOn: $isEssential) {
                            Label("Essential Need (Rent, Food, Debt)", systemImage: "shield.lefthalf.filled")
                                .font(.system(.subheadline, design: .rounded))
                        }
                        .tint(store.activeAccent.primary)
                        .onChange(of: isEssential) { _, _ in
                            H2Haptic.selection()
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(header: Text("CHOOSE ICON").font(.system(.caption, design: .rounded, weight: .bold))) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 14) {
                            ForEach(icons, id: \.self) { icon in
                                ZStack {
                                    Circle()
                                        .fill(selectedIcon == icon ? store.activeAccent.primary.opacity(0.28) : H2Theme.obsidianElevated)
                                        .frame(width: 44, height: 44)
                                        .overlay(
                                            Circle().stroke(store.activeAccent.inkHighlight, lineWidth: selectedIcon == icon ? 2 : 0)
                                        )

                                    Image(systemName: icon)
                                        .font(.system(size: 18))
                                        .foregroundStyle(selectedIcon == icon ? store.activeAccent.inkHighlight : H2Theme.primaryText)
                                }
                                .onTapGesture {
                                    H2Haptic.selection()
                                    selectedIcon = icon
                                }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section(header: Text("CHOOSE COLOR").font(.system(.caption, design: .rounded, weight: .bold))) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 14) {
                            ForEach(colors, id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex) ?? store.activeAccent.primary)
                                    .frame(width: 38, height: 38)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white, lineWidth: selectedColorHex == hex ? 3 : 0)
                                            .padding(-3)
                                    )
                                    .onTapGesture {
                                        H2Haptic.selection()
                                        selectedColorHex = hex
                                    }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
            }
            .navigationTitle(categoryToEdit == nil ? "New Category" : "Edit Category")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        H2Haptic.tap()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(categoryToEdit == nil ? "Add" : "Save") {
                        save()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let cat = categoryToEdit {
                    name = cat.name
                    limit = cat.budgetLimit
                    selectedColorHex = cat.colorHex
                    selectedIcon = cat.iconName
                    isEssential = cat.isEssential
                }
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return }

        if let cat = categoryToEdit {
            var updated = cat
            updated.name = trimmedName
            updated.budgetLimit = limit
            updated.colorHex = selectedColorHex
            updated.iconName = selectedIcon
            updated.isEssential = isEssential
            store.updateCategory(updated)
        } else {
            store.addCategory(name: trimmedName, limit: limit, colorHex: selectedColorHex, icon: selectedIcon, isEssential: isEssential)
        }

        H2Haptic.success()
        dismiss()
    }
}
