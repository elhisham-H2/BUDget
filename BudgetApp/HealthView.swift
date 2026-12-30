import Charts
import PhotosUI
import SwiftUI

struct HealthView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var measurements = MeasurementStore.shared
    @State private var isChoosing = false
    @State private var isErasing = false
    @State private var showingUnits = false

    var body: some View {
        ToolPage(title: "Health") {
            if let problem = vault.problem {
                HalalCard {
                    Label(store.l(problem), systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(H2Theme.notice)
                }
            }
            if !vault.isOpen {
                locked
            } else if vault.data.parts.isEmpty || isChoosing {
                HealthPartsCard { isChoosing = false }
            } else {
                ForEach(HealthPart.allCases.filter(vault.data.parts.contains)) { part in
                    switch part {
                    case .food:
                        FoodCard()
                        HydrationCard()
                        MealPrepCard()
                    case .gym:
                        GymCard()
                    case .body:
                        BodySection()
                        if !vault.data.parts.contains(.food) {
                            HydrationCard()
                        }
                    case .medicine:
                        MedicineCard()
                    case .cycle:
                        CycleCard()
                    }
                }
                HalalCard {
                    Button { isChoosing = true } label: { Label(store.l("Choose what to track"), systemImage: "slider.horizontal.3") }
                    BringDataButton()
                    Button(role: .destructive) { isErasing = true } label: { Label(store.l("Erase my health details"), systemImage: "trash") }
                    Text(store.l("This is for keeping track only. It isn't medical advice. Ask a doctor or pharmacist about your health."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    H2Haptic.tap()
                    showingUnits = true
                } label: {
                    Image(systemName: "ruler")
                }
                .accessibilityLabel(store.l("Measurement units"))
            }
        }
        .sheet(isPresented: $showingUnits) {
            MeasurementSettingsSheet(measurements: measurements)
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
        }
        .task { await open() }
        .onDisappear { vault.close() }
        .onChange(of: scenePhase) { _, phase in if phase == .background { vault.close() } }
        .alert(store.l("Erase my health details"), isPresented: $isErasing) {
            Button(store.l("Cancel"), role: .cancel) {}
            Button(store.l("Erase"), role: .destructive) { vault.eraseOpen() }
        } message: {
            Text(store.l("Food, workouts, medicine, reminders & cycle dates will be erased from this device for good."))
        }
    }

    private var locked: some View {
        HalalCard {
            Label(store.l("Locked"), systemImage: "lock.fill")
                .font(.system(.title3, design: .rounded, weight: .heavy))
            Text(store.l("Your health details are encrypted & stay on this device. They're never synced, backed up or shared."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button { Task { await open() } } label: {
                Text(store.l("Open")).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)
        }
    }

    private func open() async {
        guard !vault.isOpen, let id = store.activeProfileId else { return }
        await vault.open(for: id)
    }
}

private struct HealthPartsCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var parts: Set<HealthPart> = HealthVault.shared.data.parts
    let done: () -> Void

    var body: some View {
        HalalCard {
            Text(store.l("What do you want to track?")).font(.headline)
            Text(store.l("Only what you turn on shows up. It's encrypted, locked with Face ID & never leaves this device.")).font(.caption).foregroundStyle(.secondary)
            ForEach(HealthPart.allCases) { part in
                Toggle(isOn: Binding(get: { parts.contains(part) }, set: { if $0 { parts.insert(part) } else { parts.remove(part) } })) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.l(part.title)).font(.subheadline.bold())
                            Text(store.l(part.detail)).font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: part.icon).foregroundStyle(store.activeAccent.inkHighlight) }
                }
                .tint(store.activeAccent.primary)
            }
            Button {
                vault.change { $0.parts = parts }
                Task { _ = await vault.remind() }
                done()
            } label: { Text(store.l("Save")).frame(maxWidth: .infinity).padding(.vertical, 6) }
                .buttonStyle(.borderedProminent).tint(store.activeAccent.primary).disabled(parts.isEmpty && vault.data.parts.isEmpty)
            BringDataButton()
        }
    }
}

