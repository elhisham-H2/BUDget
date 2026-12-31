import Combine
import SwiftUI
import UserNotifications

// MARK: - What's saved

struct ToDo: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var title = ""
    /// The course for school work, or empty for everything else.
    var course = ""
    var due: Date?
    /// Minutes before it's due. `nil` for no reminder.
    var remindBefore: Int?
    /// How much of the final mark, in percent.
    var worth: Double?
    var mark: Double?
    var doneAt: Date?
    var isSchool = false
}

struct ShoppingItem: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name = ""
    var quantity = 1
    /// For one.
    var price: Double?
    var store = ""
    var isInCart = false
}

struct ExpiryItem: Identifiable, Codable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case food, document, coupon, medicine, other
        var id: String { rawValue }
        var title: String { switch self { case .food: "Food"; case .document: "ID or document"; case .coupon: "Gift card or coupon"; case .medicine: "Medicine"; case .other: "Something else" } }
        var icon: String { switch self { case .food: "carrot.fill"; case .document: "person.text.rectangle.fill"; case .coupon: "giftcard.fill"; case .medicine: "pills.fill"; case .other: "shippingbox.fill" } }
        /// Renewing a passport takes weeks. Milk needs a day.
        var daysBefore: [Int] { switch self { case .food: [2, 0]; case .document: [90, 30, 7]; case .coupon: [14, 2]; case .medicine: [14, 1]; case .other: [7, 1] } }
    }
    var id = UUID()
    var name = ""
    var kind = Kind.food
    var date = Date()
}

struct EverydayLists: Codable, Equatable, Sendable {
    var todos: [ToDo] = []
    var shopping: [ShoppingItem] = []
    var expiring: [ExpiryItem] = []
    /// The last price paid for each thing, so the next list fills itself in.
    var prices: [String: Double] = [:]
    /// Optional, so lists saved before this still open.
    var classes: [ClassTime]?
    var termStart: Date?, termEnd: Date?
    /// Minutes before each class. `nil` for no reminder.
    var classReminder: Int?

    var open: [ToDo] { todos.filter { $0.doneAt == nil }.sorted { ($0.due ?? .distantFuture, $0.title) < ($1.due ?? .distantFuture, $1.title) } }
    var cartTotal: Double { shopping.reduce(0) { $0 + ($1.price ?? 0) * Double($1.quantity) } }
    var inCartTotal: Double { shopping.filter(\.isInCart).reduce(0) { $0 + ($1.price ?? 0) * Double($1.quantity) } }

    static func key(_ name: String) -> String { name.lowercased().trimmingCharacters(in: .whitespaces) }

    /// "2 milk 4.50" is two milks at $4.50 each.
    static func readItem(_ text: String) -> ShoppingItem {
        var words = text.split(separator: " ").map(String.init), item = ShoppingItem()
        if words.count > 1, let count = words.first.flatMap({ Int($0.lowercased().hasSuffix("x") ? String($0.dropLast()) : $0) }), (1...99).contains(count) { item.quantity = count; words.removeFirst() }
        if words.count > 1, let last = words.last, last.contains(".") || last.hasPrefix("$"), let price = Double(last.replacingOccurrences(of: "$", with: "")), price >= 0 { item.price = price; words.removeLast() }
        item.name = words.joined(separator: " ")
        return item
    }

    /// The course mark so far, from graded work only.
    func courseMark(_ course: String) -> (mark: Double, graded: Double)? {
        let done = todos.filter { $0.course == course && $0.mark != nil && ($0.worth ?? 0) > 0 }, weight = done.reduce(0) { $0 + ($1.worth ?? 0) }
        return weight > 0 ? (done.reduce(0) { $0 + ($1.mark ?? 0) * ($1.worth ?? 0) } / weight, weight) : nil
    }
    /// What's needed on everything left to finish with a mark. `nil` when nothing is left.
    func needed(for goal: Double, in course: String) -> Double? {
        let sofar = courseMark(course), graded = sofar?.graded ?? 0
        return graded < 100 ? (goal * 100 - (sofar?.mark ?? 0) * graded) / (100 - graded) : nil
    }
}

/// On this device only, one file for each account.
@MainActor
final class ListKeeper: ObservableObject {
    static let shared = ListKeeper()
    @Published private(set) var lists = EverydayLists()
    private var account: UUID?

