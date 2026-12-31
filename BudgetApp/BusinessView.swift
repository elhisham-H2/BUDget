import Combine
import PhotosUI
import SwiftUI
import UserNotifications

/// Someone who asked for help, from the first message to getting paid.
struct ClientRequest: Identifiable, Codable, Equatable, Sendable {
    enum Stage: String, Codable, CaseIterable, Identifiable, Sendable {
        case new, quoted, doing, done, paid
        var id: String { rawValue }
        var title: String { switch self { case .new: "New"; case .quoted: "Quoted"; case .doing: "In progress"; case .done: "Done, not paid"; case .paid: "Paid" } }
        var tint: Color { switch self { case .new: H2Theme.pop(BuddyPlace.travel.tint); case .quoted: BuddyPlace.plan.tint; case .doing: BuddyPlace.birthday.tint; case .done: BuddyPlace.bill.tint; case .paid: BuddyPlace.grow.tint } }
        var next: Stage? { switch self { case .new: .quoted; case .quoted: .doing; case .doing: .done; case .done: .paid; case .paid: nil } }
    }
    var id = UUID()
    var name = ""
    /// Their Instagram name, without the @.
    var handle = ""
    var need = ""
    var price: Double?
    var due: Date?
    var stage = Stage.new
    var askedAt = Date()
    var paidAt: Date?
}

struct SavedReply: Identifiable, Codable, Equatable, Sendable { var id = UUID(); var title = "", text = "" }

struct BusinessData: Codable, Equatable, Sendable {
    var name = ""
    var handle = ""
    var link = ""
    var requests: [ClientRequest] = []
    var replies: [SavedReply] = [
        SavedReply(title: "Thanks for asking", text: "Hey {name}! Thanks for reaching out. Tell me a bit more: what do you need, and by when?"),
        SavedReply(title: "Send a price", text: "Hey {name}! I can do that for {price}. Want me to get started?"),
        SavedReply(title: "It's done", text: "Hey {name}, it's ready! Take a look and tell me if you want anything changed."),
        SavedReply(title: "Friendly payment reminder", text: "Hey {name}, hope it's all working well! Whenever you have a minute, the total is {price}. Thank you!")
    ]

    var open: [ClientRequest] { requests.filter { $0.stage != .paid }.sorted { ($0.due ?? .distantFuture, $0.askedAt) < ($1.due ?? .distantFuture, $1.askedAt) } }
    var owed: Double { requests.filter { $0.stage == .done }.reduce(0) { $0 + ($1.price ?? 0) } }
    func earned(in month: Date, calendar: Calendar = .current) -> Double {
        requests.filter { $0.paidAt.map { calendar.isDate($0, equalTo: month, toGranularity: .month) } ?? false }.reduce(0) { $0 + ($1.price ?? 0) }
    }

    /// "@name", a pasted profile link & plain names all work. Instagram names only use letters, numbers, dots & underscores.
    static func cleanHandle(_ text: String) -> String {
        var name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = name.range(of: "instagram.com/") ?? name.range(of: "ig.me/m/") { name = String(name[range.upperBound...]) }
        name = String(name.drop { $0 == "@" }.prefix { $0 != "/" && $0 != "?" })
        return String(name.filter { ($0.isASCII && $0.isLetter) || ($0.isASCII && $0.isNumber) || $0 == "." || $0 == "_" }.prefix(30))
    }
    static func profile(_ handle: String) -> URL? { handle.isEmpty ? nil : URL(string: "https://www.instagram.com/\(handle)/") }
    /// Instagram's own short link that opens a new message.
    static func message(_ handle: String) -> URL? { handle.isEmpty ? nil : URL(string: "https://ig.me/m/\(handle)") }
    static func fill(_ text: String, name: String, price: String?) -> String {
        let first = name.split(separator: " ").first.map(String.init) ?? ""
        return text.replacingOccurrences(of: " {name}", with: first.isEmpty ? "" : " \(first)").replacingOccurrences(of: "{name}", with: first).replacingOccurrences(of: "{price}", with: price ?? "…")
    }
}

