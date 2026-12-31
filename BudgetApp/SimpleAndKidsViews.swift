import AVFoundation
import SwiftUI

// MARK: - Simple View

/// A calmer BUDget with big text & a few big buttons. It can also read the numbers aloud.
struct SimpleHomeView: View {
    static let enabledKey = "h2_simple_view_v1"

    private enum Screen: String, Identifiable { case spent, received, bills, cards, buddy, help, settings; var id: String { rawValue } }

    @EnvironmentObject private var store: AppDataStore
    @State private var screen: Screen?
    @State private var tab = 0
    @State private var voice = AVSpeechSynthesizer()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("BUDget").font(.largeTitle.weight(.heavy))
                    Spacer()
                    Button { screen = .settings } label: { Image(systemName: "gearshape.fill").font(.title).frame(width: 60, height: 60) }
                        .accessibilityLabel(store.l("Settings"))
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.l("You can spend today")).font(.title2.bold())
                    Text(store.money(store.safeToSpendToday)).font(.system(size: 56, weight: .heavy, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                    Text("\(store.l("Spent this month:")) \(store.money(store.totalExpense))").font(.title3)
                    Button(action: speak) { Label(store.l("Read it to me"), systemImage: "speaker.wave.3.fill").font(.title3.bold()).padding(.vertical, 6) }
                        .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(store.activeAccent.primary, lineWidth: 3))

                HealthCardButton()
                big("I spent money", "minus.circle.fill", .red, .spent)
                big("I got money", "plus.circle.fill", .green, .received)
                big("My bills", "calendar", .blue, .bills)
                big("My cards", "creditcard.fill", .orange, .cards)
                big("Ask for help", "bubble.left.and.text.bubble.right.fill", store.activeAccent.primary, .buddy)
                big("How do I…?", "questionmark.circle.fill", .gray, .help)
            }
            .foregroundStyle(H2Theme.primaryText)
            .padding(20)
        }
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .sheet(item: $screen) { screen in
            Group {
                switch screen {
                case .spent: AddTransactionView(selectedTab: $tab, isPresentedAsSheet: true)
                case .received: AddTransactionView(selectedTab: $tab, isPresentedAsSheet: true, initialType: .income)
                case .bills: SimpleBillsView()
                case .cards: CardVaultView()
                case .buddy: PlanGate(feature: .coach) { AICoachView() }
                case .help: HowToView()
                case .settings: SettingsAndToolsView()
                }
            }
            .dynamicTypeSize(.xxLarge ... .accessibility3)
            .h2Sheet(store)
        }
        .onDisappear { voice.stopSpeaking(at: .immediate) }
    }

    private func big(_ title: String, _ icon: String, _ color: Color, _ opens: Screen) -> some View {
        Button { screen = opens } label: {
            HStack(spacing: 18) {
                Image(systemName: icon).font(.system(size: 34, weight: .bold)).foregroundStyle(.white).frame(width: 64, height: 64).background(color, in: .rect(cornerRadius: 18))
                Text(store.l(title)).font(.title2.bold()).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.forward").font(.title3.bold()).foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 24))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func speak() {
        voice.stopSpeaking(at: .immediate)
        func amount(_ value: Double) -> String { value.formatted(.currency(code: store.activeProfile?.currency.code ?? "CAD").locale(store.activeAppLocale)) }
        var text = store.isPrivacyMode ? store.l("Amounts are hidden.") : "\(store.l("You can spend today")) \(amount(store.safeToSpendToday)). \(store.l("Spent this month:")) \(amount(store.totalExpense))."
        if !store.isPrivacyMode, let bill = store.upcomingUnpaidBills.first { text += " \(store.l("Next bill:")) \(bill.name), \(amount(bill.netAmount))." }
        let speech = AVSpeechUtterance(string: text)
        speech.voice = AVSpeechSynthesisVoice(language: store.appLanguage == .arabic ? "ar-SA" : "en-CA")
        speech.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        voice.speak(speech)
    }
}

private struct SimpleBillsView: View {
    @EnvironmentObject private var store: AppDataStore

    var body: some View {
        ToolPage(title: "My bills") {
            if store.monthlyBills.isEmpty {
                HalalCard { Text(store.l("No bills yet. You can add them in Plan.")).font(.title3) }
            }
            ForEach(store.monthlyBills.sorted { $0.dayOfMonth < $1.dayOfMonth }) { bill in
                HalalCard {
                    Text(bill.name).font(.title2.bold())
                    Text(store.money(bill.netAmount)).font(.title.bold())
                    Text(bill.isPaidThisMonth ? store.l("Paid this month") : "\(store.l("Due on day")) \(bill.dayOfMonth)")
                        .font(.title3)
                        .foregroundStyle(bill.isPaidThisMonth ? .green : .orange)
                }
            }
        }
    }
}

// MARK: - Kids View

/// Children under 13 get this instead of the full app: an allowance, what they spent & savings jars.
/// No AI, maps, links, purchases or location, & a grown-up has to unlock the way out.
struct KidsHomeView: View {
    private static let teenKey = "h2_teen_ids_v1"

    /// Every child gets it until a parent says they're 13 or older.
    static func isUnder13(_ id: UUID, defaults: UserDefaults = .standard) -> Bool { !(defaults.stringArray(forKey: teenKey) ?? []).contains(id.uuidString) }

    static func setUnder13(_ isUnder13: Bool, for ids: [UUID], defaults: UserDefaults = .standard) {
        var teens = Set(defaults.stringArray(forKey: teenKey) ?? [])
        for id in ids { if isUnder13 { teens.remove(id.uuidString) } else { teens.insert(id.uuidString) } }
        defaults.set(teens.sorted(), forKey: teenKey)
    }

    private enum Sheet: Identifiable {
        case spend
        case newJar
        case topUpJar(SavingsGoal)

        var id: String {
            switch self {
            case .spend: return "spend"
            case .newJar: return "newJar"
            case .topUpJar(let goal): return "jar-\(goal.id.uuidString)"
            }
        }
    }

    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @StateObject private var gate = IdentityGate()
    @State private var sheet: Sheet?
    @State private var voice = AVSpeechSynthesizer()

    /// Set when a parent opened the child's view inside their own account.
    private var member: FamilyMember? { store.activeFamilyMemberView }
    private var name: String { member?.name ?? store.activeProfile?.displayName.split(separator: " ").first.map(String.init) ?? "" }
    private var allowance: Double { member?.monthlyAllowance ?? store.activeProfile?.monthlyAllowanceCap ?? 0 }
    private var spent: Double { member?.spentThisMonth ?? store.totalExpense }
    private var left: Double { max(0, allowance - spent) }
    private var jars: [SavingsGoal] { member == nil ? store.savingsGoals : [] }

    private var savedStars: Int {
        let totalSaved = jars.reduce(0) { $0 + $1.currentAmount }
        let bonus = (allowance > 0 && spent <= allowance * 0.75) ? 2 : 0
        return max(1, Int(totalSaved / 5) + bonus)
    }

    private var recentKidPurchases: [AppTransaction] {
        let expenses = store.transactions
            .filter { $0.type == .expense }
            .sorted { $0.date > $1.date }
        if let member {
            let prefix = "\(member.name):"
            return Array(expenses.filter { $0.title.hasPrefix(prefix) }.prefix(5))
        }
        return Array(expenses.prefix(5))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    Text("\(store.l("Hi")) \(name)! \(member?.avatarEmoji ?? store.activeProfile?.avatarEmoji ?? "👋")")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                    Spacer()
                    Label("\(savedStars)", systemImage: "star.fill")
                        .font(.system(.title3, design: .rounded, weight: .black))
                        .foregroundStyle(.yellow)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.yellow.opacity(0.18), in: Capsule())
                }

                VStack(spacing: 10) {
                    Text("🐷").font(.system(size: 76)).accessibilityHidden(true)
                    Text(store.l("You have left")).font(.title2.bold())
                    Text(store.money(left))
                        .font(.system(size: 52, weight: .black, design: .rounded))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    ProgressView(value: allowance > 0 ? min(1, left / allowance) : 0)
                        .tint(left > allowance * 0.25 ? .green : .orange)
                        .scaleEffect(y: 3)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 8)
                    Text(store.l(left <= 0 ? "All used up. More comes next month!" : left < allowance * 0.25 ? "Almost used up. Spend carefully!" : "You're doing great!"))
                        .font(.title3.bold())

                    Button(action: speakPiggyBank) {
                        Label(store.l("Read it to me"), systemImage: "speaker.wave.3.fill")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.white.opacity(0.22))
                }
                .padding(22)
                .frame(maxWidth: .infinity)
                .foregroundStyle(.white)
                .background(LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 34))

                if member == nil {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(store.l("My Savings Jars"))
                                .font(.system(.title3, design: .rounded, weight: .heavy))
                            Spacer()
                            Button {
                                sheet = .newJar
                            } label: {
                                Label(store.l("New Jar"), systemImage: "plus.circle.fill")
                                    .font(.subheadline.bold())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.blue)
                        }

                        if jars.isEmpty {
                            big("🫙", "Start a savings jar", .blue) { sheet = .newJar }
                        } else {
                            ForEach(jars) { jar in
                                VStack(spacing: 8) {
                                    HStack {
                                        Text("🫙 \(jar.name)")
                                            .font(.title3.bold())
                                        Spacer()
                                        Text("\(Int(jar.progress * 100))%")
                                            .font(.headline.bold())
                                    }
                                    ProgressView(value: min(1, jar.currentAmount / max(jar.targetAmount, 0.01)))
                                        .tint(.yellow)
                                        .scaleEffect(y: 2.5)
                                        .padding(.vertical, 4)
                                        .animation(reducesMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: jar.currentAmount)
                                    HStack {
                                        Text("\(store.money(jar.currentAmount)) / \(store.money(jar.targetAmount))")
                                            .font(.subheadline.bold())
                                        Spacer()
                                        if jar.currentAmount >= jar.targetAmount {
                                            Text(store.l("You did it! 🎉"))
                                                .font(.subheadline.bold())
                                        } else {
                                            Button {
                                                sheet = .topUpJar(jar)
                                            } label: {
                                                Label(store.l("Add Coins"), systemImage: "plus.circle.fill")
                                                    .font(.subheadline.bold())
                                            }
                                            .buttonStyle(.borderedProminent)
                                            .tint(.green)
                                        }
                                    }
                                }
                                .padding(18)
                                .frame(maxWidth: .infinity)
                                .foregroundStyle(.white)
                                .background(Color.blue.gradient, in: .rect(cornerRadius: 26))
                            }
                        }
                    }
                }

                big("🛍️", "I bought something", .orange) { sheet = .spend }
                if member == nil, let firstJar = jars.first {
                    big("⭐️", "Put money in my jar", .green) { sheet = .topUpJar(firstJar) }
                }

                if !recentKidPurchases.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(store.l("What I bought recently"))
                            .font(.system(.title3, design: .rounded, weight: .heavy))
                        ForEach(recentKidPurchases) { item in
                            HStack(spacing: 12) {
                                Text("🧾")
                                    .font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.headline.bold())
                                    Text(item.date, style: .date)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(store.money(item.amount))
                                    .font(.headline.bold())
                                    .foregroundStyle(.orange)
                            }
                            .padding(14)
                            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 18))
                        }
                    }
                }

                Button {
                    // A grown-up's Face ID, passcode or password. Never the child's own.
                    let parent = store.profiles.first { $0.role != .kid && !$0.passwordHash.isEmpty }
                    gate.run(store.l("Leave Kids View"), store: store, profile: parent) {
                        if member != nil { store.exitFamilyMemberView() } else { store.signOut() }
                    }
                } label: { Label(store.l("For grown-ups"), systemImage: "lock.fill").font(.system(.title3, design: .rounded, weight: .heavy)).padding() }
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(H2Theme.primaryText)
            .padding(20)
        }
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .identityGate(gate)
        .onDisappear { voice.stopSpeaking(at: .immediate) }
        .sheet(item: $sheet) { activeSheet in
            switch activeSheet {
            case .spend:
                KidsAmountView(isSaving: false, jar: nil, limit: left) { amount, title in
                    buy(amount, title)
                }
                .h2Sheet(store)
                .presentationDetents([.medium, .large])
            case .newJar:
                KidsAmountView(isSaving: true, jar: nil, limit: left) { amount, title in
                    putInJar(amount, title, targetJar: nil)
                }
                .h2Sheet(store)
                .presentationDetents([.medium, .large])
            case .topUpJar(let goal):
                KidsAmountView(isSaving: true, jar: goal, limit: left) { amount, title in
                    putInJar(amount, title, targetJar: goal)
                }
                .h2Sheet(store)
                .presentationDetents([.medium, .large])
            }
        }
    }

    private func big(_ emoji: String, _ title: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(emoji).font(.system(size: 42)).accessibilityHidden(true)
                Text(store.l(title)).font(.system(.title2, design: .rounded, weight: .heavy)).multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .foregroundStyle(.white)
            .background(color.gradient, in: .rect(cornerRadius: 28))
        }
        .buttonStyle(.plain)
    }

    private func buy(_ amount: Double, _ title: String) {
        guard let category = store.suggestedCategory(forTitle: title) ?? store.categories.first else { return }
        if var member {
            member.spentThisMonth += amount
            store.updateFamilyMember(member)
            store.activeFamilyMemberView = member
        }
        // No location is saved for a child.
        store.addTransaction(AppTransaction(title: member.map { "\($0.name): \(title)" } ?? title, amount: amount, type: .expense, categoryId: category.id))
    }

    private func putInJar(_ amount: Double, _ title: String, targetJar: SavingsGoal?) {
        if let targetJar {
            store.contributeToGoal(id: targetJar.id, amount: amount)
        } else {
            store.addSavingsGoal(SavingsGoal(name: title, targetAmount: amount, currentAmount: 0, iconName: "star.fill", colorHex: "F59E0B"))
        }
    }

    private func speakPiggyBank() {
        voice.stopSpeaking(at: .immediate)
        let code = store.activeProfile?.currency.code ?? "CAD"
        func formatted(_ value: Double) -> String {
            value.formatted(.currency(code: code).locale(store.activeAppLocale))
        }
        let message: String
        if store.isPrivacyMode {
            message = store.l("Amounts are hidden.")
        } else {
            message = "\(store.l("You have left")) \(formatted(left))."
        }
        let speech = AVSpeechUtterance(string: message)
        speech.voice = AVSpeechSynthesisVoice(language: store.appLanguage == .arabic ? "ar-SA" : "en-CA")
        speech.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        voice.speak(speech)
    }
}