// MARK: - Hydration Wave Tracker

private struct HydrationCard: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var measurements = MeasurementStore.shared
    @State private var isEditingGoal = false

    private var todayML: Double { HealthMath.waterML(vault.data, on: Date()) }
    private var goalML: Double { max(500, vault.data.waterGoalML ?? HealthMath.defaultWaterGoalML) }
    private var fillRatio: Double { min(1.0, todayML / goalML) }

    var body: some View {
        let prefs = measurements.prefs
        HalalCard {
            HStack {
                Label(store.l("Water"), systemImage: "drop.fill")
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(.cyan)
                Spacer()
                Button {
                    withAnimation { isEditingGoal.toggle() }
                    H2Haptic.tap()
                } label: {
                    Text("\(store.l("Goal")) \(prefs.formatWater(goalML))")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 16) {
                HydrationWaveTank(progress: fillRatio, isAnimated: !reducesMotion && scenePhase == .active)
                    .frame(width: 68, height: 84)

                VStack(alignment: .leading, spacing: 6) {
                    RollingText(prefs.formatWater(todayML))
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.cyan)
                    Text("\(Int((fillRatio * 100).rounded()))% \(store.l("of daily goal"))")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        quickWaterButton(ml: 250)
                        quickWaterButton(ml: 500)
                        if todayML >= 250 {
                            Button {
                                addWater(-250)
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.caption.bold())
                                    .frame(width: 32, height: 32)
                                    .background(H2Theme.obsidianElevated, in: .circle)
                            }
                            .buttonStyle(.h2Press)
                            .accessibilityLabel(store.l("Undo"))
                        }
                    }
                }
                Spacer(minLength: 0)
            }

            if isEditingGoal {
                Stepper(
                    "\(store.l("Daily goal")): \(prefs.formatWater(goalML))",
                    value: Binding(
                        get: { goalML },
                        set: { newVal in
                            vault.change { $0.waterGoalML = min(6_000, max(500, newVal)) }
                            BodyBook.shared.share(vault.data)
                        }
                    ),
                    in: 500...6_000,
                    step: 250
                )
                .font(.subheadline.bold())
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func quickWaterButton(ml: Double) -> some View {
        Button {
            addWater(ml)
        } label: {
            Text("+\(measurements.prefs.formatWater(ml))")
                .font(.caption.weight(.heavy))
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.cyan, in: .capsule)
        }
        .buttonStyle(.h2Press)
    }

    private func addWater(_ delta: Double) {
        withAnimation(reducesMotion ? nil : .spring(response: 0.45, dampingFraction: 0.78)) {
            vault.change { HealthMath.addWater(&$0, ml: delta, on: Date()) }
        }
        BodyBook.shared.share(vault.data)
        H2Haptic.tap()
    }
}

private struct HydrationWaveTank: View {
    let progress: Double
    let isAnimated: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !isAnimated)) { timeline in
            let phase = isAnimated ? timeline.date.timeIntervalSinceReferenceDate * 2.4 : 0
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size)
                let rounded = Path(roundedRect: rect, cornerRadius: 20, style: .continuous)
                context.fill(rounded, with: .color(.cyan.opacity(0.12)))

                if progress > 0.01 {
                    var clipped = context
                    clipped.clip(to: rounded)
                    let waterTop = size.height * (1.0 - min(1.0, max(0.05, progress)))
                    var wave = Path()
                    wave.move(to: CGPoint(x: 0, y: size.height))
                    wave.addLine(to: CGPoint(x: 0, y: waterTop))
                    let steps = 28
                    for step in 0...steps {
                        let x = CGFloat(step) / CGFloat(steps) * size.width
                        let y = waterTop + sin(CGFloat(step) * 0.35 + phase) * (isAnimated ? 3.5 : 0)
                        wave.addLine(to: CGPoint(x: x, y: y))
                    }
                    wave.addLine(to: CGPoint(x: size.width, y: size.height))
                    wave.closeSubpath()
                    clipped.fill(
                        wave,
                        with: .linearGradient(
                            Gradient(colors: [.cyan.opacity(0.95), .blue.opacity(0.75)]),
                            startPoint: CGPoint(x: 0, y: waterTop),
                            endPoint: CGPoint(x: 0, y: size.height)
                        )
                    )
                }

                context.stroke(rounded, with: .color(.cyan.opacity(0.4)), lineWidth: 1.5)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Food