/// Other people's names & messages, so it stays on this device & never syncs.
@MainActor
final class BusinessKeeper: ObservableObject {
    static let shared = BusinessKeeper()
    @Published private(set) var data = BusinessData()
    private var account: UUID?
    private static func url(_ account: UUID) -> URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("H2Business-\(account.uuidString).json") }

    func open(_ id: UUID?) {
        guard id != account else { return }
        account = id
        data = id.flatMap { try? Data(contentsOf: Self.url($0)) }.flatMap { try? JSONDecoder().decode(BusinessData.self, from: $0) } ?? BusinessData()
    }
    func change(_ edit: (inout BusinessData) -> Void) {
        guard let account else { return }
        edit(&data)
        if let saved = try? JSONEncoder().encode(data) { try? saved.write(to: Self.url(account), options: [.atomic, .completeFileProtectionUnlessOpen]) }
        Task { await Self.remind(data) }
    }
    static func erase(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
        if shared.account == id { (shared.account, shared.data) = (nil, BusinessData()); Task { await remind(BusinessData()) } }
    }
    /// The evening before something's due. It says how many, never who.
    private static func remind(_ data: BusinessData) async {
        let center = UNUserNotificationCenter.current(), prefix = "h2_client_"
        center.removePendingNotificationRequests(withIdentifiers: await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) })
        let calendar = Calendar.current
        let days = Dictionary(grouping: data.open.filter { $0.stage != .done }.compactMap(\.due)) { calendar.startOfDay(for: $0) }
        for (day, due) in days.sorted(by: { $0.key < $1.key }).prefix(6) {
            guard let before = calendar.date(byAdding: .day, value: -1, to: day), let at = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: before), at > Date() else { continue }
            let content = UNMutableNotificationContent()
            (content.title, content.body, content.sound) = (H2L10n.t("My Business", language: H2L10n.currentLanguage), "\(H2L10n.t("Due tomorrow", language: H2L10n.currentLanguage)): \(due.count)", .default)
            content.userInfo = ["deepLink": "budgetapp://tool/business"]
            try? await center.add(UNNotificationRequest(identifier: prefix + String(Int(day.timeIntervalSince1970)), content: content, trigger: UNCalendarNotificationTrigger(dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at), repeats: false)))
        }
    }
}

