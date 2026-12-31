import SwiftUI

// MARK: - Bud (¢), Buddy's Fun Cent Sidekick

/// Visual style for Bud (`¢`): sculpted Hammered Bronze Cent Coin (default) or Classic Gold.
enum BudCoinStyle: String, CaseIterable, Identifiable, Sendable {
    case bronzeCoin = "Bronze Cent"
    case classicGold = "Classic Gold"

    static let key = "h2_bud_coin_style_v1"
    var id: String { rawValue }
}

/// How Bud feels right now.
enum BudMood: Equatable, Sendable {
    case cheer
    case comfort
    case hype
    case wink
}

/// Miniature minted Bronze Cent (`¢`) coin badge used beside Bud's voice & compact chips.
struct BudCoinBadge: View {
    var size: CGFloat = 20
    @AppStorage(BudCoinStyle.key) private var coinStyle = BudCoinStyle.bronzeCoin

    var body: some View {
        let isBronze = coinStyle == .bronzeCoin
        let topColor = isBronze ? Color(red: 0.95, green: 0.69, blue: 0.45) : Color(red: 1.0, green: 0.91, blue: 0.52)
        let midColor = isBronze ? Color(red: 0.76, green: 0.44, blue: 0.20) : Color(red: 0.98, green: 0.76, blue: 0.22)
        let deepColor = isBronze ? Color(red: 0.42, green: 0.19, blue: 0.06) : Color(red: 0.65, green: 0.42, blue: 0.06)
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [topColor, midColor, deepColor],
                        center: UnitPoint(x: 0.34, y: 0.28),
                        startRadius: 1,
                        endRadius: size * 0.58
                    )
                )
            Circle()
                .strokeBorder(
                    LinearGradient(colors: [topColor, deepColor], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: max(1.2, size * 0.09)
                )
            Text("¢")
                .font(.system(size: size * 0.60, weight: .black, design: .rounded))
                .foregroundStyle(isBronze ? Color(red: 0.15, green: 0.06, blue: 0.02) : .black)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
    }
}