private struct KidsAmountView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    let isSaving: Bool
    let jar: SavingsGoal?
    let limit: Double
    var onDone: (Double, String) -> Void
    @State private var amount = ""
    @State private var title = ""

    private var value: Double { HalalMath.amount(amount) ?? 0 }
    private var isNewJar: Bool { isSaving && jar == nil }

    private var quickTitleIdeas: [(emoji: String, label: String)] {
        if isNewJar {
            return [("🚲", "Bike"), ("🎮", "Game"), ("⚽️", "Soccer Ball"), ("🎨", "Art Kit"), ("🎁", "Special Gift")]
        }
        return [("🍦", "Ice cream"), ("🧸", "Toy"), ("📚", "Book"), ("🎮", "Game"), ("🍿", "Snack"), ("🎁", "Gift")]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(store.l(isNewJar ? "What are you saving for?" : isSaving ? "How much are you saving?" : "What did you buy?"))
                    .font(.system(.title2, design: .rounded, weight: .heavy))

                if let jar {
                    Text("🫙 \(jar.name)")
                        .font(.headline.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }

                if !isSaving || isNewJar {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickTitleIdeas, id: \.label) { idea in
                                Button("\(idea.emoji) \(store.l(idea.label))") {
                                    title = store.l(idea.label)
                                }
                                .buttonStyle(.bordered)
                                .tint(title == store.l(idea.label) ? store.activeAccent.primary : .secondary)
                            }
                        }
                    }

                    TextField(store.l(isNewJar ? "A bike" : "Ice cream"), text: $title)
                        .font(.title3)
                        .padding()
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 18))
                }

                HStack(spacing: 8) {
                    ForEach([1, 2, 5, 10, 20], id: \.self) { coin in
                        Button("\(coin)") {
                            amount = "\(coin)"
                        }
                        .font(.headline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(amount == "\(coin)" ? Color.green : H2Theme.obsidianElevated, in: Capsule())
                        .foregroundStyle(amount == "\(coin)" ? .white : H2Theme.primaryText)
                    }
                }

                TextField(store.l(isNewJar ? "How much does it cost?" : "How much?"), text: $amount)
                    .h2DecimalKeyboard()
                    .font(.title2)
                    .padding()
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 18))

                if !isSaving, value > limit {
                    Text(store.l("That's more than you have left. Ask a grown-up."))
                        .font(.headline)
                        .foregroundStyle(H2Theme.notice)
                }

                Button {
                    onDone(value, title.trimmingCharacters(in: .whitespaces))
                    dismiss()
                } label: {
                    Text(store.l("Done"))
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity)
                        .padding(8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(value <= 0 || (!isSaving && value > limit) || ((!isSaving || isNewJar) && title.trimmingCharacters(in: .whitespaces).isEmpty))

                Button(store.l("Cancel")) { dismiss() }
                    .font(.title3)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(H2Theme.primaryText)
            .padding(24)
        }
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
    }
}

extension AppDataStore {
    /// True while a child under 13 is using BUDget, in their own account or the view a parent opened.
    var showsKidsView: Bool {
        guard isKidRestrictedMode, let id = activeFamilyMemberView?.id ?? activeProfile?.id else { return false }
        return KidsHomeView.isUnder13(id)
    }
}
