import Combine
import SwiftUI

// MARK: - Growing

/// It only ever says kind things.
extension BuddyGrowth {
    static let words = [
        "Buddy's having a rest. Every small thing you put aside helps him grow.", "A new sprout. Keep a little each payday and he gets leaves.", "He's leafy! A month of spending put aside brings a flower.",
        "He's in flower. Three months put aside brings him into full bloom.", "Full bloom. You could cover three months. That's huge."
    ]
}

extension AppDataStore {
    var buddyStage: Int {
        let monthly = totalBudgetLimit > 0 ? totalBudgetLimit : max(totalExpense, 1)
        // Room on a credit card isn't money put aside.
        let own = cards.isEmpty ? netBalance : cards.filter { !$0.isCredit }.reduce(0) { $0 + $1.currentBalance }
        return BuddyGrowth.stage(left: own, monthly: monthly, savings: savingsGoals.reduce(0) { $0 + $1.currentAmount })
    }
}

// MARK: - Reacting

/// Tells Buddy when something happened, so he can react wherever you are in the app.
@MainActor
final class BuddyReactor: ObservableObject {
    enum Kind: Equatable { case spent, over, income, paid, saved, done, pet, highFive }
    struct Reaction: Equatable, Identifiable { let id = UUID(); var kind: Kind; var words: String }
    static let shared = BuddyReactor()
    @Published private(set) var reaction: Reaction?
    @Published private(set) var jumps = 0
    private var last = Date.distantPast
    private var turn = 0

    static let words: [Kind: [String]] = [
        .spent: ["Got it.", "Logged. Quick one!", "Noted.", "All written down."],
        .over: ["Bud ¢: Hey, one bumpy day won't wreck us — let's plan ahead!", "Bud ¢: Deep breath! One quiet day gets the pace right back.", "That's past the plan. We'll sort it out."],
        .income: ["Bud ¢: Payday party! Treat yourself smartly today!", "Money in! I can feel my leaves.", "Payday feels good."],
        .paid: ["Bud ¢: Paid & shining! Take a breath and enjoy the win.", "One less thing to worry about.", "Paid. High five!"],
        .saved: ["Bud ¢: Future-you is cheering! You deserve a mini treat.", "Watch me grow!", "Future you says thanks."],
        .done: ["Bud ¢: Crushed it! Treat yourself!", "Nice one!", "Look at you go."],
        .pet: ["Hehe, that tickles! Keep shining!", "Bud ¢: Ready to save cents and make memories!", "Best team in town!"],
        .highFive: ["High five! Right on pace!", "Bud ¢: Team $ & ¢ unstoppable today!", "Boom! Keeping those numbers bright!"]
    ]

    /// A statement import adds hundreds at once, so only the first one gets a reaction.
    func feel(_ kind: Kind, now: Date = Date()) {
        guard now.timeIntervalSince(last) > 1.2 else { last = now; return }
        last = now
        turn += 1
        let list = Self.words[kind] ?? []
        let next = Reaction(kind: kind, words: list.isEmpty ? "" : list[turn % list.count])
        jumps += 1
        Task {
            // Waits for the page that logged it to close.
            try? await Task.sleep(for: .milliseconds(550))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.68)) { reaction = next }
            try? await Task.sleep(for: .seconds(2.6))
            if reaction?.id == next.id { withAnimation(.easeIn(duration: 0.3)) { reaction = nil } }
        }
    }

    func poke() { jumps += 1 }

    func highFive() {
        turn += 1
        let list = Self.words[.highFive] ?? []
        let next = Reaction(kind: .highFive, words: list.isEmpty ? "" : list[turn % list.count])
        jumps += 1
        H2Haptic.success()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.66)) { reaction = next }
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            if reaction?.id == next.id { withAnimation(.easeIn(duration: 0.28)) { reaction = nil } }
        }
    }

    func pet() {
        turn += 1
        let list = Self.words[.pet] ?? []
        let next = Reaction(kind: .pet, words: list.isEmpty ? "" : list[turn % list.count])
        jumps += 1
        H2Haptic.tap()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.66)) { reaction = next }
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            if reaction?.id == next.id { withAnimation(.easeIn(duration: 0.28)) { reaction = nil } }
        }
    }

    func dismiss() {
        withAnimation(.easeOut(duration: 0.22)) { reaction = nil }
    }

    var mood: BuddyMood? {
        reaction.map {
            switch $0.kind {
            case .over: return .worried
            case .pet: return .wink
            default: return .happy
            }
        }
    }
}

