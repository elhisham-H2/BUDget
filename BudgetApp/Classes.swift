import PhotosUI
import SwiftUI
import Vision

/// One class that comes back every week.
struct ClassTime: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name = ""
    var code = ""
    var room = ""
    var teacher = ""
    /// 1 is Sunday, the same as Calendar.
    var weekday = 2
    /// Minutes after midnight.
    var start = 9 * 60
    var end = 10 * 60

    func next(after now: Date, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(after: now, matching: DateComponents(hour: start / 60, minute: start % 60, weekday: weekday), matchingPolicy: .nextTime)
    }
    static func clock(_ minutes: Int) -> String {
        (Calendar.current.date(bySettingHour: minutes / 60 % 24, minute: minutes % 60, second: 0, of: Date()) ?? Date()).formatted(date: .omitted, time: .shortened)
    }
}

/// Reads a timetable from a picture: a day, then a time, a course & a room for each class.
enum ClassReader {
    static let days = [["sunday"], ["monday"], ["tuesday"], ["wednesday"], ["thursday"], ["friday"], ["saturday"]]

    static func read(_ lines: [String]) -> [ClassTime] {
        var found: [ClassTime] = [], day: Int?
        for line in lines.map({ $0.trimmingCharacters(in: .whitespaces) }) where !line.isEmpty {
            let small = line.lowercased()
            if let index = days.firstIndex(where: { small.hasPrefix($0[0]) }) { day = index + 1; if small.count < 14 { continue } }
            if let match = line.firstMatch(of: #/(\d{1,2})[:.](\d{2})\s*([AaPp]\.?[Mm])?\.?\s*(?:-|–|—|~|to)\s*(\d{1,2})[:.](\d{2})\s*([AaPp]\.?[Mm])?/#), let day {
                let last = match.output.6.map { String($0) }
                let end = minutes(Int(match.output.4) ?? 0, Int(match.output.5) ?? 0, last)
                var start = minutes(Int(match.output.1) ?? 0, Int(match.output.2) ?? 0, match.output.3.map { String($0) } ?? last)
                // "11:00 – 1:00 PM" starts in the morning.
                if start >= end { start -= 720 }
                guard start >= 0, end > start else { continue }
                found.append(ClassTime(code: code(String(line[match.range.upperBound...])) ?? "", weekday: day, start: start, end: end))
            } else if !found.isEmpty, day != nil {
                let index = found.count - 1
                if small.hasPrefix("room") || small.contains("prof") {
                    if let room = line.firstMatch(of: #/[Rr]oom:?\s*([A-Za-z0-9][A-Za-z0-9\-]*)/#) { found[index].room = String(room.output.1) }
                    if let teacher = line.firstMatch(of: #/(?:[Pp]rof(?:essor)?|[Dd]r)\.?\s+(.+)/#) { found[index].teacher = String(teacher.output.1) }
                } else if found[index].name.isEmpty { found[index].name = line } else if found[index].code.isEmpty, let code = code(line) { found[index].code = code }
            }
        }
        for index in found.indices where found[index].name.isEmpty { found[index].name = found[index].code }
        return found.filter { !$0.name.isEmpty }
    }

    private static func code(_ text: String) -> String? { text.firstMatch(of: #/[A-Z]{2,5}\s?\d{3,6}[A-Z]{0,3}/#).map { String($0.output) } }
    private static func minutes(_ hour: Int, _ minute: Int, _ half: String?) -> Int {
        guard let half = half?.lowercased() else { return hour * 60 + minute }
        return (hour % 12 + (half.hasPrefix("p") ? 12 : 0)) * 60 + minute
    }

    /// Top to bottom, the way it looks in the picture. Nothing leaves the device.
    static func lines(in data: Data) async -> [String] {
        await Task.detached {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            try? VNImageRequestHandler(data: data).perform([request])
            var rows: [(y: CGFloat, height: CGFloat, parts: [(x: CGFloat, text: String)])] = []
            for item in (request.results ?? []).sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
                guard let text = item.topCandidates(1).first?.string else { continue }
                let box = item.boundingBox
                if let last = rows.last, abs(last.y - box.midY) < last.height * 0.5 { rows[rows.count - 1].parts.append((box.minX, text)) } else { rows.append((box.midY, box.height, [(box.minX, text)])) }
            }
            return rows.map { $0.parts.sorted { $0.x < $1.x }.map { $0.text }.joined(separator: " ") }
        }.value
    }
}

extension EverydayLists {
    var week: [ClassTime] { (classes ?? []).sorted { ($0.weekday, $0.start) < ($1.weekday, $1.start) } }

    /// The next few classes with their real dates. Stops once the term is over.
    func upcoming(after now: Date, count: Int, calendar: Calendar = .current) -> [(item: ClassTime, date: Date)] {
        let soon = (classes ?? []).compactMap { item in item.next(after: now, calendar: calendar).map { (item: item, date: $0) } }
        let from = termStart.map { calendar.startOfDay(for: $0) } ?? .distantPast, until = termEnd.map { calendar.startOfDay(for: $0).addingTimeInterval(86_400) } ?? .distantFuture
        return Array(soon.filter { $0.date >= from && $0.date < until }.sorted { $0.date < $1.date }.prefix(count))
    }
}

struct ClassesCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var keeper = ListKeeper.shared
    @State private var editing: ClassTime?
    @State private var pick: PhotosPickerItem?
    @State private var found: [ClassTime] = []
    @State private var isReading = false
    @State private var problem = false
    @State private var isSetting = false

    var body: some View {
        let lists = keeper.lists, today = Calendar.current.component(.weekday, from: Date())
        if let next = lists.upcoming(after: Date(), count: 1).first {
            BuddyHero(label: "\(store.l("Next class")), \(Calendar.current.isDateInToday(next.date) ? ClassTime.clock(next.item.start) : next.date.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(store.activeAppLocale)))", amount: next.item.name, note: [next.item.room, next.item.teacher].filter { !$0.isEmpty }.joined(separator: " · "), place: .plan, isShort: true).padding(.horizontal)
        }
        HalalCard {
            CardHeader("Classes", systemImage: "graduationcap.fill") { editing = ClassTime() }
            if lists.week.isEmpty { Text(store.l("Add your timetable from a picture, and Buddy tells you what's next.")).font(.subheadline).foregroundStyle(.secondary) }
            ForEach(Array(Set(lists.week.map(\.weekday))).sorted(), id: \.self) { day in
                Text(Calendar.current.weekdaySymbols[day - 1]).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(day == today ? .black : H2Theme.primaryText).padding(.horizontal, 14).padding(.vertical, 5).background(day == today ? AnyShapeStyle(BuddyPlace.plan.tint) : AnyShapeStyle(.primary.opacity(0.12)), in: .capsule)
                ForEach(lists.week.filter { $0.weekday == day }) { item in Button { editing = item } label: { row(item) }.buttonStyle(.plain) }
            }
            let photoLabel = store.l(isReading ? "Reading…" : "Add from a picture")
            PhotosPicker(selection: $pick, matching: .images) { Label(photoLabel, systemImage: "photo.on.rectangle").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }.disabled(isReading)
            if problem { Text(store.l("No classes were found in that picture. Pick one with the days, times & courses in a list.")).font(.caption).foregroundStyle(H2Theme.notice) }
            if !lists.week.isEmpty { Button { isSetting = true } label: { Label(store.l("Term dates & reminders"), systemImage: "bell.fill").font(.subheadline.bold()).frame(minHeight: 44) }.buttonStyle(.plain) }
        }
        .sheet(item: $editing) { ClassEditor(item: $0).h2Sheet(store) }
        .sheet(isPresented: Binding(get: { !found.isEmpty }, set: { if !$0 { found = [] } })) { review.h2Sheet(store) }
        .sheet(isPresented: $isSetting) { TermSettings().h2Sheet(store) }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task {
                (isReading, problem) = (true, false)
                if let data = try? await item.loadTransferable(type: Data.self) { found = ClassReader.read(await ClassReader.lines(in: data)) }
                (isReading, problem, pick) = (false, found.isEmpty, nil)
            }
        }
    }

    private func row(_ item: ClassTime) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .trailing) { Text(ClassTime.clock(item.start)).font(.system(size: 14, weight: .heavy, design: .rounded)); Text(ClassTime.clock(item.end)).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.secondary) }.frame(width: 74, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.system(size: 17, weight: .heavy, design: .rounded))
                Text([item.code, item.room, item.teacher].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 48).contentShape(.rect).accessibilityElement(children: .combine)
    }

    private var review: some View {
        ToolPage(title: "Found") {
            HalalCard {
                Text("\(found.count) \(store.l("classes"))").h2Heading()
                ForEach(found) { item in VStack(alignment: .leading, spacing: 4) { Text(Calendar.current.weekdaySymbols[item.weekday - 1]).font(.caption.bold()).foregroundStyle(.secondary); row(item) } }
                Button {
                    keeper.change { lists in
                        let mine = lists.classes ?? []
                        lists.classes = mine + found.filter { new in !mine.contains { $0.weekday == new.weekday && $0.start == new.start && $0.name == new.name } }
                    }
                    found = []
                    H2Haptic.success()
                    BuddyReactor.shared.feel(.done)
                } label: { Text(store.l("Add it all")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }.buttonStyle(.borderedProminent).tint(store.activeAccent.primary)
                Text(store.l("Tap a class later to fix anything that was read wrong.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct ClassEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var item: ClassTime

    private func time(_ path: WritableKeyPath<ClassTime, Int>) -> Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: item[keyPath: path] / 60, minute: item[keyPath: path] % 60, second: 0, of: Date()) ?? Date() }, set: { let parts = Calendar.current.dateComponents([.hour, .minute], from: $0); item[keyPath: path] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Class"), text: $item.name)
                    TextField(store.l("Course code"), text: $item.code)
                    TextField(store.l("Room"), text: $item.room)
                    TextField(store.l("Teacher"), text: $item.teacher)
                    Picker(store.l("Day"), selection: $item.weekday) { ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0) } }
                    DatePicker(store.l("Starts"), selection: time(\.start), displayedComponents: .hourAndMinute)
                    DatePicker(store.l("Ends"), selection: time(\.end), displayedComponents: .hourAndMinute)
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if ListKeeper.shared.lists.classes?.contains(where: { $0.id == item.id }) == true {
                    Button(store.l("Delete"), role: .destructive) { ListKeeper.shared.change { $0.classes?.removeAll { $0.id == item.id } }; dismiss() }.listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Class", canSave: !item.name.trimmingCharacters(in: .whitespaces).isEmpty && item.end > item.start) {
                ListKeeper.shared.change { lists in lists.classes = (lists.classes ?? []).filter { $0.id != item.id } + [item] }
                dismiss()
            }
        }
    }
}

