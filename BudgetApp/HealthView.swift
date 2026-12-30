import PhotosUI
import SwiftUI

struct HealthView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var vault = HealthVault.shared
    @State private var isChoosing = false
    @State private var isErasing = false

    var body: some View {
        ToolPage(title: "Health") {
            if let problem = vault.problem { HalalCard { Label(store.l(problem), systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) } }
            if !vault.isOpen {
                locked
            } else if vault.data.parts.isEmpty || isChoosing {
                HealthPartsCard { isChoosing = false }
            } else {
                ForEach(HealthPart.allCases.filter(vault.data.parts.contains)) { part in
                    switch part {
                    case .food: FoodCard(); MealPrepCard()
                    case .gym: GymCard()
                    case .body: BodyCard()
                    case .medicine: MedicineCard()
                    case .cycle: CycleCard()
                    }
                }
                HalalCard {
                    Button { isChoosing = true } label: { Label(store.l("Choose what to track"), systemImage: "slider.horizontal.3") }
                    Button(role: .destructive) { isErasing = true } label: { Label(store.l("Erase my health details"), systemImage: "trash") }
                    Text(store.l("This is for keeping track only. It isn't medical advice. Ask a doctor or pharmacist about your health.")).font(.caption).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .task { await open() }
        .onDisappear { vault.close() }
        .onChange(of: scenePhase) { _, phase in if phase == .background { vault.close() } }
        .alert(store.l("Erase my health details"), isPresented: $isErasing) {
            Button(store.l("Cancel"), role: .cancel) {}
            Button(store.l("Erase"), role: .destructive) { vault.eraseOpen() }
        } message: { Text(store.l("Food, workouts, medicine, reminders & cycle dates will be erased from this device for good.")) }
    }

    private var locked: some View {
        HalalCard {
            Label(store.l("Locked"), systemImage: "lock.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            Text(store.l("Your health details are encrypted & stay on this device. They're never synced, backed up or shared.")).font(.subheadline).foregroundStyle(.secondary)
            Button { Task { await open() } } label: { Text(store.l("Open")).frame(maxWidth: .infinity).padding(.vertical, 6) }
                .buttonStyle(.borderedProminent).tint(store.activeAccent.primary)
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
        }
    }
}

// MARK: - Food

private struct FoodCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var editing: FoodEntry?
    @State private var isSetting = false

    var body: some View {
        let total = HealthMath.total(vault.data.foods, on: Date())
        let today = vault.data.foods.filter { Calendar.current.isDateInToday($0.date) }.sorted { $0.date > $1.date }
        HalalCard {
            CardHeader("Food today", systemImage: "fork.knife") { editing = FoodEntry() }
            if !vault.data.hidesCalories {
                HStack {
                    HealthNumber("Calories", total.calories.formatted(.number.precision(.fractionLength(0))))
                    HealthNumber("Protein", "\(total.protein.formatted(.number.precision(.fractionLength(0)))) g")
                }
                if let goal = vault.data.calorieGoal {
                    ProgressView(value: min(total.calories / goal, 1)).tint(store.activeAccent.primary)
                    Text("\(store.l("Daily goal")): \(goal.formatted(.number.precision(.fractionLength(0))))").font(.caption).foregroundStyle(.secondary)
                }
            }
            if today.isEmpty { Text(store.l("Add a meal by typing it or with a photo.")).font(.subheadline).foregroundStyle(.secondary) }
            ForEach(today) { food in
                Button { editing = food } label: {
                    HStack {
                        Text(H2L10n.t(food.name))
                        Spacer()
                        if !vault.data.hidesCalories { Text(food.calories.formatted(.number.precision(.fractionLength(0)))).monospacedDigit().foregroundStyle(.secondary) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Button(store.l("Food settings")) { isSetting = true }.font(.caption.bold()).buttonStyle(.plain).foregroundStyle(store.activeAccent.inkHighlight)
        }
        .sheet(item: $editing) { FoodEditor(food: $0).h2Sheet(store) }
        .sheet(isPresented: $isSetting) { FoodSettings().h2Sheet(store) }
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
    @State private var editing: Workout?
    @State private var cost = ""

    var body: some View {
        HalalCard {
            CardHeader("Gym", systemImage: "dumbbell.fill") {
                // Starts from the last workout, since most people repeat one.
                var next = vault.data.workouts.max { $0.date < $1.date } ?? Workout()
                next.id = UUID(); next.date = Date()
                editing = next
            }
            if let visit = HealthMath.costPerVisit(vault.data) {
                HStack {
                    HealthNumber("Visits in 30 days", String(visit.visits))
                    HealthNumber("Each visit cost", store.money(visit.each))
                }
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
                        if workout.volume > 0 { Text("\(workout.volume.formatted(.number.precision(.fractionLength(0)))) kg").font(.caption.bold().monospacedDigit()) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .onAppear { if vault.data.gymMonthlyCost > 0 { cost = vault.data.gymMonthlyCost.plainNumber } }
        .sheet(item: $editing) { WorkoutEditor(workout: $0).h2Sheet(store) }
    }
}

private struct WorkoutEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var workout: Workout
    private var exists: Bool { HealthVault.shared.data.workouts.contains { $0.id == workout.id } }

    var body: some View {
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
                        Stepper("\(exercise.weight.plainNumber) kg", value: $exercise.weight, in: 0...500, step: 2.5)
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

// MARK: - Sleep & steps

private struct BodyCard: View {
    @EnvironmentObject private var store: AppDataStore
    @StateObject private var reader = BodyReader()

    var body: some View {
        HalalCard {
            Label(store.l("Sleep & Steps"), systemImage: "bed.double.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            if !reader.isAvailable {
                Text(store.l("Apple Health isn't available here.")).font(.subheadline).foregroundStyle(.secondary)
            } else if let reading = reader.reading {
                HStack {
                    HealthNumber("Last night", reading.sleep.map(time) ?? "—")
                    HealthNumber("Usual night", reading.usualSleep.map(time) ?? "—")
                }
                HStack {
                    HealthNumber("Steps today", reading.steps?.formatted(.number.precision(.fractionLength(0))) ?? "—")
                    HealthNumber("Energy burned", reading.energy.map { "\($0.formatted(.number.precision(.fractionLength(0)))) kcal" } ?? "—")
                }
                if reading == BodyReader.Reading() { Text(store.l("Nothing yet. Check that BUDget is allowed in the Health app, under Sharing.")).font(.caption).foregroundStyle(.secondary) }
                Text(store.l("Read from Apple Health when you open this. BUDget doesn't save it.")).font(.caption).foregroundStyle(.secondary)
            } else { ProgressView() }
        }
        .task { await reader.load() }
    }
    private func time(_ seconds: TimeInterval) -> String { Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .narrow)) }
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
            if isBlocked { Text(store.l("Notifications are off, so reminders won't show. Turn them on in Settings.")).font(.caption).foregroundStyle(.orange) }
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

// MARK: - Cycle

private struct CycleCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = HealthVault.shared
    @State private var day = Date()

    var body: some View {
        HalalCard {
            Label(store.l("Cycle"), systemImage: "drop.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            if let cycle = HealthMath.cycle(vault.data.periodStarts) {
                HStack {
                    HealthNumber("Next one, about", cycle.next.formatted(.dateTime.month(.abbreviated).day()))
                    HealthNumber("Usual length", "\(cycle.length) \(store.l("days"))")
                }
                if cycle.spread > 7 { Text(store.l("Your dates vary a lot, so this is a rough guess.")).font(.caption).foregroundStyle(.secondary) }
            } else {
                Text(store.l("Add the first day of your last two periods to see about when the next one starts.")).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                DatePicker(store.l("It started on"), selection: $day, in: ...Date(), displayedComponents: .date)
                Button(store.l("Add")) {
                    let start = Calendar.current.startOfDay(for: day)
                    vault.change { if !$0.periodStarts.contains(start) { $0.periodStarts.append(start) } }
                }
                .buttonStyle(.borderedProminent).tint(store.activeAccent.primary)
            }
            ForEach(vault.data.periodStarts.sorted(by: >).prefix(6), id: \.self) { start in
                HStack {
                    Text(start.formatted(date: .abbreviated, time: .omitted)).font(.subheadline)
                    Spacer()
                    Button { vault.change { $0.periodStarts.removeAll { $0 == start } } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(store.l("Remove"))
                }
            }
            Text(store.l("This is an estimate from your past dates. Don't use it as birth control or to find out if you're pregnant.")).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct HealthNumber: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    let value: String
    init(_ title: String, _ value: String) { (self.title, self.value) = (title, value) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(store.l(title)).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