struct BusinessView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var keeper = BusinessKeeper.shared
    @Environment(\.openURL) private var openURL
    @State private var editing: ClientRequest?
    @State private var reply: SavedReply?
    @State private var isSetting = false
    @State private var isSharing = false
    @State private var showsPaid = false
    @State private var pick: PhotosPickerItem?
    @State private var isReading = false

    private func money(_ amount: Double) -> String { amount.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier) }

    var body: some View {
        let data = keeper.data
        ToolPage(title: "My Business") {
            BuddyHero(label: data.name.isEmpty ? store.l("Earned this month") : "\(data.name) · \(store.l("Earned this month"))", amount: money(data.earned(in: Date())), note: "\(data.open.filter { $0.stage != .done }.count) \(store.l("open requests"))\(data.owed > 0 ? " · \(money(data.owed)) \(store.l("to collect"))" : "")", place: .talk, isShort: true).padding(.horizontal)
            instagram(data)
            requests(data)
            HalalCard {
                CardHeader("Quick replies", systemImage: "text.bubble.fill") { reply = SavedReply() }
                Text(store.l("Tap one to copy it, then paste it in Instagram.")).font(.caption).foregroundStyle(.secondary)
                ForEach(data.replies) { item in
                    HStack {
                        Button { copy(BusinessData.fill(item.text, name: "", price: nil)) } label: { VStack(alignment: .leading, spacing: 2) { Text(store.l(item.title)).font(.headline); Text(item.text).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading) }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(.rect) }
                        Button { reply = item } label: { Image(systemName: "pencil").font(.headline).frame(width: 44, height: 44) }.accessibilityLabel(store.l("Edit"))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(store.l("Clients & messages stay on this device. BUDget doesn't sign in to Instagram or read your messages.")).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 34)
        }
        .onAppear { keeper.open(store.activeProfileId) }
        .sheet(item: $editing) { ClientEditor(item: $0, copy: copy).h2Sheet(store) }
        .sheet(item: $reply) { ReplyEditor(item: $0).h2Sheet(store) }
        .sheet(isPresented: $isSetting) { BusinessSettings().h2Sheet(store) }
        .sheet(isPresented: $isSharing) { AskMeCard().h2Sheet(store) }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task {
                isReading = true
                let lines = (try? await item.loadTransferable(type: Data.self)).map { data in Task { await ClassReader.lines(in: data) } }
                let words = await lines?.value ?? []
                (isReading, pick) = (false, nil)
                editing = ClientRequest(need: words.joined(separator: "\n"))
            }
        }
    }

    private func instagram(_ data: BusinessData) -> some View {
        HalalCard {
            HStack { Text("Instagram").h2Heading(); Spacer(); Button { isSetting = true } label: { Text(store.l(data.handle.isEmpty ? "Set up" : "Edit")).font(.subheadline.bold()).frame(minHeight: 44) }.buttonStyle(.plain) }
            if data.handle.isEmpty {
                Text(store.l("Add your Instagram name to open your page & messages, and to make a code people can scan to ask you for help.")).font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("@\(data.handle)").font(.system(size: 24, weight: .heavy, design: .rounded))
                HStack(spacing: 10) {
                    big("My page", "person.crop.circle.fill", BuddyPlace.bill.tint) { if let url = BusinessData.profile(data.handle) { openURL(url) } }
                    big("Messages", "paperplane.fill", BuddyPlace.plan.tint) { if let url = URL(string: "https://www.instagram.com/direct/inbox/") { openURL(url) } }
                    big("Ask me", "qrcode", BuddyPlace.grow.tint) { isSharing = true }
                }
            }
        }
    }

    private func big(_ title: String, _ icon: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { VStack(spacing: 6) { Image(systemName: icon).font(.system(size: 24, weight: .bold)); Text(store.l(title)).font(.system(size: 14, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7) }.foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 78).background(tint, in: .rect(cornerRadius: 24, style: .continuous)) }.buttonStyle(.h2Press)
    }

    private func requests(_ data: BusinessData) -> some View {
        HalalCard {
            CardHeader("Requests", systemImage: "tray.full.fill") { editing = ClientRequest() }
            if data.open.isEmpty { Text(store.l("When someone asks for help, add them here so nobody's forgotten.")).font(.subheadline).foregroundStyle(.secondary) }
            ForEach(showsPaid ? data.requests.sorted { $0.askedAt > $1.askedAt } : data.open) { row($0) }
            let screenshotLabel = store.l(isReading ? "Reading…" : "Add from a screenshot of a message")
            PhotosPicker(selection: $pick, matching: .images) { Label(screenshotLabel, systemImage: "photo.on.rectangle").font(.headline).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }.disabled(isReading)
            if data.requests.contains(where: { $0.stage == .paid }) { Button(store.l(showsPaid ? "Hide paid" : "Show everyone")) { withAnimation { showsPaid.toggle() } }.font(.subheadline.bold()).frame(minHeight: 44).buttonStyle(.plain) }
        }
    }

    private func row(_ item: ClientRequest) -> some View {
        HStack(spacing: 12) {
            Button { editing = item } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name.isEmpty ? (item.handle.isEmpty ? store.l("Someone") : "@\(item.handle)") : item.name).font(.system(size: 17, weight: .heavy, design: .rounded))
                    Text(item.need).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                    HStack(spacing: 8) {
                        Text(store.l(item.stage.title)).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.black).padding(.horizontal, 10).padding(.vertical, 3).background(item.stage.tint, in: .capsule)
                        if let price = item.price { Text(money(price)).font(.caption.bold()) }
                        if let due = item.due, item.stage != .paid { Text(due.formatted(.dateTime.month(.abbreviated).day().locale(store.activeAppLocale))).font(.caption.bold()).foregroundStyle(due < Date() ? .orange : .secondary) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            if let next = item.stage.next {
                Button { move(item, to: next) } label: { Image(systemName: next == .paid ? "dollarsign" : "arrow.right").font(.system(size: 17, weight: .heavy)).foregroundStyle(.black).frame(width: 44, height: 44).background(next.tint, in: .circle) }.accessibilityLabel(store.l(next.title))
            }
        }
        .buttonStyle(.plain).frame(minHeight: 64)
    }

    private func move(_ item: ClientRequest, to stage: ClientRequest.Stage) {
        // Getting paid needs an amount, so the income is right.
        if stage == .paid, (item.price ?? 0) <= 0 { editing = item; return }
        keeper.change { data in
            guard let index = data.requests.firstIndex(where: { $0.id == item.id }) else { return }
            data.requests[index].stage = stage
            data.requests[index].paidAt = stage == .paid ? Date() : nil
        }
        if stage == .paid, let price = item.price {
            store.logFromWork(title: keeper.data.name.isEmpty ? store.l("My Business") : keeper.data.name, amount: price, type: .income, date: Date())
        }
        H2Haptic.success()
    }

    private func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        H2Haptic.success()
    }
}