/// Sculpted 3D-styled Bronze Cent (`¢`) coin mascot matching Buddy's (`$`) visual language.
struct BudGlyphView: View {
    var mood: BudMood = .cheer
    var isBlinking: Bool = false
    var accent: Color = Color(red: 0.78, green: 0.45, blue: 0.21)
    @AppStorage(BudCoinStyle.key) private var coinStyle = BudCoinStyle.bronzeCoin

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let cx = size.width * 0.5
            let cy = size.height * 0.54
            let unit = s / 120.0

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: cx + x * unit, y: cy + y * unit)
            }

            // Soft ground shadow beneath Bud
            let shadowRect = CGRect(x: cx - 26 * unit, y: cy + 40 * unit, width: 52 * unit, height: 10 * unit)
            context.fill(Path(ellipseIn: shadowRect), with: .color(.black.opacity(0.22)))

            let isBronze = coinStyle == .bronzeCoin
            // Palette: hammered warm bronze-copper coin (default) or bright sunny classic gold
            let coinTop = isBronze
                ? Color(red: 0.96, green: 0.72, blue: 0.50)
                : Color(red: 1.0, green: 0.88, blue: 0.45)
            let coinMid = isBronze
                ? Color(red: 0.78, green: 0.45, blue: 0.21)
                : Color(red: 0.98, green: 0.72, blue: 0.22)
            let coinDeep = isBronze
                ? Color(red: 0.42, green: 0.19, blue: 0.06)
                : Color(red: 0.62, green: 0.36, blue: 0.05)

            if isBronze {
                // 3D Minted Bronze Cent Coin Disc
                let coinRadius = 43.0 * unit
                var dropCoin = context
                dropCoin.translateBy(x: 0, y: 3.0 * unit)
                dropCoin.fill(
                    Path(ellipseIn: CGRect(x: cx - coinRadius, y: cy - coinRadius, width: coinRadius * 2, height: coinRadius * 2)),
                    with: .color(coinDeep.mix(with: .black, by: 0.35, in: .device))
                )

                let discRect = CGRect(x: cx - coinRadius, y: cy - coinRadius, width: coinRadius * 2, height: coinRadius * 2)
                context.fill(
                    Path(ellipseIn: discRect),
                    with: .radialGradient(
                        Gradient(colors: [coinTop, coinMid, coinDeep]),
                        center: pt(-14, -16),
                        startRadius: 4 * unit,
                        endRadius: 48 * unit
                    )
                )

                // Delicate milled coin notches around rim
                let notchCount = 24
                for i in 0..<notchCount {
                    let angle = Double(i) * (2.0 * .pi / Double(notchCount))
                    let p1 = CGPoint(x: cx + cos(angle) * 39.2 * unit, y: cy + sin(angle) * 39.2 * unit)
                    let p2 = CGPoint(x: cx + cos(angle) * 42.6 * unit, y: cy + sin(angle) * 42.6 * unit)
                    var tick = Path()
                    tick.move(to: p1)
                    tick.addLine(to: p2)
                    context.stroke(tick, with: .color(coinTop.opacity(0.45)), style: StrokeStyle(lineWidth: 1.5 * unit, lineCap: .round))
                }

                // Engraved inner coin rim bevel
                let innerRimRect = CGRect(x: cx - 36 * unit, y: cy - 36 * unit, width: 72 * unit, height: 72 * unit)
                context.stroke(
                    Path(ellipseIn: innerRimRect),
                    with: .linearGradient(
                        Gradient(colors: [coinTop.opacity(0.8), coinDeep.opacity(0.9)]),
                        startPoint: pt(-36, -36),
                        endPoint: pt(36, 36)
                    ),
                    style: StrokeStyle(lineWidth: 2.2 * unit)
                )
            }

            // Vertical cent bar protruding cleanly above and below
            var stem = Path()
            let stemRect = CGRect(x: cx - 5.8 * unit, y: cy - (isBronze ? 47 : 49) * unit, width: 11.6 * unit, height: (isBronze ? 92 : 96) * unit)
            stem.addRoundedRect(in: stemRect, cornerSize: CGSize(width: 5.8 * unit, height: 5.8 * unit))
            context.fill(
                stem,
                with: .linearGradient(
                    Gradient(colors: [coinTop.mix(with: .white, by: 0.25, in: .device), coinMid, coinDeep]),
                    startPoint: pt(-6, -49),
                    endPoint: pt(6, 47)
                )
            )

            // Embossed "C" cent arc
            let bodyRadius = (isBronze ? 29.0 : 33.5) * unit
            let ringWidth = (isBronze ? 13.0 : 22.0) * unit
            var cPath = Path()
            cPath.addArc(
                center: CGPoint(x: cx + 1.2 * unit, y: cy),
                radius: bodyRadius - ringWidth * 0.28,
                startAngle: .degrees(40),
                endAngle: .degrees(320),
                clockwise: false
            )
            let strokedBody = cPath.strokedPath(StrokeStyle(lineWidth: ringWidth, lineCap: .round, lineJoin: .round))

            var rimContext = context
            rimContext.translateBy(x: 0, y: 2.2 * unit)
            rimContext.fill(strokedBody, with: .color(coinDeep.opacity(0.88)))

            context.fill(
                strokedBody,
                with: .linearGradient(
                    Gradient(colors: [coinTop.mix(with: .white, by: 0.22, in: .device), coinMid, coinDeep]),
                    startPoint: pt(-28, -30),
                    endPoint: pt(28, 32)
                )
            )

            // Inner glossy center face medallion so expressions always have clean contrast
            let medallion = CGRect(x: cx - 22.0 * unit, y: cy - 22.0 * unit, width: 44 * unit, height: 44 * unit)
            context.fill(
                Path(ellipseIn: medallion),
                with: .radialGradient(
                    Gradient(colors: [coinTop.mix(with: .white, by: isBronze ? 0.36 : 0.45, in: .device), coinMid]),
                    center: pt(-6, -8),
                    startRadius: 2 * unit,
                    endRadius: 26 * unit
                )
            )

            // Specular highlight crescent along top-left
            var shine = Path()
            shine.addArc(
                center: CGPoint(x: cx, y: cy),
                radius: 28 * unit,
                startAngle: .degrees(205),
                endAngle: .degrees(252),
                clockwise: false
            )
            context.stroke(shine, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 3.5 * unit, lineCap: .round))

            // Cute little celebratory star/sprout tuft on top of Bud's upper stem
            let starCenter = pt(0, -54)
            var star = Path()
            let outerR = 7.5 * unit, innerR = 3.2 * unit
            for i in 0..<8 {
                let angle = Double(i) * .pi / 4.0 - .pi / 2.0
                let r = i % 2 == 0 ? outerR : innerR
                let p = CGPoint(x: starCenter.x + cos(angle) * r, y: starCenter.y + sin(angle) * r)
                if i == 0 { star.move(to: p) } else { star.addLine(to: p) }
            }
            star.closeSubpath()
            let starColor = mood == .comfort ? Color(red: 0.52, green: 0.88, blue: 0.98) : Color(red: 0.45, green: 0.94, blue: 0.68)
            context.fill(star, with: .color(starColor))

            // Expressive face (dark rounded ink + white eye glint + rosy cheeks)
            let ink = Color(red: 0.08, green: 0.07, blue: 0.11)
            let cheek = Color(red: 1.0, green: 0.48, blue: 0.56).opacity(mood == .comfort ? 0.55 : 0.7)

            // Rosy cheeks
            for dx in [-14.0, 14.0] {
                let cheekRect = CGRect(x: cx + (dx - 4.5) * unit, y: cy + 3.5 * unit, width: 9 * unit, height: 5.5 * unit)
                context.fill(Path(ellipseIn: cheekRect), with: .color(cheek))
            }

            func drawEye(xOffset: CGFloat, forceArc: Bool = false) {
                let ex = cx + xOffset * unit
                let ey = cy - 5.0 * unit
                if isBlinking {
                    var p = Path()
                    p.move(to: CGPoint(x: ex - 4.5 * unit, y: ey))
                    p.addQuadCurve(to: CGPoint(x: ex + 4.5 * unit, y: ey), control: CGPoint(x: ex, y: ey + 2.2 * unit))
                    context.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 2.6 * unit, lineCap: .round))
                } else if forceArc {
                    var p = Path()
                    p.move(to: CGPoint(x: ex - 5.0 * unit, y: ey + 1.5 * unit))
                    p.addQuadCurve(to: CGPoint(x: ex + 5.0 * unit, y: ey + 1.5 * unit), control: CGPoint(x: ex, y: ey - 5.5 * unit))
                    context.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 2.8 * unit, lineCap: .round))
                } else {
                    let eyeRect = CGRect(x: ex - 4.2 * unit, y: ey - 6.0 * unit, width: 8.4 * unit, height: 11.5 * unit)
                    context.fill(Path(roundedRect: eyeRect, cornerRadius: 4.2 * unit), with: .color(ink))
                    let glintRect = CGRect(x: ex - 0.6 * unit, y: ey - 4.5 * unit, width: 3.4 * unit, height: 3.4 * unit)
                    context.fill(Path(ellipseIn: glintRect), with: .color(.white))
                }
            }

            switch mood {
            case .cheer:
                drawEye(xOffset: -8.5)
                drawEye(xOffset: 8.5)
                var smile = Path()
                smile.move(to: pt(-7.5, 5.5))
                smile.addQuadCurve(to: pt(7.5, 5.5), control: pt(0, 14.5))
                context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 3.0 * unit, lineCap: .round))

            case .hype:
                drawEye(xOffset: -8.5, forceArc: true)
                drawEye(xOffset: 8.5, forceArc: true)
                var mouth = Path()
                mouth.move(to: pt(-7.5, 4.5))
                mouth.addLine(to: pt(7.5, 4.5))
                mouth.addQuadCurve(to: pt(0, 14.5), control: pt(6.5, 14.5))
                mouth.addQuadCurve(to: pt(-7.5, 4.5), control: pt(-6.5, 14.5))
                context.fill(mouth, with: .color(ink))
                context.fill(Path(ellipseIn: CGRect(x: cx - 3.5 * unit, y: cy + 9.5 * unit, width: 7 * unit, height: 3.5 * unit)), with: .color(Color(red: 1, green: 0.45, blue: 0.58)))

            case .wink:
                drawEye(xOffset: -8.5)
                drawEye(xOffset: 8.5, forceArc: true)
                var smile = Path()
                smile.move(to: pt(-7.0, 5.5))
                smile.addQuadCurve(to: pt(8.0, 4.5), control: pt(0.5, 14.0))
                context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 3.0 * unit, lineCap: .round))

            case .comfort:
                drawEye(xOffset: -8.5)
                drawEye(xOffset: 8.5)
                // Gentle raised comforting brows
                var lb = Path()
                lb.move(to: pt(-13.5, -14.0))
                lb.addQuadCurve(to: pt(-5.0, -16.0), control: pt(-9.5, -16.5))
                context.stroke(lb, with: .color(ink), style: StrokeStyle(lineWidth: 2.3 * unit, lineCap: .round))
                var rb = Path()
                rb.move(to: pt(13.5, -14.0))
                rb.addQuadCurve(to: pt(5.0, -16.0), control: pt(9.5, -16.5))
                context.stroke(rb, with: .color(ink), style: StrokeStyle(lineWidth: 2.3 * unit, lineCap: .round))
                // Warm reassuring smile
                var smile = Path()
                smile.move(to: pt(-6.5, 6.5))
                smile.addQuadCurve(to: pt(6.5, 6.5), control: pt(0, 12.2))
                context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 2.8 * unit, lineCap: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Animated, tappable Bud (`¢`) mascot who bounces, blinks, flips, and bursts with sparkles.