private struct FoodCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var editing: FoodEntry?
    @State private var isSetting = false
    @State private var showingTrends = false

    var body: some View {
        let total = HealthMath.total(vault.data.foods, on: Date())
        let today = vault.data.foods.filter { Calendar.current.isDateInToday($0.date) }.sorted { $0.date > $1.date }
        HalalCard {
            CardHeader("Food today", systemImage: "fork.knife") { editing = FoodEntry() }
            if !vault.data.hidesCalories {
                Button {
                    showingTrends = true
                    H2Haptic.tap()
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            HealthNumber("Calories", total.calories.formatted(.number.precision(.fractionLength(0))))
                            HealthNumber("Protein", "\(total.protein.formatted(.number.precision(.fractionLength(0)))) g")
                            Image(systemName: "chart.bar.fill")
                                .font(.caption.bold())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        if let goal = vault.data.calorieGoal {
                            ProgressView(value: min(total.calories / goal, 1)).tint(store.activeAccent.primary)
                            Text("\(store.l("Daily goal")): \(goal.formatted(.number.precision(.fractionLength(0))))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.h2Press)
            }
            if today.isEmpty {
                Text(store.l("Add a meal by typing it or with a photo."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(today) { food in
                Button { editing = food } label: {
                    HStack {
                        Text(H2L10n.t(food.name))
                        Spacer()
                        if !vault.data.hidesCalories {
                            Text(food.calories.formatted(.number.precision(.fractionLength(0))))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            HStack {
                Button(store.l("Food settings")) { isSetting = true }
                    .font(.caption.bold())
                    .buttonStyle(.plain)
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Spacer()
                if !vault.data.hidesCalories, !vault.data.foods.isEmpty {
                    Button(store.l("7-day trends")) {
                        showingTrends = true
                        H2Haptic.tap()
                    }
                    .font(.caption.bold())
                    .buttonStyle(.plain)
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }
            }
        }
        .sheet(item: $editing) { FoodEditor(food: $0).h2Sheet(store) }
        .sheet(isPresented: $isSetting) { FoodSettings().h2Sheet(store) }
        .sheet(isPresented: $showingTrends) { FoodAnalyticsSheet().h2Sheet(store) }
    }
}

private struct FoodAnalyticsSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared

    var body: some View {
        let week = HealthMath.sevenDayNutrition(vault.data.foods)
        let avgCal = week.map(\.calories).reduce(0, +) / Double(max(1, week.count))
        let avgProt = week.map(\.protein).reduce(0, +) / Double(max(1, week.count))

        ToolPage(title: "7-day nutrition") {
            HalalCard {
                Text(store.l("Calories")).h2Heading()
                Chart(week, id: \.day) { item in
                    BarMark(
                        x: .value("Day", item.day, unit: .day),
                        y: .value("Calories", item.calories),
                        width: .ratio(0.66)
                    )
                    .foregroundStyle(store.activeAccent.primary.gradient)
                    .cornerRadius(6)
                    if let goal = vault.data.calorieGoal {
                        RuleMark(y: .value("Goal", goal))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [4]))
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow))
                    }
                }
                .frame(height: 185)
                HStack {
                    HealthNumber("7-day avg", avgCal.formatted(.number.precision(.fractionLength(0))))
                    HealthNumber("Protein avg", "\(avgProt.formatted(.number.precision(.fractionLength(0)))) g")
                }
            }

            HalalCard {
                Text(store.l("Protein (g)")).h2Heading()
                Chart(week, id: \.day) { item in
                    BarMark(
                        x: .value("Day", item.day, unit: .day),
                        y: .value("Protein", item.protein),
                        width: .ratio(0.66)
                    )
                    .foregroundStyle(Color.mint.gradient)
                    .cornerRadius(6)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow))
                    }
                }
                .frame(height: 160)
            }
        }
    }
}

private struct FoodSettings: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State private var goal = ""
    @State private var hides = false
    private var value: Double { HalalMath.amount(goal) ?? 0 }
    private var isFine: Bool { goal.isEmpty || (HealthMath.lowestGoal...6_000).contains(value) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(store.l("Hide calories"), isOn: $hides)
                    if !hides { AmountRow("Daily goal (optional)", text: $goal) }
                } footer: {
                    Text(store.l(isFine ? "Everyone needs a different amount. A doctor or dietitian can tell you yours." : "BUDget only sets goals from 1,500 to 6,000. A doctor or dietitian can help with anything else."))
                        .foregroundStyle(isFine ? Color.secondary : .orange)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2Editor(store, title: "Food settings", canSave: hides || isFine) {
                HealthVault.shared.change { $0.hidesCalories = hides; if !hides { $0.calorieGoal = goal.isEmpty ? nil : value } }
                dismiss()
            }
        }
        .onAppear { (goal, hides) = (HealthVault.shared.data.calorieGoal?.plainNumber ?? "", HealthVault.shared.data.hidesCalories) }
    }
}