/// Buddy pops up from the bottom, says a few words & can be tapped for a high-five or swiped away.
struct BuddyPeek: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var reactor = BuddyReactor.shared
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @AppStorage("h2_buddy_reacts_v1") private var isOn = true
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var peekFlip = 0
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        if isOn, let reaction = reactor.reaction {
            let outfit = SeasonLook.outfit(icon)
            let isCelebration = [.income, .saved, .paid, .done, .highFive, .pet].contains(reaction.kind)
            HStack(alignment: .bottom, spacing: 6) {
                HStack(alignment: .bottom, spacing: 6) {
                    ZStack(alignment: .bottomTrailing) {
                        if isCelebration { Burst(kind: reaction.kind).frame(width: 150, height: 150) }
                        LivingBuddy(
                            picture: Image(outfit.buddy),
                            mood: reaction.kind == .over ? .worried : reaction.kind == .pet ? .wink : .happy,
                            hasLightFace: outfit == .white,
                            growth: store.buddyStage
                        )
                        .frame(height: 112).rotationEffect(.degrees(-6))
                        LivingBud(
                            mood: reaction.kind == .over ? .comfort : isCelebration ? .hype : .cheer,
                            size: 52,
                            flipTrigger: reactor.jumps + peekFlip
                        )
                        .offset(x: 10, y: 2)
                    }
                    .frame(width: 96, height: 116)

                    Text(store.l(reaction.words))
                        .font(.system(.subheadline, design: .rounded, weight: .heavy)).foregroundStyle(.black)
                        .lineLimit(3)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(.white, in: UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 6, bottomTrailingRadius: 24, topTrailingRadius: 24, style: .continuous))
                        .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
                        .padding(.bottom, 42)
                }
                .offset(y: dragOffset)
                .contentShape(Rectangle())
                .onTapGesture {
                    peekFlip += 1
                    reactor.highFive()
                }
                #if os(iOS) || os(macOS)
                .gesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            if value.translation.height > 0 {
                                dragOffset = value.translation.height * 0.65
                            }
                        }
                        .onEnded { value in
                            if value.translation.height > 36 {
                                dragOffset = 0
                                reactor.dismiss()
                            } else {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                    dragOffset = 0
                                }
                            }
                        }
                )
                #endif

                Spacer(minLength: 0)
                    .allowsHitTesting(false)
            }
            .padding(.leading, 18)
            .padding(.trailing, 18)
            .transition(reducesMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
        }
    }
}

/// Coins or little leaves flying out from behind Buddy.
private struct Burst: View {
    let kind: BuddyReactor.Kind
    @State private var isOut = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    var body: some View {
        ZStack {
            ForEach(0..<10, id: \.self) { index in
                let angle = Double(index) / 10 * 2 * .pi, far: CGFloat = index % 2 == 0 ? 66 : 48
                Image(systemName: kind == .income ? "dollarsign.circle.fill" : kind == .saved ? "leaf.fill" : kind == .pet ? "heart.fill" : "star.fill")
                    .font(.system(size: index % 3 == 0 ? 18 : 13, weight: .bold))
                    .foregroundStyle([Color.yellow, .mint, .orange, .pink][index % 4])
                    .rotationEffect(.degrees(isOut ? 200 : 0))
                    .offset(x: isOut ? cos(angle) * far : 0, y: isOut ? sin(angle) * far : 0)
                    .opacity(isOut ? 0 : 1)
            }
        }
        .onAppear { if !reducesMotion { withAnimation(.easeOut(duration: 1.1)) { isOut = true } } }
        .accessibilityHidden(true)
    }
}

/// A happy little jump.
struct BuddyJump: ViewModifier {
    @ObservedObject private var reactor = BuddyReactor.shared
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    private struct Pose { var y = 0.0, squash = 1.0, turn = 0.0 }

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: Pose(), trigger: reducesMotion ? 0 : reactor.jumps) { view, pose in
            view.scaleEffect(x: 2 - pose.squash, y: pose.squash, anchor: .bottom).rotationEffect(.degrees(pose.turn), anchor: .bottom).offset(y: pose.y)
        } keyframes: { _ in
            KeyframeTrack(\.squash) { CubicKeyframe(0.9, duration: 0.12); CubicKeyframe(1.07, duration: 0.16); CubicKeyframe(0.94, duration: 0.18); SpringKeyframe(1, duration: 0.3) }
            KeyframeTrack(\.y) { CubicKeyframe(0, duration: 0.12); CubicKeyframe(-30, duration: 0.18); CubicKeyframe(0, duration: 0.18); SpringKeyframe(0, duration: 0.28) }
            KeyframeTrack(\.turn) { CubicKeyframe(0, duration: 0.12); CubicKeyframe(-4, duration: 0.16); CubicKeyframe(3, duration: 0.18); SpringKeyframe(0, duration: 0.3) }
        }
    }
}

// MARK: - Seasons

/// Buddy's outfit, the colours & the app icon for the time of year.
enum SeasonLook {
    static let outfitKey = "h2_season_outfit_v1", colourKey = "h2_season_colours_v1", iconKey = "h2_season_icon_v1"
    static var wearsIt: Bool { UserDefaults.standard.object(forKey: outfitKey) as? Bool ?? true }
    static var colours: Bool { UserDefaults.standard.bool(forKey: colourKey) }