struct LivingBud: View {
    var mood: BudMood = .cheer
    var isAlive: Bool = true
    var size: CGFloat = 64
    var flipTrigger: Int = 0
    var accent: Color = Color(red: 0.98, green: 0.72, blue: 0.22)
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isBlinking = false

    private struct FlipPose {
        var y: CGFloat = 0
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var tilt: Double = 0
    }

    var body: some View {
        let moves = isAlive && !reducesMotion
        BudGlyphView(mood: mood, isBlinking: isBlinking, accent: accent)
            .frame(width: size, height: size)
            .phaseAnimator(moves ? [false, true] : [false]) { view, up in
                view
                    .rotationEffect(.degrees(up ? -3.2 : 2.2), anchor: .bottom)
                    .scaleEffect(x: up ? 1.02 : 0.99, y: up ? 1.04 : 0.97, anchor: .bottom)
                    .offset(y: up ? -3 : 0)
            } animation: { _ in
                .easeInOut(duration: 1.25)
            }
            .keyframeAnimator(initialValue: FlipPose(), trigger: reducesMotion ? 0 : flipTrigger) { view, pose in
                view
                    .scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom)
                    .rotationEffect(.degrees(pose.tilt), anchor: .center)
                    .offset(y: pose.y)
            } keyframes: { _ in
                KeyframeTrack(\.scaleY) {
                    CubicKeyframe(0.84, duration: 0.09)
                    CubicKeyframe(1.12, duration: 0.14)
                    SpringKeyframe(1.0, duration: 0.34)
                }
                KeyframeTrack(\.scaleX) {
                    CubicKeyframe(1.14, duration: 0.09)
                    CubicKeyframe(0.15, duration: 0.12)
                    CubicKeyframe(-0.95, duration: 0.12)
                    CubicKeyframe(0.15, duration: 0.10)
                    SpringKeyframe(1.0, duration: 0.25)
                }
                KeyframeTrack(\.y) {
                    CubicKeyframe(2, duration: 0.09)
                    CubicKeyframe(-22, duration: 0.18)
                    SpringKeyframe(0, duration: 0.36)
                }
                KeyframeTrack(\.tilt) {
                    CubicKeyframe(-8, duration: 0.12)
                    CubicKeyframe(10, duration: 0.18)
                    SpringKeyframe(0, duration: 0.28)
                }
            }
            .task(id: moves) {
                guard moves else { isBlinking = false; return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(.random(in: 2.0...4.8)))
                    isBlinking = true
                    try? await Task.sleep(for: .milliseconds(120))
                    isBlinking = false
                }
            }
            .accessibilityHidden(true)
    }
}

/// Playful coin & star sparkle burst for celebrations and interactive taps.
struct BudSparkleBurst: View {
    var trigger: Int
    var tint: Color = Color(red: 0.86, green: 0.54, blue: 0.26)
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isBursting = false

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { index in
                let angle = Double(index) / 12.0 * 2.0 * .pi
                let distance: CGFloat = index.isMultiple(of: 2) ? 58 : 40
                Image(systemName: index % 3 == 0 ? "centsign.circle.fill" : index % 3 == 1 ? "sparkle" : "star.fill")
                    .font(.system(size: index % 2 == 0 ? 15 : 11, weight: .bold))
                    .foregroundStyle([tint, .mint, .pink, .yellow][index % 4])
                    .scaleEffect(isBursting ? 0.65 : 0.2)
                    .rotationEffect(.degrees(isBursting ? 180 : 0))
                    .offset(x: isBursting ? cos(angle) * distance : 0, y: isBursting ? sin(angle) * distance : 0)
                    .opacity(isBursting ? 0 : 0.95)
            }
        }
        .onChange(of: trigger) { _, _ in
            guard !reducesMotion else { return }
            isBursting = false
            withAnimation(.easeOut(duration: 0.85)) {
                isBursting = true
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Buddy ($) & Bud (¢) Financial Advisor Engine

struct BudTreatIdea: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let estimatedCost: Double
}

struct BudPlanStep: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let icon: String
}

struct BounceBackSimulation: Equatable, Sendable {
    let startingGap: Double
    let projectedRecovery: Double
    let remainingGap: Double
    let dailyRecoveryBudget: Double
    let recoveryProgress: Double
}

enum BuddyBudSituation: Equatable, Sendable {
    case overBudget(overBy: Double, dailyRecoveryTarget: Double, suggestedCutPerWeek: Double, quietDaysSuggested: Int)
    case treatYourself(headroomToday: Double, safeTreatCap: Double, budgetUsedPercent: Int, treatIdea: BudTreatIdea)
    case steady(safeDaily: Double, budgetUsedPercent: Int)
}

struct BuddyBudBrief: Equatable, Sendable {
    let situation: BuddyBudSituation
    let buddyHeadline: String
    let buddyDetail: String
    let budHeadline: String
    let budDetail: String
    let budMood: BudMood
    let buddyMood: BuddyMood
    let planSteps: [BudPlanStep]
    let treatIdeas: [BudTreatIdea]

    var isOverBudget: Bool {
        if case .overBudget = situation { return true }
        return false
    }

    var canTreatYourself: Bool {
        if case .treatYourself = situation { return true }
        return false
    }
}