private struct FoodEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var food: FoodEntry
    @State private var calories = ""
    @State private var protein = ""
    @State private var pick: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var guesses: [TypicalFood]?
    @State private var isLooking = false
    private var exists: Bool { HealthVault.shared.data.foods.contains { $0.id == food.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        #if os(iOS)
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showsCamera = true } label: { Label(store.l("Take a photo"), systemImage: "camera.fill") }
                            Spacer()
                        }
                        #endif
                        let title = store.l("Choose a photo")
                        PhotosPicker(selection: $pick, matching: .images) { Label(title, systemImage: "photo.on.rectangle") }
                    }
                    .buttonStyle(.borderless)
                    if isLooking { ProgressView() }
                    if let guesses {
                        if guesses.isEmpty { Text(store.l("Not sure what that is. Type it below.")).font(.caption).foregroundStyle(.secondary) }
                        else { Text(store.l("Which one looks right?")).font(.caption).foregroundStyle(.secondary); choices(guesses) }
                    }
                } footer: { Text(store.l("The photo is checked on this device, then forgotten. Calories are a typical serving, so change them to match your plate.")) }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    TextField(store.l("What did you eat?"), text: $food.name)
                    let found = TypicalFood.searching(food.name).filter { $0.name != food.name }
                    if !found.isEmpty { choices(found) }
                    AmountRow("Calories", text: $calories)
                    AmountRow("Protein (g)", text: $protein)
                    HStack {
                        Text(store.l("How much"))
                        Spacer()
                        ForEach([("½", 0.5), ("1½", 1.5), ("2×", 2.0)], id: \.0) { title, times in
                            Button(title) { scale(times) }.buttonStyle(.bordered).font(.caption.bold())
                        }
                    }
                    DatePicker(store.l("When"), selection: $food.date, in: ...Date())
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete"), role: .destructive) { HealthVault.shared.change { $0.foods.removeAll { $0.id == food.id } }; dismiss() }
                        .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Food", canSave: !food.name.trimmingCharacters(in: .whitespaces).isEmpty) {
                (food.calories, food.protein) = (max(0, HalalMath.amount(calories) ?? 0), max(0, HalalMath.amount(protein) ?? 0))
                HealthVault.shared.change { data in
                    data.foods.removeAll { $0.id == food.id }
                    data.foods.append(food)
                }
                dismiss()
            }
        }
        .onAppear { if exists { (calories, protein) = (food.calories.plainNumber, food.protein.plainNumber) } }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task { if let data = try? await item.loadTransferable(type: Data.self) { await look(data) } }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showsCamera) { CameraCaptureView { data in Task { await look(data) } }.ignoresSafeArea() }
        #endif
    }

    private func choices(_ foods: [TypicalFood]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(foods) { choice in
                    Button("\(choice.name) · \(choice.calories.formatted(.number.precision(.fractionLength(0))))") {
                        food.name = choice.name
                        (calories, protein) = (choice.calories.plainNumber, choice.protein.plainNumber)
                    }
                    .buttonStyle(.bordered).font(.caption.bold())
                }
            }
        }
    }

    private func scale(_ times: Double) {
        for text in [$calories, $protein] { if let value = HalalMath.amount(text.wrappedValue) { text.wrappedValue = (value * times).rounded().plainNumber } }
    }

    private func look(_ data: Data) async {
        isLooking = true
        guesses = await TypicalFood.recognize(data)
        isLooking = false
    }
}

