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

/// Children under 13 get this instead of the full app: an allowance, what they spent & a savings jar.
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

    private enum Sheet: String, Identifiable { case spend, save; var id: String { rawValue } }

    @EnvironmentObject private var store: AppDataStore
    @StateObject private var gate = IdentityGate()
    @State private var sheet: Sheet?

    /// Set when a parent opened the child's view inside their own account.
    private var member: FamilyMember? { store.activeFamilyMemberView }
    private var name: String { member?.name ?? store.activeProfile?.displayName.split(separator: " ").first.map(String.init) ?? "" }
    private var allowance: Double { member?.monthlyAllowance ?? store.activeProfile?.monthlyAllowanceCap ?? 0 }
    private var spent: Double { member?.spentThisMonth ?? store.totalExpense }
    private var left: Double { max(0, allowance - spent) }
    private var jar: SavingsGoal? { member == nil ? store.savingsGoals.first : nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                HStack {
                    Text("\(store.l("Hi")) \(name)! \(member?.avatarEmoji ?? store.activeProfile?.avatarEmoji ?? "👋")").font(.system(size: 34, weight: .heavy, design: .rounded))
                    Spacer()
                }
                VStack(spacing: 8) {
                    Text("🐷").font(.system(size: 80)).accessibilityHidden(true)
                    Text(store.l("You have left")).font(.title2.bold())
                    Text(store.money(left)).font(.system(size: 54, weight: .black, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                    ProgressView(value: allowance > 0 ? min(1, left / allowance) : 0).tint(left > allowance * 0.25 ? .green : .orange).scaleEffect(y: 3).padding(.horizontal, 30).padding(.vertical, 8)
                    Text(store.l(left <= 0 ? "All used up. More comes next month!" : left < allowance * 0.25 ? "Almost used up. Spend carefully!" : "You're doing great!")).font(.title3)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .foregroundStyle(.white)
                .background(LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 34))

                if let jar {
                    VStack(spacing: 8) {
                        Text("🫙 \(jar.name)").font(.title2.bold())
                        ProgressView(value: min(1, jar.currentAmount / max(jar.targetAmount, 0.01))).tint(.yellow).scaleEffect(y: 3).padding(.vertical, 6)
                        Text("\(store.money(jar.currentAmount)) / \(store.money(jar.targetAmount))").font(.title3.bold())
                        if jar.currentAmount >= jar.targetAmount { Text(store.l("You did it! 🎉")).font(.title2.bold()) }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(.white)
                    .background(Color.blue.gradient, in: .rect(cornerRadius: 28))
                }

                big("🛍️", "I bought something", .orange) { sheet = .spend }
                if member == nil { big("⭐️", jar == nil ? "Start a savings jar" : "Put money in my jar", .green) { sheet = .save } }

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
        .sheet(item: $sheet) { sheet in
            KidsAmountView(isSaving: sheet == .save, jar: jar, limit: left) { amount, title in
                sheet == .save ? putInJar(amount, title) : buy(amount, title)
            }
            .h2Sheet(store)
            .presentationDetents([.medium, .large])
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

    private func putInJar(_ amount: Double, _ title: String) {
        if let jar {
            store.contributeToGoal(id: jar.id, amount: amount)
        } else {
            store.addSavingsGoal(SavingsGoal(name: title, targetAmount: amount, currentAmount: 0, iconName: "star.fill", colorHex: "F59E0B"))
        }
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

    var body: some View {
        VStack(spacing: 20) {
            Text(store.l(isNewJar ? "What are you saving for?" : isSaving ? "How much are you saving?" : "What did you buy?")).font(.system(.title, design: .rounded, weight: .heavy))
            if !isSaving || isNewJar {
                TextField(store.l(isNewJar ? "A bike" : "Ice cream"), text: $title).font(.title2).padding().background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 18))
            }
            TextField(store.l(isNewJar ? "How much does it cost?" : "How much?"), text: $amount).h2DecimalKeyboard().font(.title2).padding().background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 18))
            if !isSaving, value > limit { Text(store.l("That's more than you have left. Ask a grown-up.")).font(.headline).foregroundStyle(H2Theme.notice) }
            Button {
                onDone(value, title.trimmingCharacters(in: .whitespaces))
                dismiss()
            } label: { Text(store.l("Done")).font(.title2.bold()).frame(maxWidth: .infinity).padding(8) }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(value <= 0 || (!isSaving && value > limit) || ((!isSaving || isNewJar) && title.trimmingCharacters(in: .whitespaces).isEmpty))
            Button(store.l("Cancel")) { dismiss() }.font(.title3)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(H2Theme.primaryText)
        .padding(24)
        .frame(maxHeight: .infinity, alignment: .top)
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