    private static func url(_ account: UUID) -> URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("H2Lists-\(account.uuidString).json") }

    func open(_ id: UUID?) {
        guard id != account else { return }
        account = id
        lists = id.flatMap { try? Data(contentsOf: Self.url($0)) }.flatMap { try? JSONDecoder().decode(EverydayLists.self, from: $0) } ?? EverydayLists()
        share()
    }

    func change(_ edit: (inout EverydayLists) -> Void) {
        guard let account else { return }
        edit(&lists)
        if let data = try? JSONEncoder().encode(lists) { try? data.write(to: Self.url(account), options: .atomic) }
        share()
        Task { await Self.remind(lists) }
    }

    private func share() {
        SharedBuddy.save(lists: Self.words(lists))
        SharedBuddy.save(classes: lists.week.map { ["name": $0.name, "room": $0.room, "weekday": $0.weekday, "start": $0.start, "end": $0.end] }, from: lists.termStart, until: lists.termEnd)
    }

    /// The next few things for the widget: to-dos first, then what expires within a week, then the shopping list.
    static func words(_ lists: EverydayLists, now: Date = Date(), calendar: Calendar = .current) -> [[String: Any]] {
        var found: [[String: Any]] = lists.open.prefix(4).map { item in ["kind": item.isSchool ? "school" : "todo", "title": item.title, "date": item.due?.timeIntervalSince1970 ?? 0] }
        let week = now.addingTimeInterval(7 * 86_400)
        found += lists.expiring.filter { $0.date > calendar.startOfDay(for: now) && $0.date < week }.sorted { $0.date < $1.date }.prefix(2).map { ["kind": "expiry", "title": $0.name, "date": $0.date.timeIntervalSince1970] }
        let left = lists.shopping.filter { !$0.isInCart }.count
        if left > 0 { found.append(["kind": "shop", "title": "\(left)", "date": 0]) }
        return found
    }

    static func erase(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
        if shared.account == id { (shared.account, shared.lists) = (nil, EverydayLists()); shared.share(); Task { await remind(EverydayLists()) } }
    }

    /// The soonest 20, because an iPhone holds 64 for the whole app.
    static func reminders(_ lists: EverydayLists, now: Date = Date(), calendar: Calendar = .current) -> [(id: String, title: String, body: String, date: Date)] {
        let work = lists.open.compactMap { item -> (id: String, title: String, body: String, date: Date)? in
            guard let due = item.due, let before = item.remindBefore else { return nil }
            return ("todo_\(item.id.uuidString)", item.title, item.course, due.addingTimeInterval(-Double(before) * 60))
        }
        let expiring = lists.expiring.flatMap { item in
            item.kind.daysBefore.compactMap { days -> (id: String, title: String, body: String, date: Date)? in
                guard let day = calendar.date(byAdding: .day, value: -days, to: item.date), let date = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day) else { return nil }
                return ("expiry_\(item.id.uuidString)_\(days)", item.name, days == 0 ? "Expires today" : "Expires in \(days) day\(days == 1 ? "" : "s")", date)
            }
        }
        let classes = lists.classReminder.map { before in
            lists.upcoming(after: now, count: 14, calendar: calendar).map { next in (id: "class_\(next.item.id.uuidString)", title: next.item.name, body: [ClassTime.clock(next.item.start), next.item.room].filter { !$0.isEmpty }.joined(separator: " · "), date: next.date.addingTimeInterval(-Double(before) * 60)) }
        } ?? []
        return Array((work + expiring + classes).filter { $0.date > now }.sorted { $0.date < $1.date }.prefix(20))
    }

    static func remind(_ lists: EverydayLists) async {
        let center = UNUserNotificationCenter.current(), prefix = "h2_list_"
        center.removePendingNotificationRequests(withIdentifiers: await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) })
        for item in reminders(lists) {
            let content = UNMutableNotificationContent()
            (content.title, content.body, content.sound) = (item.title, H2L10n.t(item.body, language: H2L10n.currentLanguage), .default)
            content.userInfo = ["deepLink": "budgetapp://tool/lists"]
            try? await center.add(UNNotificationRequest(identifier: prefix + item.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.date), repeats: false)))
        }
    }
}

// MARK: - Screens