private struct MealPrepCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var editing: MealPrep?

    var body: some View {
        HalalCard {
            CardHeader("Meal prep", systemImage: "takeoutbag.and.cup.and.straw.fill") { editing = MealPrep() }
            let ready = vault.data.meals.filter { $0.left > 0 }.sorted { $0.date > $1.date }
            if ready.isEmpty { Text(store.l("Add a batch you cooked to see what each portion costs.")).font(.subheadline).foregroundStyle(.secondary) }
            ForEach(ready) { meal in
                HStack {
                    Button { editing = meal } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(meal.name).font(.subheadline.bold())
                            Text("\(meal.left) \(store.l("left")) • \(store.money(meal.costEach)) \(store.l("each"))").font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button(store.l("Ate one")) {
                        vault.change { data in
                            guard let index = data.meals.firstIndex(where: { $0.id == meal.id }) else { return }
                            data.meals[index].eaten += 1
                            data.foods.append(FoodEntry(name: meal.name, calories: meal.calories, protein: meal.protein))
                        }
                    }
                    .buttonStyle(.bordered).font(.caption.bold())
                }
            }
        }
        .sheet(item: $editing) { MealPrepEditor(meal: $0).h2Sheet(store) }
    }
}

private struct MealPrepEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var meal: MealPrep
    @State private var cost = ""
    @State private var calories = ""
    @State private var protein = ""
    @State private var addsToBudget = false
    private var exists: Bool { HealthVault.shared.data.meals.contains { $0.id == meal.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("What did you make?"), text: $meal.name)
                    Stepper("\(store.l("Portions")): \(meal.portions)", value: $meal.portions, in: max(1, meal.eaten)...30)
                    AmountRow("What it cost to make", text: $cost)
                    AmountRow("Calories in each portion", text: $calories)
                    AmountRow("Protein in each portion (g)", text: $protein)
                } footer: {
                    if let total = HalalMath.amount(cost), total > 0 { Pair("Each portion:", store.money(total / Double(meal.portions))) }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete"), role: .destructive) { HealthVault.shared.change { $0.meals.removeAll { $0.id == meal.id } }; dismiss() }
                        .listRowBackground(H2Theme.obsidianSurface)
                } else {
                    Toggle(store.l("Also add it to my budget"), isOn: $addsToBudget).listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Meal prep", canSave: !meal.name.trimmingCharacters(in: .whitespaces).isEmpty) {
                let isNew = !exists
                (meal.cost, meal.calories, meal.protein) = (max(0, HalalMath.amount(cost) ?? 0), max(0, HalalMath.amount(calories) ?? 0), max(0, HalalMath.amount(protein) ?? 0))
                HealthVault.shared.change { data in
                    data.meals.removeAll { $0.id == meal.id }
                    data.meals.append(meal)
                }
                if isNew, addsToBudget { store.logFromWork(title: store.l("Groceries"), amount: meal.cost, type: .expense, date: meal.date) }
                dismiss()
            }
        }
        .onAppear { if exists { (cost, calories, protein) = (meal.cost.plainNumber, meal.calories.plainNumber, meal.protein.plainNumber) } }
    }
}