enum BuddyAndBudAdvisor {
    static let treatCatalog: [BudTreatIdea] = [
        BudTreatIdea(id: "coffee", title: "Specialty Coffee or Matcha", detail: "A guilt-free café stop to recharge.", icon: "cup.and.saucer.fill", estimatedCost: 6),
        BudTreatIdea(id: "pastry", title: "Bakery Sweet Treat", detail: "Grab your favourite croissant or dessert.", icon: "birthday.cake.fill", estimatedCost: 8),
        BudTreatIdea(id: "boba", title: "Boba & Snack Run", detail: "Celebrate keeping your numbers green.", icon: "takeoutbag.and.cup.and.straw.fill", estimatedCost: 12),
        BudTreatIdea(id: "lunch", title: "Cozy Solo Lunch", detail: "Skip leftovers today — you earned it.", icon: "fork.knife", estimatedCost: 18),
        BudTreatIdea(id: "movie", title: "Movie Night & Popcorn", detail: "Treat yourself to an easy evening out.", icon: "popcorn.fill", estimatedCost: 24),
        BudTreatIdea(id: "splurge", title: "Mini Wishlist Pick", detail: "Pick up a small thing you've been eyeing.", icon: "gift.fill", estimatedCost: 32)
    ]

    static func simulateBounceBack(overBy: Double, daysRemaining: Int, quietDays: Int, dailyTrim: Double) -> BounceBackSimulation {
        let gap = max(0, overBy)
        let days = max(1, daysRemaining)
        let baselineDailyPace = gap / Double(days)
        let savedFromQuiet = Double(max(0, quietDays)) * max(12, baselineDailyPace * 2.2)
        let savedFromTrim = Double(max(0, days - max(0, quietDays))) * max(0, dailyTrim)
        let recovery = savedFromQuiet + savedFromTrim
        let left = max(0, gap - recovery)
        let progress = gap > 0 ? min(1.0, recovery / gap) : 1.0
        let dailyTarget = max(0, (gap - savedFromQuiet) / Double(days))
        return BounceBackSimulation(
            startingGap: gap,
            projectedRecovery: recovery,
            remainingGap: left,
            dailyRecoveryBudget: dailyTarget,
            recoveryProgress: progress
        )
    }

    static func analyze(
        totalBudgetLimit: Double,
        totalExpense: Double,
        safeToSpendToday: Double,
        daysRemainingInMonth: Int,
        totalIncome: Double,
        savingsTotal: Double,
        todaySpend: Double,
        topOverCategoryName: String? = nil,
        topOverCategoryAmount: Double = 0,
        moneyFormatter: (Double) -> String = { String(format: "$%.0f", $0) },
        l: (String) -> String = { $0 }
    ) -> BuddyBudBrief {
        let daysLeft = max(1, daysRemainingInMonth)
        let usedPct = totalBudgetLimit > 0 ? Int(((totalExpense / totalBudgetLimit) * 100).rounded()) : 0

        // 1. Over-budget / overspending mode -> Buddy is realistic, Bud comforts & helps plan ahead
        if totalBudgetLimit > 0, totalExpense > totalBudgetLimit {
            let overBy = totalExpense - totalBudgetLimit
            let dailyRecoveryTarget = max(5, overBy / Double(daysLeft))
            let weeksLeft = max(1.0, Double(daysLeft) / 7.0)
            let cutPerWeek = overBy / weeksLeft
            let quietDays = min(5, max(1, Int((overBy / 25.0).rounded(.up))))

            let buddyHeadline = "\(l("Over plan by")) \(moneyFormatter(overBy))"
            let buddyDetail: String = {
                if let cat = topOverCategoryName, topOverCategoryAmount > 0 {
                    return "\(cat) \(l("is running ahead by")) \(moneyFormatter(topOverCategoryAmount)). \(l("Keep non-essential spending tight for the next")) \(daysLeft) \(l(daysLeft == 1 ? "day" : "days"))."
                }
                return "\(l("Budget is at")) \(usedPct)%. \(l("Aim to hold extra spending around")) \(moneyFormatter(cutPerWeek))/\(l("wk recovery pace"))."
            }()

            let budHeadline = l("Deep breath — one bumpy stretch doesn't wreck your month!")
            let budDetail = "\(l("Try")) \(quietDays) \(l(quietDays == 1 ? "quiet no-spend day" : "quiet no-spend days")) \(l("and let's map a gentle bounce-back together."))"

            var steps: [BudPlanStep] = [
                BudPlanStep(
                    id: "quiet",
                    title: "\(l("Pick")) \(quietDays) \(l(quietDays == 1 ? "No-Spend Day" : "No-Spend Days"))",
                    detail: l("Zero impulse taps gives your budget instant breathing room."),
                    icon: "leaf.fill"
                ),
                BudPlanStep(
                    id: "trim",
                    title: "\(l("Aim for")) \(moneyFormatter(cutPerWeek))/\(l("wk trim"))",
                    detail: l("Pause one takeout or cart checkout until next payday."),
                    icon: "slider.horizontal.3"
                ),
                BudPlanStep(
                    id: "plan",
                    title: l("Adjust Next Month's Limits"),
                    detail: l("Set realistic category caps in Plan so it feels effortless."),
                    icon: "calendar.badge.checkmark"
                )
            ]
            if let cat = topOverCategoryName, topOverCategoryAmount > 0 {
                steps.insert(
                    BudPlanStep(
                        id: "cat",
                        title: "\(l("Cool down")) \(cat)",
                        detail: "\(l("Running")) \(moneyFormatter(topOverCategoryAmount)) \(l("over cap right now."))",
                        icon: "flame.fill"
                    ),
                    at: 0
                )
            }

            return BuddyBudBrief(
                situation: .overBudget(
                    overBy: overBy,
                    dailyRecoveryTarget: dailyRecoveryTarget,
                    suggestedCutPerWeek: cutPerWeek,
                    quietDaysSuggested: quietDays
                ),
                buddyHeadline: buddyHeadline,
                buddyDetail: buddyDetail,
                budHeadline: budHeadline,
                budDetail: budDetail,
                budMood: .comfort,
                buddyMood: .worried,
                planSteps: steps,
                treatIdeas: []
            )
        }

        // 2. Doing well / under budget with healthy headroom -> Buddy confirms, Bud says "Treat yourself!"
        let remaining = max(0, totalBudgetLimit - totalExpense)
        let healthyBudgetRatio = totalBudgetLimit > 0 && totalExpense <= totalBudgetLimit * 0.85 && safeToSpendToday >= 10 && remaining >= 15
        let healthyCashSurplus = totalBudgetLimit == 0 && totalIncome > totalExpense && (totalIncome - totalExpense) >= 40 && safeToSpendToday >= 10

        if healthyBudgetRatio || healthyCashSurplus {
            let capBase = min(safeToSpendToday * 0.55, 32.0)
            let cappedMax = totalBudgetLimit > 0 ? min(capBase, remaining * 0.25) : capBase
            let safeTreatCap = max(5.0, (cappedMax).rounded())
            let fittingTreats = treatCatalog.filter { $0.estimatedCost <= safeTreatCap }
            let options = fittingTreats.isEmpty ? [treatCatalog[0]] : fittingTreats
            let featured = options.last ?? treatCatalog[0]

            let buddyHeadline = totalBudgetLimit > 0
                ? "\(usedPct)% \(l("used")) · \(moneyFormatter(safeToSpendToday))/\(l("day"))"
                : "\(moneyFormatter(totalIncome - totalExpense)) \(l("ahead this month"))"
            let buddyDetail = l("Pacing looks solid. You have clean room without touching your bills or goals.")

            let budHeadline = l("You're crushing it — go treat yourself!")
            let budDetail = "\(l("You've got")) \(moneyFormatter(safeTreatCap)) \(l("of guilt-free fun room today (like a")) \(l(featured.title)))."

            let steps: [BudPlanStep] = [
                BudPlanStep(
                    id: "treat",
                    title: "\(l("Guilt-free treat up to")) \(moneyFormatter(safeTreatCap))",
                    detail: l("Enjoy the win — rewarding good habits keeps momentum alive!"),
                    icon: "party.popper.fill"
                ),
                BudPlanStep(
                    id: "save",
                    title: l("Or bank part into a Goal"),
                    detail: savingsTotal > 0 ? l("Drop half into savings and keep Buddy's sprout blooming.") : l("Start a small goal to lock in your momentum."),
                    icon: "sparkles"
                )
            ]

            return BuddyBudBrief(
                situation: .treatYourself(
                    headroomToday: safeToSpendToday,
                    safeTreatCap: safeTreatCap,
                    budgetUsedPercent: usedPct,
                    treatIdea: featured
                ),
                buddyHeadline: buddyHeadline,
                buddyDetail: buddyDetail,
                budHeadline: budHeadline,
                budDetail: budDetail,
                budMood: .hype,
                buddyMood: .happy,
                planSteps: steps,
                treatIdeas: options
            )
        }

        // 3. Steady / Early setup mode
        let buddyHeadline = totalBudgetLimit > 0
            ? "\(moneyFormatter(safeToSpendToday))/\(l("day safe pace"))"
            : l("Set category caps for sharper pacing")
        let buddyDetail = totalBudgetLimit > 0
            ? "\(usedPct)% \(l("of monthly plan used with")) \(daysLeft) \(l(daysLeft == 1 ? "day" : "days")) \(l("left"))."
            : l("Add budgets or income in Plan so Buddy & Bud can guide every dollar and cent.")

        let budHeadline = l("You're keeping it steady — every cent counts!")
        let budDetail = todaySpend <= 0
            ? l("Clean sheet today so far! Tap Bud anytime to plan ahead or peek at goals.")
            : l("Want a mini game plan for the rest of the week? Let's map it out.")

        let steps = [
            BudPlanStep(id: "check", title: l("Check Upcoming Bills"), detail: l("Make sure fixed bills stay tucked away first."), icon: "calendar"),
            BudPlanStep(id: "micro", title: l("Tuck Away Spare Change"), detail: l("Even $5 toward a savings goal keeps your streak glowing."), icon: "centsign.circle.fill")
        ]

        return BuddyBudBrief(
            situation: .steady(safeDaily: safeToSpendToday, budgetUsedPercent: usedPct),
            buddyHeadline: buddyHeadline,
            buddyDetail: buddyDetail,
            budHeadline: budHeadline,
            budDetail: budDetail,
            budMood: .cheer,
            buddyMood: .smile,
            planSteps: steps,
            treatIdeas: [treatCatalog[0]]
        )
    }
}