struct ListsView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var keeper = ListKeeper.shared
    @AppStorage("h2_lists_tab_v1") private var tab = "todo"
    @State private var editing: ToDo?
    @State private var expiring: ExpiryItem?
    @State private var item: ShoppingItem?
    @State private var newThing = ""
    @State private var isPaying = false
    @State private var goal = 80.0

    var body: some View {
        ToolPage(title: "School & Lists") {
            PillPicker(selection: $tab, options: [("todo", store.l("To-do")), ("school", store.l("School")), ("shop", store.l("Shopping")), ("expiry", store.l("Expiry"))]).padding(.horizontal)
            switch tab {
            case "school": school
            case "shop": shopping
            case "expiry": expiry
            default: todos(keeper.lists.open.filter { !$0.isSchool }, school: false)
            }
        }
        .onAppear { keeper.open(store.activeProfileId) }
        .sheet(item: $editing) { ToDoEditor(item: $0).h2Sheet(store) }
        .sheet(item: $expiring) { ExpiryEditor(item: $0).h2Sheet(store) }
        .sheet(item: $item) { ShoppingEditor(item: $0).h2Sheet(store) }
        .confirmationDialog(store.l("Done shopping?"), isPresented: $isPaying, titleVisibility: .visible) {
            Button("\(store.l("Log")) \(money(keeper.lists.inCartTotal))") { finishShopping(logging: true) }
            Button(store.l("Just clear what's in the cart")) { finishShopping(logging: false) }
            Button(store.l("Cancel"), role: .cancel) {}
        }
    }

    private func money(_ amount: Double) -> String { amount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier) }

    @ViewBuilder private func todos(_ open: [ToDo], school: Bool) -> some View {
        HalalCard {
            CardHeader(school ? "Coming up" : "To-do", systemImage: school ? "graduationcap.fill" : "checklist") { editing = ToDo(isSchool: school) }
            if open.isEmpty { Text(store.l(school ? "Add your tests and assignments, and BUDget reminds you in time." : "Nothing to do. Enjoy it.")).font(.subheadline).foregroundStyle(.secondary) }
            ForEach(open) { row($0) }
            if !school { BringDataButton() }
        }
        let done = keeper.lists.todos.filter { $0.doneAt != nil && $0.isSchool == school }.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
        if !done.isEmpty { HalalCard { Text(store.l("Done")).h2Heading(); ForEach(done.prefix(12)) { row($0) } } }
    }

    private func row(_ item: ToDo) -> some View {
        HStack(spacing: 14) {
            Button {
                keeper.change { lists in if let index = lists.todos.firstIndex(where: { $0.id == item.id }) { lists.todos[index].doneAt = item.doneAt == nil ? Date() : nil } }
                if item.doneAt == nil { H2Haptic.success(); BuddyReactor.shared.feel(.done) } else { H2Haptic.tap() }
            } label: { Image(systemName: item.doneAt == nil ? "circle" : "checkmark.circle.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(item.doneAt == nil ? H2Theme.primaryText.opacity(0.4) : .green).frame(width: 44, height: 44) }
                .accessibilityLabel(store.l(item.doneAt == nil ? "Mark as done" : "Not done"))
            Button { editing = item } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.headline).strikethrough(item.doneAt != nil).multilineTextAlignment(.leading)
                        let parts = [item.course, item.worth.map { "\($0.formatted())%" } ?? "", item.due.map { $0.formatted(.dateTime.weekday().month().day().hour().minute().locale(store.activeAppLocale)) } ?? ""].filter { !$0.isEmpty }
                        if !parts.isEmpty { Text(parts.joined(separator: " · ")).font(.caption).foregroundStyle(item.doneAt == nil && (item.due ?? .distantFuture) < Date() ? .orange : .secondary) }
                    }
                    Spacer()
                    if let mark = item.mark { Text("\(mark.formatted())%").font(.headline) }
                }
                .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var school: some View {
        ClassesCard()
        todos(keeper.lists.open.filter(\.isSchool), school: true)
        let courses = Set(keeper.lists.todos.filter(\.isSchool).map(\.course)).subtracting([""]).sorted()
        if !courses.isEmpty {
            HalalCard {
                Text(store.l("Marks")).h2Heading()
                Stepper("\(store.l("I want to finish with")) \(Int(goal))%", value: $goal, in: 50...100, step: 5).font(.headline)
                ForEach(courses, id: \.self) { course in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(course).font(.headline)
                            if let needed = keeper.lists.needed(for: goal, in: course) {
                                Text(needed > 100 ? store.l("That goal is out of reach now. Aim for your best.") : needed <= 0 ? store.l("You already have it!") : "\(store.l("You need")) \(Int(needed.rounded(.up)))% \(store.l("on what's left"))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(keeper.lists.courseMark(course).map { "\($0.mark.formatted(.number.precision(.fractionLength(0...1))))%" } ?? "—").font(.system(.title2, design: .rounded, weight: .heavy))
                    }
                }
            }
        }
    }

    @ViewBuilder private var shopping: some View {
        let lists = keeper.lists
        BuddyHero(label: "This trip", amount: money(lists.cartTotal), note: "\(lists.shopping.count) \(store.l("on the list"))", place: .receipt, isShort: false)
        HalalCard {
            HStack {
                TextField(store.l("2 milk 4.50"), text: $newThing).font(.headline).onSubmit(add).submitLabel(.next)
                Button(action: add) { Image(systemName: "plus.circle.fill").font(.system(size: 32)) }.buttonStyle(.plain).disabled(newThing.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityLabel(store.l("Add"))
            }
            ForEach(lists.shopping.sorted { ($0.isInCart ? 1 : 0, $0.store, $0.name) < ($1.isInCart ? 1 : 0, $1.store, $1.name) }) { thing in
                HStack(spacing: 14) {
                    Button { keeper.change { lists in if let index = lists.shopping.firstIndex(where: { $0.id == thing.id }) { lists.shopping[index].isInCart.toggle() } }; H2Haptic.tap() } label: { Image(systemName: thing.isInCart ? "cart.fill.badge.plus" : "circle").font(.system(size: 26, weight: .semibold)).foregroundStyle(thing.isInCart ? .green : H2Theme.primaryText.opacity(0.4)).frame(width: 44, height: 44) }.accessibilityLabel(store.l(thing.isInCart ? "In the cart" : "Not in the cart"))
                    Button { item = thing } label: {
                        HStack {
                            VStack(alignment: .leading) { Text(thing.quantity > 1 ? "\(thing.quantity) × \(thing.name)" : thing.name).font(.headline).strikethrough(thing.isInCart); if !thing.store.isEmpty { Text(thing.store).font(.caption).foregroundStyle(.secondary) } }
                            Spacer()
                            Text(thing.price.map { money($0 * Double(thing.quantity)) } ?? "").font(.headline)
                        }
                        .contentShape(.rect)
                    }
                }
                .buttonStyle(.plain)
            }
            if lists.shopping.contains(where: \.isInCart) {
                Button { isPaying = true } label: { Text("\(store.l("Done shopping")) · \(money(lists.inCartTotal))").font(.system(.title3, design: .rounded, weight: .heavy)).frame(maxWidth: .infinity, minHeight: 52) }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).tint(store.activeAccent.primary)
            }
            Text(store.l("Prices are before tax. BUDget remembers the last price for next time.")).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var expiry: some View {
        HalalCard {
            CardHeader("Expiring", systemImage: "hourglass") { expiring = ExpiryItem() }
            if keeper.lists.expiring.isEmpty { Text(store.l("Food, passports, gift cards, medicine. Add the date and get a reminder in time.")).font(.subheadline).foregroundStyle(.secondary) }
            ForEach(keeper.lists.expiring.sorted { $0.date < $1.date }) { thing in
                let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: thing.date)).day ?? 0
                Button { expiring = thing } label: {
                    HStack(spacing: 14) {
                        Image(systemName: thing.kind.icon).font(.title3).frame(width: 44, height: 44).background(H2Theme.primaryText.opacity(0.1), in: .circle)
                        VStack(alignment: .leading) { Text(thing.name).font(.headline); Text(thing.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        Text(days < 0 ? store.l("Expired") : days == 0 ? store.l("Today") : "\(days) \(store.l("days"))").font(.system(.headline, design: .rounded, weight: .heavy)).foregroundStyle(days <= 3 ? .orange : H2Theme.primaryText)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func add() {
        var thing = EverydayLists.readItem(newThing)
        guard !thing.name.isEmpty else { return }
        keeper.change { lists in
            thing.price = thing.price ?? lists.prices[EverydayLists.key(thing.name)]
            lists.shopping.append(thing)
        }
        newThing = ""
        H2Haptic.tap()
    }

    private func finishShopping(logging: Bool) {
        let bought = keeper.lists.shopping.filter(\.isInCart), total = keeper.lists.inCartTotal
        if logging, total > 0, let category = store.categories.first(where: { $0.name.localizedCaseInsensitiveContains("grocer") }) ?? store.categories.first {
            store.addTransaction(AppTransaction(title: bought.first { !$0.store.isEmpty }?.store ?? store.l("Shopping"), amount: total, type: .expense, categoryId: category.id, date: Date(), notes: bought.map(\.name).joined(separator: ", ")))
        }
        keeper.change { lists in
            for thing in bought { if let price = thing.price { lists.prices[EverydayLists.key(thing.name)] = price } }
            lists.shopping.removeAll(where: \.isInCart)
        }
        H2Haptic.success()
    }
}

private struct ToDoEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var item: ToDo
    @State private var hasDate = false
    @State private var worth = ""
    @State private var mark = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("What is it?"), text: $item.title)
                    if item.isSchool { TextField(store.l("Course"), text: $item.course) }
                    Toggle(store.l("Due date"), isOn: $hasDate)
                    if hasDate {
                        DatePicker(store.l("Due"), selection: Binding(get: { item.due ?? Date().addingTimeInterval(86_400) }, set: { item.due = $0 }))
                        Picker(store.l("Remind me"), selection: $item.remindBefore) {
                            Text(store.l("Never")).tag(Int?.none)
                            ForEach([(0, "At the time"), (60, "1 hour before"), (1_440, "1 day before"), (4_320, "3 days before"), (10_080, "1 week before")], id: \.0) { Text(store.l($0.1)).tag(Int?.some($0.0)) }
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if item.isSchool {
                    Section {
                        TextField(store.l("Worth (% of the course)"), text: $worth)
                        TextField(store.l("My mark (%)"), text: $mark)
                    }
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                if ListKeeper.shared.lists.todos.contains(where: { $0.id == item.id }) {
                    Button(store.l("Delete"), role: .destructive) { ListKeeper.shared.change { $0.todos.removeAll { $0.id == item.id } }; dismiss() }.listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: item.isSchool ? "School work" : "To-do", canSave: !item.title.trimmingCharacters(in: .whitespaces).isEmpty) {
                item.due = hasDate ? item.due ?? Date().addingTimeInterval(86_400) : nil
                if !hasDate { item.remindBefore = nil }
                func percent(_ text: String) -> Double? { Double(text.replacingOccurrences(of: ",", with: ".")).flatMap { (0...200).contains($0) ? $0 : nil } }
                (item.worth, item.mark) = (percent(worth), percent(mark))
                ListKeeper.shared.change { lists in if let index = lists.todos.firstIndex(where: { $0.id == item.id }) { lists.todos[index] = item } else { lists.todos.append(item) } }
                if item.remindBefore != nil { Task { _ = await NotificationAndSecurityService.requestNotificationPermission(); await ListKeeper.remind(ListKeeper.shared.lists) } }
                H2Haptic.success()
                dismiss()
            }
        }
        .onAppear { (hasDate, worth, mark) = (item.due != nil, item.worth?.formatted(.number.grouping(.never)) ?? "", item.mark?.formatted(.number.grouping(.never)) ?? "") }
    }
}

private struct ShoppingEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var item: ShoppingItem
    @State private var price = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("What is it?"), text: $item.name)
                    Stepper("\(store.l("How many")): \(item.quantity)", value: $item.quantity, in: 1...99)
                    TextField(store.l("Price for one"), text: $price)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    TextField(store.l("Store"), text: $item.store)
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Button(store.l("Delete"), role: .destructive) { ListKeeper.shared.change { $0.shopping.removeAll { $0.id == item.id } }; dismiss() }.listRowBackground(H2Theme.obsidianSurface)
            }
            .h2Editor(store, title: "Shopping", canSave: !item.name.isEmpty) {
                item.price = Double(price.replacingOccurrences(of: ",", with: ".")).flatMap { $0 >= 0 ? $0 : nil }
                ListKeeper.shared.change { lists in if let index = lists.shopping.firstIndex(where: { $0.id == item.id }) { lists.shopping[index] = item } }
                H2Haptic.success()
                dismiss()
            }
        }
        .onAppear { price = item.price.map { String(format: "%.2f", $0) } ?? "" }
    }
}

private struct ExpiryEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var item: ExpiryItem

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("What is it?"), text: $item.name)
                    Picker(store.l("Type"), selection: $item.kind) { ForEach(ExpiryItem.Kind.allCases) { Label(store.l($0.title), systemImage: $0.icon).tag($0) } }
                    DatePicker(store.l("Expires"), selection: $item.date, displayedComponents: .date)
                } footer: { Text("\(store.l("Reminds you this many days before:")) \(item.kind.daysBefore.map(String.init).joined(separator: ", "))") }
                .listRowBackground(H2Theme.obsidianSurface)
                if ListKeeper.shared.lists.expiring.contains(where: { $0.id == item.id }) {
                    Button(store.l("Delete"), role: .destructive) { ListKeeper.shared.change { $0.expiring.removeAll { $0.id == item.id } }; dismiss() }.listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Expiry", canSave: !item.name.trimmingCharacters(in: .whitespaces).isEmpty) {
                ListKeeper.shared.change { lists in if let index = lists.expiring.firstIndex(where: { $0.id == item.id }) { lists.expiring[index] = item } else { lists.expiring.append(item) } }
                Task { _ = await NotificationAndSecurityService.requestNotificationPermission(); await ListKeeper.remind(ListKeeper.shared.lists) }
                H2Haptic.success()
                dismiss()
            }
        }
    }
}