// MARK: - Gym

private struct GymCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var measurements = MeasurementStore.shared
    @State private var editing: Workout?
    @State private var cost = ""
    @State private var showingAnalytics = false

    var body: some View {
        let prefs = measurements.prefs
        HalalCard {
            CardHeader("Gym", systemImage: "dumbbell.fill") {
                // Starts from the last workout, since most people repeat one.
                var next = vault.data.workouts.max { $0.date < $1.date } ?? Workout()
                next.id = UUID(); next.date = Date()
                editing = next
            }
            if let visit = HealthMath.costPerVisit(vault.data) {
                Button {
                    showingAnalytics = true
                    H2Haptic.tap()
                } label: {
                    HStack {
                        HealthNumber("Visits in 30 days", String(visit.visits))
                        HealthNumber("Each visit cost", store.money(visit.each))
                        Image(systemName: "chart.xyaxis.line")
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.h2Press)
            }
            AmountRow("Membership for a month", text: $cost)
                .onChange(of: cost) { _, text in
                    let value = max(0, HalalMath.amount(text) ?? 0)
                    if value != vault.data.gymMonthlyCost { vault.change { $0.gymMonthlyCost = value } }
                }
            ForEach(vault.data.workouts.sorted { $0.date > $1.date }.prefix(5)) { workout in
                Button { editing = workout } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(workout.name.isEmpty ? store.l("Workout") : workout.name).font(.subheadline.bold())
                            Text("\(workout.date.formatted(date: .abbreviated, time: .omitted)) • \(workout.minutes) min").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if workout.volume > 0 {
                            Text(prefs.formatWeight(workout.volume))
                                .font(.caption.bold().monospacedDigit())
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if !vault.data.workouts.isEmpty {
                Button(store.l("Workout PRs & muscle breakdown")) {
                    showingAnalytics = true
                    H2Haptic.tap()
                }
                .font(.caption.bold())
                .buttonStyle(.plain)
                .foregroundStyle(store.activeAccent.inkHighlight)
            }
        }
        .onAppear { if vault.data.gymMonthlyCost > 0 { cost = vault.data.gymMonthlyCost.plainNumber } }
        .sheet(item: $editing) { WorkoutEditor(workout: $0).h2Sheet(store) }
        .sheet(isPresented: $showingAnalytics) { GymAnalyticsSheet().h2Sheet(store) }
    }
}

private struct GymAnalyticsSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @ObservedObject private var measurements = MeasurementStore.shared

    var body: some View {
        let workouts = vault.data.workouts.sorted { $0.date < $1.date }
        let groups = HealthMath.muscleGroupSummary(workouts)
        let prs = HealthMath.exercisePRs(workouts)
        let prefs = measurements.prefs

        ToolPage(title: "Gym insights") {
            if !workouts.isEmpty {
                HalalCard {
                    Text(store.l("Session volume")).h2Heading()
                    Chart(workouts.suffix(12)) { workout in
                        BarMark(
                            x: .value("Date", workout.date, unit: .day),
                            y: .value("Volume", prefs.weight.convert(kg: workout.volume)),
                            width: .ratio(0.65)
                        )
                        .foregroundStyle(store.activeAccent.primary.gradient)
                        .cornerRadius(6)
                    }
                    .frame(height: 180)
                }
            }

            if !groups.isEmpty {
                HalalCard {
                    Text(store.l("Muscle groups")).h2Heading()
                    let maxSets = max(1, groups.map(\.sets).max() ?? 1)
                    ForEach(groups) { item in
                        HStack(spacing: 10) {
                            Text(store.l(item.group))
                                .font(.subheadline.bold())
                                .frame(width: 90, alignment: .leading)
                            GeometryReader { box in
                                Capsule().fill(H2Theme.primaryText.opacity(0.1))
                                Capsule().fill(store.activeAccent.primary)
                                    .frame(width: max(8, box.size.width * CGFloat(item.sets) / CGFloat(maxSets)))
                            }
                            .frame(height: 8)
                            Text("\(item.sets) \(store.l("sets"))")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !prs.isEmpty {
                HalalCard {
                    Text(store.l("Personal records (Est. 1RM)")).h2Heading()
                    ForEach(prs.prefix(12)) { pr in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pr.exercise).font(.headline.bold())
                                Text("\(store.l("Heaviest")): \(prefs.formatWeight(pr.maxWeight)) · \(pr.bestSetReps) \(store.l("reps"))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(prefs.formatWeight(pr.estimated1RM))
                                .font(.system(.title3, design: .rounded, weight: .heavy))
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }
                }
            }
        }
    }
}

private struct WorkoutEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var measurements = MeasurementStore.shared
    @State var workout: Workout
    private var exists: Bool { HealthVault.shared.data.workouts.contains { $0.id == workout.id } }

    var body: some View {
        let prefs = measurements.prefs
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Name, such as Leg day"), text: $workout.name)
                    DatePicker(store.l("When"), selection: $workout.date, in: ...Date())
                    Stepper("\(workout.minutes) min", value: $workout.minutes, in: 5...300, step: 5)
                }
                .listRowBackground(H2Theme.obsidianSurface)
                ForEach($workout.exercises) { $exercise in
                    Section {
                        TextField(store.l("Exercise"), text: $exercise.name)
                        Stepper("\(exercise.sets) \(store.l("sets"))", value: $exercise.sets, in: 1...20)
                        Stepper("\(exercise.reps) \(store.l("reps"))", value: $exercise.reps, in: 1...100)
                        Stepper(prefs.formatWeight(exercise.weight), value: $exercise.weight, in: 0...500, step: 2.5)
                        Button(store.l("Remove"), role: .destructive) { workout.exercises.removeAll { $0.id == exercise.id } }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                Section {
                    Button { workout.exercises.append(.init()) } label: { Label(store.l("Add an exercise"), systemImage: "plus.circle.fill") }
                    if exists {
                        Button(store.l("Delete"), role: .destructive) { HealthVault.shared.change { $0.workouts.removeAll { $0.id == workout.id } }; dismiss() }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2Editor(store, title: "Workout", canSave: true) {
                workout.exercises.removeAll { $0.name.trimmingCharacters(in: .whitespaces).isEmpty }
                HealthVault.shared.change { data in
                    data.workouts.removeAll { $0.id == workout.id }
                    data.workouts.append(workout)
                }
                dismiss()
            }
        }
    }
}

// MARK: - Medicine

private struct MedicineCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var editing: Medicine?
    @State private var isBlocked = false

    var body: some View {
        HalalCard {
            CardHeader("Pills & Medicine", systemImage: "pills.fill") { editing = Medicine() }
            if vault.data.medicines.isEmpty { Text(store.l("Add one to get reminders & see how many are left.")).font(.subheadline).foregroundStyle(.secondary) }
            ForEach(vault.data.medicines) { medicine in
                VStack(alignment: .leading, spacing: 8) {
                    Button { editing = medicine } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(medicine.name).font(.subheadline.bold())
                                if !medicine.dose.isEmpty { Text(medicine.dose).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if let days = medicine.daysLeft { Text("\(days) \(store.l("days left"))").font(.caption.bold()).foregroundStyle(days <= 5 ? .orange : .secondary) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(medicine.times.sorted(), id: \.self) { minutes in
                                let isTaken = medicine.taken.contains(HealthMath.key(Date(), minutes))
                                Button {
                                    vault.change { data in
                                        guard let index = data.medicines.firstIndex(where: { $0.id == medicine.id }) else { return }
                                        HealthMath.toggle(&data.medicines[index], minutes, on: Date())
                                    }
                                } label: { Label(clock(minutes), systemImage: isTaken ? "checkmark.circle.fill" : "circle") }
                                    .buttonStyle(.bordered).tint(isTaken ? .green : store.activeAccent.inkHighlight).font(.caption.bold())
                                    .accessibilityAddTraits(isTaken ? .isSelected : [])
                            }
                        }
                    }
                }
            }
            if isBlocked { Text(store.l("Notifications are off, so reminders won't show. Turn them on in Settings.")).font(.caption).foregroundStyle(H2Theme.notice) }
            Text(store.l("Reminders never name the medicine. Always follow your label, doctor or pharmacist, not this list.")).font(.caption).foregroundStyle(.secondary)
        }
        .sheet(item: $editing) { MedicineEditor(medicine: $0) { Task { isBlocked = !(await vault.remind()) } }.h2Sheet(store) }
    }
}

private func clock(_ minutes: Int) -> String {
    (Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()).formatted(date: .omitted, time: .shortened)
}

private struct MedicineEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var medicine: Medicine
    let onSave: () -> Void
    private var exists: Bool { HealthVault.shared.data.medicines.contains { $0.id == medicine.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Name"), text: $medicine.name)
                    TextField(store.l("What your label says, such as 1 tablet with food"), text: $medicine.dose)
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section(store.l("Remind me at")) {
                    ForEach(medicine.times.indices, id: \.self) { index in
                        HStack {
                            DatePicker(store.l("Time"), selection: time(index), displayedComponents: .hourAndMinute)
                            if medicine.times.count > 1 {
                                Button { medicine.times.remove(at: index) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.red) }
                                    .buttonStyle(.plain).accessibilityLabel(store.l("Remove"))
                            }
                        }
                    }
                    if medicine.times.count < 6 {
                        Button { medicine.times.append(min(((medicine.times.max() ?? 540) + 240), 1_380)) } label: { Label(store.l("Add a time"), systemImage: "plus.circle.fill") }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    Toggle(store.l("Count what's left"), isOn: Binding(get: { medicine.left != nil }, set: { medicine.left = $0 ? medicine.left ?? 30 : nil }))
                    if let left = medicine.left {
                        Stepper("\(left) \(store.l("left"))", value: Binding(get: { left }, set: { medicine.left = $0 }), in: 0...1_000)
                        Stepper("\(medicine.perDose) \(store.l("each time"))", value: $medicine.perDose, in: 1...20)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete"), role: .destructive) { HealthVault.shared.change { $0.medicines.removeAll { $0.id == medicine.id } }; onSave(); dismiss() }
                        .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Pills & Medicine", canSave: !medicine.name.trimmingCharacters(in: .whitespaces).isEmpty) {
                medicine.times = Array(Set(medicine.times)).sorted()
                HealthVault.shared.change { data in
                    if let index = data.medicines.firstIndex(where: { $0.id == medicine.id }) { data.medicines[index] = medicine } else { data.medicines.append(medicine) }
                }
                onSave()
                dismiss()
            }
        }
    }

    private func time(_ index: Int) -> Binding<Date> {
        Binding(
            get: {
                let minutes = medicine.times.indices.contains(index) ? medicine.times[index] : 540
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                if medicine.times.indices.contains(index) { medicine.times[index] = (parts.hour ?? 9) * 60 + (parts.minute ?? 0) }
            }
        )
    }
}

struct HealthNumber: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    let value: String
    init(_ title: String, _ value: String) { (self.title, self.value) = (title, value) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(store.l(title)).font(.caption).foregroundStyle(.secondary)
            RollingText(value).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