extension AppDataStore {
    var buddyBudBrief: BuddyBudBrief {
        let overCat = categories
            .map { (name: $0.name, over: spentForCategory(id: $0.id) - $0.budgetLimit) }
            .filter { $0.over > 0 }
            .max { $0.over < $1.over }

        return BuddyAndBudAdvisor.analyze(
            totalBudgetLimit: totalBudgetLimit,
            totalExpense: totalExpense,
            safeToSpendToday: safeToSpendToday,
            daysRemainingInMonth: daysRemainingInMonth,
            totalIncome: totalIncome,
            savingsTotal: totalSavingsAccumulated,
            todaySpend: todaySpend,
            topOverCategoryName: overCat?.name,
            topOverCategoryAmount: overCat?.over ?? 0,
            moneyFormatter: { self.money($0) },
            l: self.l
        )
    }
}

// MARK: - Interactive Buddy & Bud Dashboard Card

struct BuddyAndBudCard: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @AppStorage(BudCoinStyle.key) private var coinStyle = BudCoinStyle.bronzeCoin
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var onOpenPlan: () -> Void = {}
    var onOpenBudgets: () -> Void = {}
    var onOpenAddExpense: () -> Void = {}
    var onOpenCoach: () -> Void = {}

    @State private var budFlipCount = 0
    @State private var sparkleCount = 0
    @State private var banterIndex = 0
    @State private var showingSheet = false
    @State private var boostedMessage: String?

    private static let buddyQuips = [
        "Keep fixed bills covered first.",
        "Steady daily pace beats guesswork.",
        "Every dollar has a job today.",
        "Check your plan before big buys."
    ]

    private static let budComfortQuips = [
        "Hey! One messy day doesn't define your month.",
        "We'll bounce back smoother together — I promise!",
        "No guilt spirals here — just one calm next step.",
        "Let's pick one quiet day and reset the vibe!"
    ]

    private static let budWinQuips = [
        "Look at those green numbers! Treat yourself!",
        "Your wallet's doing a happy dance today!",
        "Budget superstar! Coffee or pastry on your pace?",
        "Bronze cents make rich dollars — celebrate wisely!"
    ]

    var body: some View {
        let brief = store.buddyBudBrief
        let highlight = brief.isOverBudget
            ? Color.orange
            : brief.canTreatYourself
            ? Color(red: 0.35, green: 0.92, blue: 0.65)
            : store.activeAccent.inkHighlight

        VStack(alignment: .leading, spacing: 14) {
            // Header row
            HStack(spacing: 8) {
                Label(store.l("Buddy & Bud"), systemImage: "sparkles")
                    .font(.system(.caption, design: .rounded, weight: .black))
                    .tracking(0.6)
                    .foregroundStyle(highlight)
                    .textCase(.uppercase)

                Spacer()

                Button {
                    showingSheet = true
                    H2Haptic.tap()
                } label: {
                    HStack(spacing: 4) {
                        Text(store.l(brief.isOverBudget ? "Plan Ahead" : brief.canTreatYourself ? "Treat Yourself" : "Duo Check-In"))
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(highlight)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(highlight.opacity(0.16), in: Capsule())
                }
                .buttonStyle(.h2Press)
            }

            // Interactive Mascots + Voices
            HStack(alignment: .center, spacing: 12) {
                // Interactive Tappable Buddy ($) + Bud (¢) stage
                Button {
                    withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.65)) {
                        banterIndex += 1
                        budFlipCount += 1
                        sparkleCount += 1
                    }
                    BuddyReactor.shared.poke()
                    H2Haptic.tap()
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        BudSparkleBurst(trigger: sparkleCount)
                            .frame(width: 100, height: 100)

                        HStack(alignment: .bottom, spacing: -10) {
                            LivingBuddy(
                                picture: Image(SeasonLook.outfit(icon).buddy),
                                mood: brief.buddyMood,
                                hasLightFace: SeasonLook.outfit(icon) == .white,
                                growth: store.buddyStage
                            )
                            .frame(height: 82)
                            .modifier(BuddyJump())

                            LivingBud(
                                mood: banterIndex > 0 && banterIndex.isMultiple(of: 2) ? .wink : brief.budMood,
                                size: 54,
                                flipTrigger: budFlipCount,
                                accent: brief.isOverBudget ? Color(red: 1.0, green: 0.68, blue: 0.35) : Color(red: 0.98, green: 0.78, blue: 0.24)
                            )
                            .offset(y: 2)
                        }
                        .padding(.horizontal, 6)
                    }
                    .frame(width: 108, height: 92)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(highlight.opacity(0.10))
                    )
                }
                .buttonStyle(.h2Press)
                .accessibilityLabel(store.l("Tap Buddy and Bud"))

                VStack(alignment: .leading, spacing: 8) {
                    // Buddy ($) serious line
                    HStack(alignment: .top, spacing: 6) {
                        Text("$")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(store.activeAccent.primary, in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(brief.buddyHeadline)
                                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                .foregroundStyle(H2Theme.primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text(banterIndex > 0 && banterIndex % 3 == 1 ? store.l(Self.buddyQuips[banterIndex % Self.buddyQuips.count]) : brief.buddyDetail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }

                    // Bud (¢) fun/comfort line
                    HStack(alignment: .top, spacing: 6) {
                        BudCoinBadge(size: 19)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(banterIndex > 0 && banterIndex % 2 == 1
                                 ? store.l(brief.isOverBudget ? Self.budComfortQuips[banterIndex % Self.budComfortQuips.count] : Self.budWinQuips[banterIndex % Self.budWinQuips.count])
                                 : brief.budHeadline)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(highlight)
                                .lineLimit(2)
                                .minimumScaleFactor(0.85)
                            Text(brief.budDetail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let boostedMessage {
                Label(boostedMessage, systemImage: "checkmark.seal.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.green)
                    .transition(.scale.combined(with: .opacity))
            }

            // Action strip
            HStack(spacing: 8) {
                Button {
                    showingSheet = true
                    H2Haptic.tap()
                } label: {
                    Label(
                        store.l(brief.isOverBudget ? "Map Bounce-Back" : brief.canTreatYourself ? "Pick a Treat" : "Plan Ahead"),
                        systemImage: brief.isOverBudget ? "wand.and.stars" : brief.canTreatYourself ? "gift.fill" : "sparkles"
                    )
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .foregroundStyle(brief.canTreatYourself ? Color.black : Color.white)
                    .background(brief.canTreatYourself ? Color(red: 0.35, green: 0.92, blue: 0.65) : store.activeAccent.primary, in: Capsule())
                }
                .buttonStyle(.h2Press)

                if brief.canTreatYourself, let goal = store.savingsGoals.first {
                    Button {
                        store.contributeToGoal(id: goal.id, amount: 10)
                        sparkleCount += 1
                        budFlipCount += 1
                        H2Haptic.success()
                        withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.75)) {
                            boostedMessage = "\(store.l("Added")) \(store.money(10)) \(store.l("to")) \(goal.name)!"
                        }
                    } label: {
                        Label("+10 \(goal.name)", systemImage: "leaf.fill")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .foregroundStyle(highlight)
                            .background(highlight.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.h2Press)
                } else {
                    Button {
                        onOpenBudgets()
                        H2Haptic.tap()
                    } label: {
                        Label(store.l("Budgets"), systemImage: "chart.pie.fill")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .foregroundStyle(H2Theme.primaryText)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                    }
                    .buttonStyle(.h2Press)
                }
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
        .sheet(isPresented: $showingSheet) {
            BuddyAndBudSheet(
                onOpenPlan: { showingSheet = false; onOpenPlan() },
                onOpenBudgets: { showingSheet = false; onOpenBudgets() },
                onOpenAddExpense: { showingSheet = false; onOpenAddExpense() },
                onOpenCoach: { showingSheet = false; onOpenCoach() }
            )
            .h2Sheet(store)
        }
    }
}

// MARK: - Compact Duo Banner (Budgets, Plan & AI Coach)

struct BuddyBudCompactBanner: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @State private var budFlip = 0
    @State private var sparkles = 0
    @State private var showingSheet = false

    var body: some View {
        let brief = store.buddyBudBrief
        let accentTint = brief.isOverBudget
            ? Color.orange
            : brief.canTreatYourself
            ? Color(red: 0.35, green: 0.92, blue: 0.65)
            : store.activeAccent.inkHighlight

        Button {
            budFlip += 1
            sparkles += 1
            H2Haptic.tap()
            showingSheet = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    BudSparkleBurst(trigger: sparkles)
                        .frame(width: 68, height: 68)
                    HStack(alignment: .bottom, spacing: -8) {
                        LivingBuddy(
                            picture: Image(SeasonLook.outfit(icon).buddy),
                            mood: brief.buddyMood,
                            hasLightFace: SeasonLook.outfit(icon) == .white,
                            growth: store.buddyStage
                        )
                        .frame(height: 52)
                        LivingBud(
                            mood: brief.budMood,
                            size: 38,
                            flipTrigger: budFlip
                        )
                    }
                }
                .frame(width: 72, height: 56)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            BudCoinBadge(size: 14)
                            Text(store.l("Bud ¢"))
                        }
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(Color(red: 0.95, green: 0.74, blue: 0.50))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color(red: 0.76, green: 0.44, blue: 0.20).opacity(0.24), in: Capsule())
                        Text(brief.isOverBudget ? store.l("Comfort & Plan") : brief.canTreatYourself ? store.l("Treat Yourself!") : store.l("Sidekick Note"))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(accentTint)
                    }
                    Text(brief.budHeadline)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(brief.buddyHeadline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right.circle.fill")
                    .font(.title3)
                    .foregroundStyle(accentTint)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
        }
        .buttonStyle(.h2Press)
        .sheet(isPresented: $showingSheet) {
            BuddyAndBudSheet()
                .h2Sheet(store)
        }
    }
}

// MARK: - Full Interactive Buddy ($) & Bud (¢) Studio Sheet

struct BuddyAndBudSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @AppStorage(BudCoinStyle.key) private var coinStyle = BudCoinStyle.bronzeCoin
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var onOpenPlan: () -> Void = {}
    var onOpenBudgets: () -> Void = {}
    var onOpenAddExpense: () -> Void = {}
    var onOpenCoach: () -> Void = {}

    @State private var budFlip = 0
    @State private var sparkles = 0
    @State private var quietDays = 2
    @State private var dailyTrim: Double = 15
    @State private var selectedTreatIndex = 0
    @State private var claimedTreat = false
    @State private var savedTreatMessage: String?

    private var brief: BuddyBudBrief { store.buddyBudBrief }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        duoStageHeader
                        voicesComparisonCards

                        if brief.isOverBudget {
                            bounceBackPlannerCard
                        } else if brief.canTreatYourself {
                            treatYourselfCard
                        } else {
                            steadyPlanCard
                        }

                        nextStepsCard
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Buddy & Bud"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
        .onAppear {
            if case .overBudget(_, _, _, let suggestedQuiet) = brief.situation {
                quietDays = suggestedQuiet
            }
            if !brief.treatIdeas.isEmpty {
                selectedTreatIndex = brief.treatIdeas.count - 1
            }
        }
    }

    private var duoStageHeader: some View {
        VStack(spacing: 10) {
            ZStack {
                BudSparkleBurst(trigger: sparkles)
                    .frame(width: 220, height: 150)

                HStack(alignment: .bottom, spacing: 6) {
                    Button {
                        BuddyReactor.shared.poke()
                        H2Haptic.tap()
                    } label: {
                        LivingBuddy(
                            picture: Image(SeasonLook.outfit(icon).buddy),
                            mood: brief.buddyMood,
                            hasLightFace: SeasonLook.outfit(icon) == .white,
                            growth: store.buddyStage
                        )
                        .frame(height: 128)
                        .modifier(BuddyJump())
                    }
                    .buttonStyle(.plain)

                    Button {
                        budFlip += 1
                        sparkles += 1
                        H2Haptic.success()
                    } label: {
                        LivingBud(
                            mood: claimedTreat ? .hype : brief.budMood,
                            size: 86,
                            flipTrigger: budFlip
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(store.l("Tap Buddy ($) or Bud (¢) to bounce!"))
                .font(.caption.bold())
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button {
                    budFlip += 1
                    sparkles += 1
                    H2Haptic.success()
                } label: {
                    Label(store.l("Toss Bud Coin"), systemImage: "centsign.circle.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .foregroundStyle(.black)
                        .background(Color(red: 0.88, green: 0.57, blue: 0.30), in: Capsule())
                }
                .buttonStyle(.h2Press)

                Picker(store.l("Coin Style"), selection: $coinStyle) {
                    ForEach(BudCoinStyle.allCases) { style in
                        Text(store.l(style.rawValue)).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 210)
            }
            .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .h2ObsidianCard(cornerRadius: 24, accent: store.activeAccent)
    }

    private var voicesComparisonCards: some View {
        VStack(spacing: 10) {
            // Buddy ($)
            HStack(alignment: .top, spacing: 12) {
                Text("$")
                    .font(.system(.headline, design: .rounded, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(store.activeAccent.primary, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("Buddy's Serious Read"))
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    Text(brief.buddyHeadline)
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .foregroundStyle(H2Theme.primaryText)
                    Text(brief.buddyDetail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

            // Bud (¢)
            HStack(alignment: .top, spacing: 12) {
                BudCoinBadge(size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("Bud's Vibe Check"))
                        .font(.caption.bold())
                        .foregroundStyle(Color(red: 0.98, green: 0.78, blue: 0.24))
                    Text(brief.budHeadline)
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .foregroundStyle(H2Theme.primaryText)
                    Text(brief.budDetail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        }
    }

    @ViewBuilder
    private var bounceBackPlannerCard: some View {
        if case .overBudget(let overBy, _, _, _) = brief.situation {
            let sim = BuddyAndBudAdvisor.simulateBounceBack(
                overBy: overBy,
                daysRemaining: store.daysRemainingInMonth,
                quietDays: quietDays,
                dailyTrim: dailyTrim
            )

            VStack(alignment: .leading, spacing: 12) {
                Label(store.l("Bud's Bounce-Back Planner"), systemImage: "wand.and.stars")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(.orange)

                // Animated recovery progress bar
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(store.l("Recovery Goal"))
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(sim.recoveryProgress * 100))% \(store.l("covered"))")
                            .font(.caption.bold())
                            .foregroundStyle(sim.recoveryProgress >= 1 ? .green : .orange)
                            .contentTransition(.numericText())
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(H2Theme.trackFill)
                            Capsule()
                                .fill(LinearGradient(colors: [.orange, .green], startPoint: .leading, endPoint: .trailing))
                                .frame(width: geo.size.width * CGFloat(sim.recoveryProgress))
                                .animation(reducesMotion ? nil : .spring(response: 0.4, dampingFraction: 0.78), value: sim.recoveryProgress)
                        }
                    }
                    .frame(height: 10)
                }

                // Quiet no-spend days picker
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(store.l("Quiet No-Spend Days"))
                            .font(.subheadline.bold())
                        Spacer()
                        Text("\(quietDays) \(store.l(quietDays == 1 ? "day" : "days"))")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    HStack(spacing: 8) {
                        ForEach([0, 1, 2, 3, 5], id: \.self) { count in
                            Button {
                                withAnimation { quietDays = count }
                                budFlip += 1
                                H2Haptic.tap()
                            } label: {
                                Text("\(count)d")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .foregroundStyle(quietDays == count ? Color.black : H2Theme.primaryText)
                                    .background(quietDays == count ? Color(red: 0.98, green: 0.78, blue: 0.24) : H2Theme.obsidianElevated, in: Capsule())
                            }
                            .buttonStyle(.h2Press)
                        }
                    }
                }

                // Daily trim picker
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(store.l("Daily Trim Target"))
                            .font(.subheadline.bold())
                        Spacer()
                        Text("\(store.money(dailyTrim))/\(store.l("day"))")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(.green)
                    }
                    HStack(spacing: 8) {
                        ForEach([0.0, 5.0, 10.0, 15.0, 25.0], id: \.self) { amt in
                            Button {
                                withAnimation { dailyTrim = amt }
                                H2Haptic.tap()
                            } label: {
                                Text(store.money(amt))
                                    .font(.caption.bold())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .foregroundStyle(dailyTrim == amt ? Color.white : H2Theme.primaryText)
                                    .background(dailyTrim == amt ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                            }
                            .buttonStyle(.h2Press)
                        }
                    }
                }

                Text(sim.remainingGap <= 0.5
                     ? store.l("Awesome! That combo wipes out the whole overspend — easy comeback!")
                     : "\(store.l("Recovers")) \(store.money(sim.projectedRecovery)) — \(store.money(sim.remainingGap)) \(store.l("to watch gently."))")
                    .font(.caption.bold())
                    .foregroundStyle(sim.remainingGap <= 0.5 ? .green : .secondary)
            }
            .padding(16)
            .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
        }
    }

    @ViewBuilder
    private var treatYourselfCard: some View {
        if case .treatYourself(_, let safeTreatCap, _, _) = brief.situation {
            let ideas = brief.treatIdeas.isEmpty ? BuddyAndBudAdvisor.treatCatalog : brief.treatIdeas
            let activeTreat = ideas[selectedTreatIndex % ideas.count]

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(store.l("Treat Yourself Roulette"), systemImage: "party.popper.fill")
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .foregroundStyle(Color(red: 0.35, green: 0.92, blue: 0.65))
                    Spacer()
                    Text("\(store.l("Up to")) \(store.money(safeTreatCap))")
                        .font(.caption.bold())
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color(red: 0.35, green: 0.92, blue: 0.65), in: Capsule())
                }

                HStack(spacing: 14) {
                    Image(systemName: activeTreat.icon)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Color(red: 0.98, green: 0.78, blue: 0.24))
                        .frame(width: 56, height: 56)
                        .background(Color(red: 0.98, green: 0.78, blue: 0.24).opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.l(activeTreat.title))
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                        Text(store.l(activeTreat.detail))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("~\(store.money(activeTreat.estimatedCost))")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(Color(red: 0.35, green: 0.92, blue: 0.65))
                    }
                    Spacer()
                }
                .padding(12)
                .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                if let savedTreatMessage {
                    Label(savedTreatMessage, systemImage: "checkmark.seal.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                }

                HStack(spacing: 10) {
                    Button {
                        withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) {
                            selectedTreatIndex = (selectedTreatIndex + 1) % ideas.count
                            claimedTreat = false
                        }
                        budFlip += 1
                        sparkles += 1
                        H2Haptic.tap()
                    } label: {
                        Label(store.l("Shuffle Idea"), systemImage: "dice.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                    }
                    .buttonStyle(.h2Press)

                    Button {
                        withAnimation { claimedTreat = true }
                        budFlip += 1
                        sparkles += 1
                        H2Haptic.success()
                        BuddyReactor.shared.feel(.done)
                        savedTreatMessage = store.l("Yay! Enjoy your treat — you earned it!")
                    } label: {
                        Label(store.l("Claim Treat!"), systemImage: "sparkles")
                            .font(.subheadline.bold())
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(Color(red: 0.35, green: 0.92, blue: 0.65), in: Capsule())
                    }
                    .buttonStyle(.h2Press)
                }

                if let goal = store.savingsGoals.first {
                    Button {
                        let boost = min(10.0, safeTreatCap)
                        store.contributeToGoal(id: goal.id, amount: boost)
                        sparkles += 1
                        budFlip += 1
                        H2Haptic.success()
                        withAnimation {
                            savedTreatMessage = "\(store.l("Banked")) \(store.money(boost)) \(store.l("into")) \(goal.name)!"
                        }
                    } label: {
                        Label("\(store.l("Save Instead:")) +\(store.money(min(10.0, safeTreatCap))) → \(goal.name)", systemImage: "leaf.fill")
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .background(store.activeAccent.primary.opacity(0.18), in: Capsule())
                    }
                    .buttonStyle(.h2Press)
                }
            }
            .padding(16)
            .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
        }
    }

    private var steadyPlanCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(store.l("Plan Ahead With Bud"), systemImage: "sparkles")
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .foregroundStyle(Color(red: 0.98, green: 0.78, blue: 0.24))

            HStack(spacing: 10) {
                Button {
                    onOpenPlan()
                } label: {
                    Label(store.l("Open Plan"), systemImage: "calendar")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .foregroundStyle(.white)
                        .background(store.activeAccent.primary, in: Capsule())
                }
                .buttonStyle(.h2Press)

                Button {
                    onOpenCoach()
                } label: {
                    Label(store.l("Ask Buddy & Bud"), systemImage: "bubble.left.and.bubble.right.fill")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(H2Theme.obsidianElevated, in: Capsule())
                }
                .buttonStyle(.h2Press)
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
    }

    private var nextStepsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("Next Friendly Moves")).h2Heading()
            ForEach(brief.planSteps) { step in
                HStack(spacing: 12) {
                    Image(systemName: step.icon)
                        .font(.headline)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .frame(width: 38, height: 38)
                        .background(store.activeAccent.primary.opacity(0.18), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                        Text(step.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(H2Theme.obsidianSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            HStack(spacing: 10) {
                Button {
                    onOpenBudgets()
                } label: {
                    Label(store.l("Budgets"), systemImage: "chart.pie.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(H2Theme.obsidianElevated, in: Capsule())
                }
                .buttonStyle(.h2Press)

                Button {
                    onOpenPlan()
                } label: {
                    Label(store.l("Plan"), systemImage: "calendar")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(H2Theme.obsidianElevated, in: Capsule())
                }
                .buttonStyle(.h2Press)

                Button {
                    onOpenAddExpense()
                } label: {
                    Label(store.l("Log"), systemImage: "plus.circle.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(H2Theme.obsidianElevated, in: Capsule())
                }
                .buttonStyle(.h2Press)
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
    }
}