    /// Faith holidays only show for people who turned that faith on.
    static func today(_ now: Date = Date(), faiths: Set<Faith>, calendar: Calendar = .current) -> AppIconChoice {
        let month = calendar.component(.month, from: now), day = calendar.component(.day, from: now), date = month * 100 + day
        func near(_ name: String, _ faith: Faith, before: Int, after: Int) -> Bool {
            guard faiths.contains(faith) else { return false }
            // Looks from a little earlier, so a holiday that already started still counts.
            let from = calendar.date(byAdding: .day, value: -after, to: now) ?? now
            return FaithDates.holidays(for: faith, after: from, isOrthodox: UserDefaults.standard.bool(forKey: "h2_orthodox_v1")).contains { holiday in
                guard holiday.name.hasPrefix(name), let away = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: holiday.date)).day else { return false }
                return (-after...before).contains(away)
            }
        }
        if near("Eid al-Fitr", .islamic, before: 0, after: 2) { return .eid }
        if near("Eid al-Adha", .islamic, before: 0, after: 3) { return .eidaladha }
        if near("Ramadan", .islamic, before: 0, after: 29) { return .ramadan }
        if near("Hanukkah", .jewish, before: 1, after: 7) { return .hanukkah }
        if near("Passover", .jewish, before: 1, after: 7) { return .passover }
        if near("Easter", .christian, before: 3, after: 1) { return .easter }
        if (1219...1225).contains(date), faiths.isEmpty || faiths.contains(.christian) { return .christmas }
        switch date {
        case 1228...1231: return .newyearseve
        case 101...104: return .newyear
        case 210...214: return .valentines
        case 315...317: return .stpatricks
        case 420...422: return .earthday
        case 628...701: return .canadaday
        case 901...910: return .backtoschool
        case 1025...1031: return .halloween
        case 320...620: return .spring
        case 621...921: return .summer
        case 922...1130: return .autumn
        default: break
        }
        return .winter
    }

    static func current(_ now: Date = Date()) -> AppIconChoice { today(now, faiths: Set(Faith.allCases.filter(\.isOn))) }

    /// A holiday icon someone picked themselves always stays.
    static func outfit(_ picked: AppIconChoice, now: Date = Date()) -> AppIconChoice { wearsIt && !picked.isHoliday ? current(now) : picked }

    static func colour(_ look: AppIconChoice) -> H2ThemeAccent {
        switch look {
        case .christmas, .stpatricks, .earthday, .ramadan, .eidaladha: .emeraldObsidian
        case .eid, .newyear, .newyearseve, .summer: .gold
        case .valentines, .spring, .easter: .rose
        case .halloween, .autumn: .sunset
        case .hanukkah, .winter, .passover: .ocean
        case .backtoschool: .teal
        case .canadaday: .sunset
        default: .royalPurple
        }
    }

    #if os(iOS)
    /// iOS shows its own small message each time an icon changes, so this only runs when someone turned it on.
    @MainActor static func matchIcon() async {
        guard UserDefaults.standard.bool(forKey: iconKey), UIApplication.shared.supportsAlternateIcons else { return }
        let name = "BuddyIcon\(current().rawValue.capitalized)"
        if UIApplication.shared.alternateIconName != name { try? await UIApplication.shared.setAlternateIconName(name) }
    }
    #endif
}

struct SeasonSection: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(SeasonLook.outfitKey) private var outfit = true
    @AppStorage(SeasonLook.colourKey) private var colours = false
    @AppStorage(SeasonLook.iconKey) private var icon = false
    @AppStorage("h2_buddy_reacts_v1") private var reacts = true
    @State private var budFlip = 0
    @State private var sparkles = 0

    var body: some View {
        Section {
            HStack(spacing: 16) {
                ZStack(alignment: .bottomTrailing) {
                    BudSparkleBurst(trigger: sparkles)
                        .frame(width: 112, height: 112)
                    LivingBuddy(
                        picture: Image(SeasonLook.current().buddy),
                        mood: .happy,
                        growth: store.buddyStage,
                        interactive: true,
                        onInteract: {
                            sparkles += 1
                            H2Haptic.tap()
                        }
                    )
                    .frame(height: 104)
                    .padding(.top, 22)
                    LivingBud(mood: .wink, size: 44, flipTrigger: budFlip, interactive: true) {
                        budFlip += 1
                        sparkles += 1
                        H2Haptic.success()
                    }
                    .offset(x: 10, y: 2)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.l(BuddyGrowth.names[store.buddyStage])).font(.system(.title3, design: .rounded, weight: .heavy))
                    Text(store.l(BuddyGrowth.words[store.buddyStage])).font(.caption).foregroundStyle(.secondary)
                }
            }
            Toggle(store.l("Buddy reacts to what I do"), isOn: $reacts)
            Toggle(store.l("Buddy dresses for the season"), isOn: $outfit)
            Toggle(store.l("Colours follow the season"), isOn: $colours).onChange(of: colours) { store.objectWillChange.send() }
            #if os(iOS)
            Toggle(store.l("App icon follows the season"), isOn: $icon).onChange(of: icon) { _, isOn in if isOn { Task { await SeasonLook.matchIcon() } } }
            #endif
        } header: { Text(store.l("Buddy")) } footer: { Text(store.l("Your iPhone shows a short message when an app icon changes.")) }
    }
}