/// A code & link that open a new message to you.
private struct AskMeCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var keeper = BusinessKeeper.shared
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic

    var body: some View {
        let data = keeper.data
        ToolPage(title: "Ask me") {
            if let url = BusinessData.message(data.handle) {
                VStack(spacing: 18) {
                    LivingBuddy(picture: Image(SeasonLook.outfit(icon).buddy), mood: .happy, hasLightFace: SeasonLook.outfit(icon) == .white).frame(height: 130)
                    Text(store.l("Need help? Ask me.")).font(.system(size: 32, weight: .heavy, design: .rounded)).multilineTextAlignment(.center)
                    if let code = QRCode.image(url.absoluteString) { code.interpolation(.none).resizable().scaledToFit().frame(width: 210, height: 210).padding(16).background(.white, in: .rect(cornerRadius: 28, style: .continuous)).accessibilityLabel(store.l("A code that opens a message to you")) }
                    Text("@\(data.handle)").font(.system(size: 22, weight: .heavy, design: .rounded))
                }
                .padding(28).frame(maxWidth: .infinity).background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 40, style: .continuous)).padding(.horizontal)
                HalalCard {
                    ShareLink(item: url) { Label(store.l("Share the link"), systemImage: "square.and.arrow.up").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.borderedProminent).tint(store.activeAccent.primary)
                    Text(store.l("Take a screenshot for your story, or put the link in your bio. It opens a new Instagram message to you.")).font(.caption).foregroundStyle(.secondary)
                }
                if let link = URL(string: data.link), link.scheme == "https" { HalalCard { ShareLink(item: link) { Label(link.host() ?? data.link, systemImage: "link").font(.headline).frame(minHeight: 44) }.buttonStyle(.plain) } }
            }
        }
    }
}

private struct BusinessSettings: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = BusinessKeeper.shared.data.name
    @State private var handle = BusinessKeeper.shared.data.handle
    @State private var link = BusinessKeeper.shared.data.link

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Business name"), text: $name)
                    TextField(store.l("Instagram name"), text: $handle).autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    TextField(store.l("Website or link in bio"), text: $link).autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never).keyboardType(.URL)
                        #endif
                } footer: { Text(store.l("Never your password. BUDget only needs your public name.")) }
                    .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2Editor(store, title: "My Business", canSave: true) {
                let site = link.trimmingCharacters(in: .whitespaces)
                BusinessKeeper.shared.change { ($0.name, $0.handle, $0.link) = (name.trimmingCharacters(in: .whitespaces), BusinessData.cleanHandle(handle), site.isEmpty || site.hasPrefix("https://") ? site : "https://" + site.replacingOccurrences(of: "http://", with: "")) }
                dismiss()
            }
        }
    }
}