private struct TermSettings: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var keeper = ListKeeper.shared

    private func date(_ title: String, _ path: WritableKeyPath<EverydayLists, Date?>) -> some View {
        VStack(alignment: .leading) {
            Toggle(store.l(title), isOn: Binding(get: { keeper.lists[keyPath: path] != nil }, set: { isOn in keeper.change { $0[keyPath: path] = isOn ? Date() : nil } })).font(.headline).tint(store.activeAccent.primary)
            if let day = keeper.lists[keyPath: path] { DatePicker("", selection: Binding(get: { day }, set: { new in keeper.change { $0[keyPath: path] = new } }), displayedComponents: .date).labelsHidden() }
        }
    }

    var body: some View {
        ToolPage(title: "Classes") {
            HalalCard {
                date("First day of classes", \.termStart)
                date("Last day of classes", \.termEnd)
                Picker(store.l("Remind me"), selection: Binding(get: { keeper.lists.classReminder ?? -1 }, set: { minutes in
                    keeper.change { $0.classReminder = minutes < 0 ? nil : minutes }
                    if minutes >= 0 { Task { _ = await NotificationAndSecurityService.requestNotificationPermission() } }
                })) {
                    ForEach([(-1, "Never"), (10, "10 minutes before"), (30, "30 minutes before"), (60, "1 hour before"), (90, "90 minutes before")], id: \.0) { Text(store.l($0.1)).tag($0.0) }
                }
                Text(store.l("Reminders are set a week ahead. Open BUDget once a week to keep them going.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
