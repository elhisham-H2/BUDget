import SwiftUI

struct MyCarView: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var fill: FillUp?
    @State private var service: CarService?
    @State private var done: CarService?
    @State private var isBlocked = false
    @State private var showsAll = false

    private var log: CarLog { store.growth.carLog }
    private var year: Int { Calendar.current.component(.year, from: Date()) }

    var body: some View {
        ToolPage(title: "My Car") {
            numbers
            fills
            services
        }
        .sheet(item: $fill) { FillUpEditor(fill: $0).h2Sheet(store) }
        .sheet(item: $service) { ServiceEditor(service: $0) { remind() }.h2Sheet(store) }
        .sheet(item: $done) { ServiceDoneEditor(service: $0) { remind() }.h2Sheet(store) }
    }

    private func remind() {
        Task {
            isBlocked = !(await NotificationAndSecurityService.requestNotificationPermission())
            await CarMath.refreshReminders(for: store)
        }
    }

    // MARK: - Numbers

    @ViewBuilder private var numbers: some View {
        let costs = store.growth.workLog.costs.filter { $0.kind.group == .car && Calendar.current.component(.year, from: $0.date) == year }
        let spent = costs.reduce(0) { $0 + $1.amount }
        let driven = CarMath.kilometres(log, in: year)
        HalalCard {
            Label(String(year), systemImage: "speedometer").font(.system(.title3, design: .rounded, weight: .heavy))
            HStack {
                LabeledAmount("Gas", costs.filter { $0.kind == .gas }.reduce(0) { $0 + $1.amount })
                LabeledAmount("Everything", spent)
            }
            if let use = CarMath.overall(log.fills) {
                row("Fuel use", "\(number(use.per100, 1)) L/100 km")
                row("Gas for each km", money(use.costPerKilometre))
            } else {
                Text(store.l("Log two full tanks to see your real fuel use.")).font(.subheadline).foregroundStyle(.secondary)
            }
            if driven > 0 {
                row("Driven this year", "\(number(driven, 0)) km")
                if spent > 0 { row("All car costs for each km", money(spent / driven)) }
                if driven > store.growth.workLog.totalKilometres[year] ?? 0, store.growth.workLog.jobs.contains(where: \.isSelfEmployed) {
                    Button(store.l("Use these km in Work & Taxes")) { store.growth.workLog.totalKilometres[year] = driven }.font(.subheadline.bold())
                }
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(store.l(title)); Spacer(); Text(value).bold() }.font(.subheadline).accessibilityElement(children: .combine)
    }

    private func number(_ value: Double, _ digits: Int) -> String { value.formatted(.number.precision(.fractionLength(digits)).locale(store.activeAppLocale)) }

    /// Gas costs cents a km, so two decimals can hide a real difference.
    private func money(_ value: Double) -> String {
        store.isPrivacyMode ? store.money(value) : value.formatted(.currency(code: store.activeProfile?.currency.code ?? "CAD").precision(.fractionLength(3)).locale(store.activeAppLocale))
    }

    // MARK: - Gas

    private var fills: some View {
        HalalCard {
            CardHeader("Gas", systemImage: "fuelpump.fill") { fill = FillUp() }
            let all = log.fills.sorted { ($0.date, $0.odometer) > ($1.date, $1.odometer) }
            if all.isEmpty {
                Text(store.l("Each time you fill up, add the litres, the price and the km on your dashboard. It counts for taxes by itself.")).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(showsAll ? all : Array(all.prefix(5))) { item in
                Button { fill = item } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day(item.date)).font(.subheadline.bold())
                            Text("\(number(item.litres, 1)) L • \(number(item.odometer, 0)) km").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(store.money(item.total)).font(.subheadline.bold())
                            if item.litres > 0 { Text("\(money(item.total / item.litres))/L").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if all.count > 5 { Button(store.l(showsAll ? "Show less" : "Show all")) { showsAll.toggle() }.font(.subheadline) }
        }
    }

    private func day(_ date: Date) -> String { date.formatted(.dateTime.day().month(.abbreviated).year().locale(store.activeAppLocale)) }

    // MARK: - Services

    private var services: some View {
        HalalCard {
            CardHeader("Services", systemImage: "wrench.and.screwdriver.fill") { service = CarService(name: "", lastOdometer: CarMath.odometer(log), everyMonths: 6) }
            let all = log.services.map { ($0, CarMath.due($0, in: log)) }.sorted { ($0.1.status, $0.1.date ?? .distantFuture) < ($1.1.status, $1.1.date ?? .distantFuture) }
            ForEach(all, id: \.0.id) { item, due in
                HStack(spacing: 12) {
                    Button { service = item } label: {
                        HStack(spacing: 12) {
                            Image(systemName: due.status == .overdue ? "exclamationmark.triangle.fill" : due.status == .soon ? "clock.fill" : "checkmark.circle.fill")
                                .foregroundStyle(due.status == .overdue ? .red : due.status == .soon ? .orange : .green)
                                .accessibilityLabel(store.l(due.status == .overdue ? "Overdue" : due.status == .soon ? "Soon" : "Up to date"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l(item.name)).font(.subheadline.bold())
                                Text(detail(due)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button(store.l("Done")) { done = item }.buttonStyle(.bordered).font(.subheadline.bold()).accessibilityLabel("\(store.l("Done")): \(store.l(item.name))")
                }
            }
            let ideas = CarMath.ideas.filter { idea in !log.services.contains { $0.name == idea.name } }
            if !ideas.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(ideas, id: \.name) { idea in
                            Button("+ \(store.l(idea.name))") {
                                service = CarService(name: idea.name, lastOdometer: CarMath.odometer(log), everyMonths: idea.months, everyKilometres: idea.kilometres)
                            }
                            .buttonStyle(.bordered).font(.subheadline)
                        }
                    }
                }
            }
            let aside = CarMath.monthlySetAside(log)
            if aside > 0 { row("Put aside each month", store.money(aside)).foregroundStyle(.green) }
            if isBlocked { Text(store.l("Notifications are off for BUDget in iPhone Settings.")).font(.caption).foregroundStyle(H2Theme.notice) }
            Text(store.l("The suggested times are common ones. Your owner's manual has the right ones for your car.")).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func detail(_ due: CarMath.Due) -> String {
        var parts: [String] = []
        if let date = due.date { parts.append("\(store.l("Due")) \(day(date))") }
        if let left = due.kilometresLeft { parts.append("\(number(abs(left), 0)) km \(store.l(left < 0 ? "over" : "left"))") }
        return parts.joined(separator: " • ")
    }
}

// MARK: - Editors

private struct FillUpEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var fill: FillUp
    @State private var litres = ""
    @State private var total = ""
    @State private var odometer = ""
    @State private var addsToBudget = true

    private var exists: Bool { store.growth.carLog.fills.contains { $0.id == fill.id } }
    private var values: (litres: Double, total: Double, odometer: Double) { (HalalMath.amount(litres) ?? 0, HalalMath.amount(total) ?? 0, HalalMath.amount(odometer) ?? 0) }
    private var fits: Bool { values.odometer <= 0 || CarMath.fits(values.odometer, on: fill.date, in: store.growth.carLog, ignoring: fill.id) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountRow("Total paid", text: $total)
                    AmountRow("Litres", text: $litres)
                    AmountRow("Km on the dashboard", text: $odometer)
                    DatePicker(store.l("Date"), selection: $fill.date, in: ...Date(), displayedComponents: .date)
                    Toggle(store.l("I filled the tank"), isOn: $fill.isFull)
                    Toggle(store.l("I forgot to log the one before"), isOn: Binding(get: { fill.missedOne ?? false }, set: { fill.missedOne = $0 ? true : nil }))
                } footer: {
                    if !fits {
                        Text(store.l("That km reading doesn't fit with your other dates. Check it for a typo.")).foregroundStyle(.red)
                    } else if values.litres > 0, values.total > 0 {
                        Pair("Price for each litre:", store.money(values.total / values.litres))
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete"), role: .destructive) {
                        store.growth.carLog.fills.removeAll { $0.id == fill.id }
                        store.growth.workLog.costs.removeAll { $0.id == fill.id }
                        dismiss()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                } else {
                    Toggle(store.l("Also add it to my budget"), isOn: $addsToBudget).listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Gas", canSave: values.litres > 0 && values.total > 0 && values.odometer > 0 && fits, save: save)
        }
        .onAppear {
            guard exists else { return }
            (litres, total, odometer) = (fill.litres.plainNumber, fill.total.plainNumber, fill.odometer.plainNumber)
        }
    }

    private func save() {
        let isNew = !exists
        (fill.litres, fill.total, fill.odometer) = values
        var log = store.growth.carLog
        if let index = log.fills.firstIndex(where: { $0.id == fill.id }) { log.fills[index] = fill } else { log.fills.append(fill) }
        store.growth.carLog = log
        store.saveCarCost(TaxCost(id: fill.id, kind: .gas, date: fill.date, amount: fill.total))
        if isNew, addsToBudget { store.logFromWork(title: store.l("Gas"), amount: fill.total, type: .expense, date: fill.date) }
        dismiss()
    }
}

private struct ServiceEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var service: CarService
    let onSave: () -> Void
    @State private var odometer = ""
    @State private var kilometres = ""
    @State private var cost = ""

    private var exists: Bool { store.growth.carLog.services.contains { $0.id == service.id } }
    private var every: Double { HalalMath.amount(kilometres) ?? 0 }
    private var reading: Double? { HalalMath.amount(odometer).flatMap { $0 > 0 ? $0 : nil } }
    private var fits: Bool { reading.map { CarMath.fits($0, on: service.lastDate, in: store.growth.carLog, ignoring: service.id) } ?? true }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Name, such as Oil change"), text: $service.name)
                    Picker(store.l("Every"), selection: $service.everyMonths) {
                        Text(store.l("No date")).tag(Int?.none)
                        ForEach([1, 3, 4, 6, 12, 24, 36], id: \.self) { Text("\($0) \(store.l($0 == 1 ? "month" : "months"))").tag(Int?.some($0)) }
                    }
                    AmountRow("Or every (km)", text: $kilometres)
                    AmountRow("About how much it costs", text: $cost)
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    DatePicker(store.l("Last done"), selection: $service.lastDate, in: ...Date(), displayedComponents: .date)
                    AmountRow("Km at the time", text: $odometer)
                } footer: {
                    if !fits { Text(store.l("That km reading doesn't fit with your other dates. Check it for a typo.")).foregroundStyle(.red) }
                    else if every > 0, reading == nil { Text(store.l("Add the km, so BUDget can count down from it.")) }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Button(store.l("Delete"), role: .destructive) {
                        store.growth.carLog.services.removeAll { $0.id == service.id }
                        onSave()
                        dismiss()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Service", canSave: !service.name.trimmingCharacters(in: .whitespaces).isEmpty && fits && (service.everyMonths != nil || (every > 0 && reading != nil))) {
                service.name = service.name.trimmingCharacters(in: .whitespaces)
                service.everyKilometres = every > 0 ? every : nil
                service.lastOdometer = reading
                service.cost = max(0, HalalMath.amount(cost) ?? 0)
                store.saveCarService(service)
                onSave()
                dismiss()
            }
        }
        .onAppear {
            odometer = service.lastOdometer?.plainNumber ?? ""
            kilometres = service.everyKilometres?.plainNumber ?? ""
            if service.cost > 0 { cost = service.cost.plainNumber }
        }
    }
}

/// Logs what was paid & starts the count again.
private struct ServiceDoneEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var service: CarService
    let onSave: () -> Void
    @State private var date = Date()
    @State private var odometer = ""
    @State private var cost = ""
    @State private var addsToBudget = true

    private var reading: Double? { HalalMath.amount(odometer).flatMap { $0 > 0 ? $0 : nil } }
    private var fits: Bool { reading.map { CarMath.fits($0, on: date, in: store.growth.carLog, ignoring: service.id) } ?? true }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(store.l("Date"), selection: $date, in: ...Date(), displayedComponents: .date)
                    AmountRow("Km on the dashboard", text: $odometer)
                    AmountRow("Paid", text: $cost)
                    Toggle(store.l("Also add it to my budget"), isOn: $addsToBudget)
                } footer: {
                    if !fits { Text(store.l("That km reading doesn't fit with your other dates. Check it for a typo.")).foregroundStyle(.red) }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2Editor(store, title: service.name, canSave: fits && (service.everyKilometres == nil || reading != nil)) {
                let paid = max(0, HalalMath.amount(cost) ?? 0)
                (service.lastDate, service.lastOdometer) = (date, reading)
                if paid > 0 {
                    service.cost = paid
                    let kind: TaxCostKind = service.name == "Insurance renewal" ? .carInsurance : .maintenance
                    store.saveCarCost(TaxCost(kind: kind, date: date, amount: paid, note: store.l(service.name)))
                    if addsToBudget { store.logFromWork(title: store.l(service.name), amount: paid, type: .expense, date: date) }
                }
                store.saveCarService(service)
                onSave()
                dismiss()
            }
        }
        .onAppear {
            odometer = CarMath.odometer(store.growth.carLog)?.plainNumber ?? ""
            if service.cost > 0 { cost = service.cost.plainNumber }
        }
    }
}

extension AppDataStore {
    func saveCarService(_ service: CarService) {
        var log = growth.carLog
        if let index = log.services.firstIndex(where: { $0.id == service.id }) { log.services[index] = service } else { log.services.append(service) }
        growth.carLog = log
    }

    /// Keeps the note & work share someone may have added in Work & Taxes.
    func saveCarCost(_ cost: TaxCost) {
        var log = growth.workLog
        if let index = log.costs.firstIndex(where: { $0.id == cost.id }) {
            log.costs[index].date = cost.date
            log.costs[index].amount = cost.amount
        } else {
            log.costs.append(cost)
        }
        growth.workLog = log
    }
}