private struct ReplyEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var item: SavedReply

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField(store.l("Title"), text: $item.title); TextField(store.l("What to say"), text: $item.text, axis: .vertical).lineLimit(3...10) } footer: { Text(store.l("Write {name} & {price}, and they're filled in from the request.")) }
                    .listRowBackground(H2Theme.obsidianSurface)
                if BusinessKeeper.shared.data.replies.contains(where: { $0.id == item.id }) { Button(store.l("Delete"), role: .destructive) { BusinessKeeper.shared.change { $0.replies.removeAll { $0.id == item.id } }; dismiss() }.listRowBackground(H2Theme.obsidianSurface) }
            }
            .h2Editor(store, title: "Quick reply", canSave: !item.text.isEmpty) {
                if item.title.isEmpty { item.title = String(item.text.prefix(24)) }
                BusinessKeeper.shared.change { data in if let index = data.replies.firstIndex(where: { $0.id == item.id }) { data.replies[index] = item } else { data.replies.append(item) } }
                dismiss()
            }
        }
    }
}

private struct ClientEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State var item: ClientRequest
    let copy: (String) -> Void
    @State private var price = ""
    @State private var hasDate = false

    var body: some View {
        let amount = Double(price.replacingOccurrences(of: ",", with: "."))
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Name"), text: $item.name)
                    TextField(store.l("Instagram name"), text: $item.handle).autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    TextField(store.l("What do they need?"), text: $item.need, axis: .vertical).lineLimit(2...10)
                    TextField(store.l("Price"), text: $price)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    if item.stage != .paid { Picker(store.l("Status"), selection: $item.stage) { ForEach(ClientRequest.Stage.allCases.filter { $0 != .paid }) { Text(store.l($0.title)).tag($0) } } }
                    Toggle(store.l("Due date"), isOn: $hasDate)
                    if hasDate { DatePicker(store.l("Due"), selection: Binding(get: { item.due ?? Date().addingTimeInterval(86_400) }, set: { item.due = $0 }), displayedComponents: .date) }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    ForEach(BusinessKeeper.shared.data.replies) { reply in
                        Button { copy(BusinessData.fill(reply.text, name: item.name, price: amount.map { $0.formattedCurrency(localeIdentifier: store.activeLocaleIdentifier) })) } label: { Label(store.l(reply.title), systemImage: "doc.on.doc") }
                    }
                    if let url = BusinessData.message(BusinessData.cleanHandle(item.handle)) { Button { openURL(url) } label: { Label(store.l("Open their messages"), systemImage: "paperplane.fill") } }
                } header: { Text(store.l("Copy a reply")) }
                    .listRowBackground(H2Theme.obsidianSurface)
                if BusinessKeeper.shared.data.requests.contains(where: { $0.id == item.id }) { Button(store.l("Delete"), role: .destructive) { BusinessKeeper.shared.change { $0.requests.removeAll { $0.id == item.id } }; dismiss() }.listRowBackground(H2Theme.obsidianSurface) }
            }
            .h2Editor(store, title: "Request", canSave: !(item.name + item.handle + item.need).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                item.price = amount.flatMap { $0 > 0 ? $0 : nil }
                item.due = hasDate ? item.due ?? Date().addingTimeInterval(86_400) : nil
                item.handle = BusinessData.cleanHandle(item.handle)
                BusinessKeeper.shared.change { data in if let index = data.requests.firstIndex(where: { $0.id == item.id }) { data.requests[index] = item } else { data.requests.append(item) } }
                dismiss()
            }
        }
        .onAppear { (price, hasDate) = (item.price?.plainNumber ?? "", item.due != nil) }
    }
}
