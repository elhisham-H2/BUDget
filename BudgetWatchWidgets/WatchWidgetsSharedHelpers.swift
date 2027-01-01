import AppIntents
import SwiftUI
import WidgetKit

enum WatchWidgetLook {
    static var fill: Color { Color(hexString: BudgetSharedBridge.accentHexes().fill) ?? .purple }
    static var glow: Color { Color(hexString: BudgetSharedBridge.accentHexes().glow) ?? .purple }
}

// MARK: - Apple-Style Concentric Ring Kit ("Like Apple's, But Better")

struct WatchRingMetric: Identifiable {
    let id: String
    let label: String
    let valueText: String
    let progress: Double
    let startColor: Color
    let endColor: Color
    var icon: String? = nil
    var showSliverWhenZero: Bool = true

    init(
        id: String? = nil,
        label: String,
        valueText: String,
        progress: Double,
        startColor: Color,
        endColor: Color? = nil,
        icon: String? = nil,
        showSliverWhenZero: Bool = true
    ) {
        self.id = id ?? label
        self.label = label
        self.valueText = valueText
        self.progress = progress
        self.startColor = startColor
        self.endColor = endColor ?? startColor
        self.icon = icon
        self.showSliverWhenZero = showSliverWhenZero
    }

    var clampedProgress: Double {
        let base = min(max(progress, 0), 1)
        return showSliverWhenZero ? max(0.04, base) : base
    }
}

/// Multi-ring concentric Apple Activity-style dial with dual-stop gradients, subtle tracks,
/// glowing end-cap tip pearl, and crisp center telemetry. Automatically adapts for monochrome/accented faces.
struct WatchConcentricRingsDial: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let metrics: [WatchRingMetric]
    var centerTitle: String? = nil
    var centerSubtitle: String? = nil
    var centerIcon: String? = nil
    var isCornerGlyph: Bool = false

    private var activeMetrics: [WatchRingMetric] { Array(metrics.prefix(3)) }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let count = max(1, activeMetrics.count)
            let strokeWidth: CGFloat = {
                if isCornerGlyph {
                    switch count {
                    case 1: return max(2.8, side * 0.17)
                    case 2: return max(2.2, side * 0.135)
                    default: return max(1.8, side * 0.105)
                    }
                } else {
                    switch count {
                    case 1: return max(4.0, side * 0.135)
                    case 2: return max(3.4, side * 0.112)
                    default: return max(2.9, side * 0.095)
                    }
                }
            }()
            let ringGap: CGFloat = isCornerGlyph ? max(1.0, strokeWidth * 0.35) : max(1.6, strokeWidth * 0.42)
            let totalThickness = CGFloat(count) * strokeWidth + CGFloat(max(0, count - 1)) * ringGap
            let centerDiameter = max(8, side - totalThickness * 2 - 2)

            ZStack {
                ForEach(Array(activeMetrics.enumerated()), id: \.element.id) { index, metric in
                    let inset = strokeWidth * 0.5 + CGFloat(index) * (strokeWidth + ringGap)
                    let ringDiameter = max(4, side - inset * 2)
                    let frac = metric.clampedProgress
                    let isFullColor = renderingMode == .fullColor

                    // Track
                    Circle()
                        .stroke(
                            isFullColor ? metric.startColor.opacity(0.22) : Color.white.opacity(0.22 - Double(index) * 0.04),
                            style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                        )
                        .frame(width: ringDiameter, height: ringDiameter)

                    // Active gradient sweep
                    Circle()
                        .trim(from: 0, to: frac)
                        .stroke(
                            isFullColor
                            ? AnyShapeStyle(AngularGradient(
                                gradient: Gradient(colors: [metric.startColor, metric.endColor, metric.startColor]),
                                center: .center,
                                startAngle: .degrees(0),
                                endAngle: .degrees(360 * max(0.2, frac))
                            ))
                            : AnyShapeStyle(Color.white.opacity(1.0 - Double(index) * 0.18)),
                            style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: ringDiameter, height: ringDiameter)
                        .widgetAccentable()

                    // Tip highlight pearl for rings > 12%
                    if !isCornerGlyph && frac > 0.12 {
                        let angle = Angle.degrees(frac * 360.0 - 90.0)
                        let r = ringDiameter * 0.5
                        Circle()
                            .fill(isFullColor ? metric.endColor : Color.white)
                            .frame(width: strokeWidth * 0.92, height: strokeWidth * 0.92)
                            .overlay(
                                Circle().fill(Color.white.opacity(0.65)).frame(width: strokeWidth * 0.36, height: strokeWidth * 0.36)
                            )
                            .offset(
                                x: cos(angle.radians) * r,
                                y: sin(angle.radians) * r
                            )
                    }
                }

                // Inner core readout
                if isCornerGlyph {
                    if let centerIcon {
                        Image(systemName: centerIcon)
                            .font(.system(size: max(7.5, centerDiameter * 0.62), weight: .bold))
                            .foregroundStyle(renderingMode == .fullColor ? (activeMetrics.first?.endColor ?? .white) : .primary)
                            .widgetAccentable()
                    }
                } else if centerTitle != nil || centerIcon != nil || centerSubtitle != nil {
                    VStack(spacing: -0.5) {
                        if let centerIcon, centerTitle == nil {
                            Image(systemName: centerIcon)
                                .font(.system(size: max(9, centerDiameter * 0.50), weight: .bold))
                                .foregroundStyle(renderingMode == .fullColor ? (activeMetrics.first?.endColor ?? .white) : .primary)
                        } else if let centerIcon, centerDiameter >= 20 {
                            Image(systemName: centerIcon)
                                .font(.system(size: max(6.5, centerDiameter * 0.25), weight: .bold))
                                .foregroundStyle(renderingMode == .fullColor ? (activeMetrics.first?.endColor ?? .white) : .secondary)
                        }
                        if let centerTitle {
                            Text(centerTitle)
                                .font(.system(size: max(8.5, centerDiameter * (centerIcon == nil ? 0.44 : 0.36)), weight: .heavy, design: .rounded))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.45)
                        }
                        if let centerSubtitle, centerDiameter >= 22 {
                            Text(centerSubtitle)
                                .font(.system(size: max(5.5, centerDiameter * 0.22), weight: .black, design: .rounded))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                        }
                    }
                    .frame(width: centerDiameter, height: centerDiameter)
                    .widgetAccentable()
                }
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width * 0.5, y: geo.size.height * 0.5)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Rectangular Smart Stack layout: crisp header strip + 3 side-by-side mini rings with live values & captions.
struct WatchRectangularTripleRings: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let headerTitle: String
    let headerIcon: String
    let headerTint: Color
    var badgeText: String? = nil
    let metrics: [WatchRingMetric]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Label(headerTitle, systemImage: headerIcon)
                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                    .foregroundStyle(renderingMode == .fullColor ? headerTint : .primary)
                    .lineLimit(1)
                    .widgetAccentable()
                Spacer(minLength: 2)
                if let badgeText, !badgeText.isEmpty {
                    Text(badgeText)
                        .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 6) {
                ForEach(Array(metrics.prefix(3))) { m in
                    VStack(spacing: 1.5) {
                        WatchConcentricRingsDial(
                            metrics: [m],
                            centerTitle: m.valueText,
                            centerSubtitle: nil,
                            centerIcon: nil,
                            isCornerGlyph: false
                        )
                        .frame(width: 29, height: 29)
                        Text(m.label)
                            .font(.system(size: 7.5, weight: .black, design: .rounded))
                            .foregroundStyle(renderingMode == .fullColor ? m.endColor : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Rectangular Smart Stack layout: Concentric triple dial on left + 3 color-coded live telemetry lines on right.
struct WatchRectangularDialTelemetry: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let headerTitle: String
    let headerTint: Color
    let metrics: [WatchRingMetric]
    var centerTitle: String? = nil
    var centerIcon: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            WatchConcentricRingsDial(
                metrics: metrics,
                centerTitle: centerTitle,
                centerSubtitle: nil,
                centerIcon: centerIcon,
                isCornerGlyph: false
            )
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(headerTitle)
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundStyle(renderingMode == .fullColor ? headerTint : .primary)
                    .lineLimit(1)
                    .widgetAccentable()

                ForEach(Array(metrics.prefix(3))) { m in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(renderingMode == .fullColor ? m.endColor : Color.white)
                            .frame(width: 5, height: 5)
                        Text(m.label)
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text(m.valueText)
                            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Non-wrapping ring empty/placeholder slot for Watch complications across ALL 4 families.
/// Uses single-token short labels in `.accessoryCorner` so watchOS never wraps text across vertical lines.
struct WatchRingEmptySlot: View {
    let family: WidgetFamily
    let icon: String
    let startColor: Color
    let endColor: Color
    let cornerTitle: String
    let circularShort: String
    let fullTitle: String
    let fullSubtitle: String

    var body: some View {
        let placeholderMetric = WatchRingMetric(
            label: circularShort,
            valueText: circularShort,
            progress: 0.08,
            startColor: startColor,
            endColor: endColor,
            icon: icon
        )
        switch family {
        case .accessoryCorner:
            WatchConcentricRingsDial(
                metrics: [placeholderMetric],
                centerIcon: icon,
                isCornerGlyph: true
            )
            .padding(2)
            .widgetLabel {
                Gauge(value: 0, in: 0...1) {
                    Text(cornerTitle)
                } currentValueLabel: {
                    Text("—")
                }
                .tint(endColor)
            }
        case .accessoryCircular:
            WatchConcentricRingsDial(
                metrics: [placeholderMetric],
                centerTitle: circularShort,
                centerIcon: icon
            )
        case .accessoryInline:
            Label(cornerTitle, systemImage: icon)
        default:
            HStack(spacing: 8) {
                WatchConcentricRingsDial(
                    metrics: [placeholderMetric],
                    centerIcon: icon
                )
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(fullTitle)
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(endColor)
                        .lineLimit(1)
                    Text(fullSubtitle)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct WatchSnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
}

struct WatchSnapshotProvider: TimelineProvider {
    private func snapshotFor(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        let hasAny = saved.hasActiveData
            || (saved.totalAccountsCash ?? 0) > 0
            || (saved.totalAllDebt ?? 0) > 0
            || !saved.recentTransactions.isEmpty
            || !saved.upcomingBills.isEmpty
        return isPreview && !hasAny ? .placeholder : saved
    }

    func placeholder(in context: Context) -> WatchSnapshotEntry {
        WatchSnapshotEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchSnapshotEntry) -> Void) {
        completion(WatchSnapshotEntry(
            date: Date(),
            snapshot: snapshotFor(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchSnapshotEntry>) -> Void) {
        let entry = WatchSnapshotEntry(
            date: Date(),
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled()
        )
        let refresh = Calendar.current.date(byAdding: .minute, value: 20, to: Date()) ?? Date().addingTimeInterval(1200)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

/// Crisp vector Buddy face badge for Watch complications (no external image asset needed).
struct WatchBuddyBadge: View {
    enum Mood { case happy, smile, worried, asleep }
    let mood: Mood
    var tint: Color = WatchWidgetLook.glow

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            context.fill(Path(ellipseIn: rect), with: .color(tint.opacity(0.24)))
            context.stroke(Path(ellipseIn: rect), with: .color(tint), lineWidth: 2)

            let cx = rect.midX
            let cy = rect.midY
            let r = rect.width * 0.5
            let ink = Color.white

            switch mood {
            case .asleep:
                for dx in [-r * 0.30, r * 0.30] {
                    var eye = Path()
                    eye.move(to: CGPoint(x: cx + dx - r * 0.14, y: cy - r * 0.12))
                    eye.addQuadCurve(
                        to: CGPoint(x: cx + dx + r * 0.14, y: cy - r * 0.12),
                        control: CGPoint(x: cx + dx, y: cy + r * 0.04)
                    )
                    context.stroke(eye, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - r * 0.09, y: cy + r * 0.18, width: r * 0.18, height: r * 0.20)),
                    with: .color(ink)
                )
            case .worried:
                for dx in [-r * 0.28, r * 0.28] {
                    context.fill(
                        Path(ellipseIn: CGRect(x: cx + dx - r * 0.10, y: cy - r * 0.24, width: r * 0.20, height: r * 0.26)),
                        with: .color(ink)
                    )
                }
                var frown = Path()
                frown.move(to: CGPoint(x: cx - r * 0.24, y: cy + r * 0.32))
                frown.addQuadCurve(
                    to: CGPoint(x: cx + r * 0.24, y: cy + r * 0.32),
                    control: CGPoint(x: cx, y: cy + r * 0.14)
                )
                context.stroke(frown, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            case .happy, .smile:
                for dx in [-r * 0.28, r * 0.28] {
                    context.fill(
                        Path(ellipseIn: CGRect(x: cx + dx - r * 0.10, y: cy - r * 0.24, width: r * 0.20, height: r * 0.26)),
                        with: .color(ink)
                    )
                }
                var smile = Path()
                smile.move(to: CGPoint(x: cx - r * 0.26, y: cy + r * 0.18))
                smile.addQuadCurve(
                    to: CGPoint(x: cx + r * 0.26, y: cy + r * 0.18),
                    control: CGPoint(x: cx, y: cy + r * 0.42)
                )
                context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Crisp vector Bud (`¢`) clay sidekick badge for Watch savings goals & celebration complications.
struct WatchBudBadge: View {
    enum Mood { case cheer, hype }
    let mood: Mood
    var tint: Color = .mint
    var styleRaw: String? = nil
    var outfitRaw: String? = nil

    var body: some View {
        let hexes = BudgetSharedBridge.budPaletteHexes(styleRaw: styleRaw, outfitRaw: outfitRaw)
        let topCol = Color(hexString: hexes.top) ?? tint
        let midCol = Color(hexString: hexes.mid) ?? tint
        let deepCol = Color(hexString: hexes.deep) ?? tint
        let ink = hexes.darkInk ? Color(red: 0.08, green: 0.05, blue: 0.04) : Color.white

        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(
                    Gradient(colors: [topCol, midCol, deepCol]),
                    center: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.minY + rect.height * 0.30),
                    startRadius: 1,
                    endRadius: rect.width * 0.65
                )
            )
            context.stroke(Path(ellipseIn: rect), with: .color(topCol.opacity(0.9)), lineWidth: 1.8)

            let cx = rect.midX
            let cy = rect.midY
            let r = rect.width * 0.5

            // Vertical stem caps of ¢
            let stemW = max(3, rect.width * 0.16)
            context.fill(Path(roundedRect: CGRect(x: cx - stemW * 0.5, y: rect.minY - 1, width: stemW, height: rect.height * 0.22), cornerRadius: stemW * 0.5), with: .color(midCol))
            context.fill(Path(roundedRect: CGRect(x: cx - stemW * 0.5, y: rect.maxY - rect.height * 0.20, width: stemW, height: rect.height * 0.22), cornerRadius: stemW * 0.5), with: .color(deepCol))

            for dx in [-r * 0.26, r * 0.26] {
                if mood == .hype {
                    var arc = Path()
                    arc.move(to: CGPoint(x: cx + dx - r * 0.13, y: cy - r * 0.12))
                    arc.addQuadCurve(
                        to: CGPoint(x: cx + dx + r * 0.13, y: cy - r * 0.12),
                        control: CGPoint(x: cx + dx, y: cy - r * 0.28)
                    )
                    context.stroke(arc, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                } else {
                    context.fill(
                        Path(roundedRect: CGRect(x: cx + dx - r * 0.10, y: cy - r * 0.22, width: r * 0.20, height: r * 0.28), cornerRadius: r * 0.10),
                        with: .color(ink)
                    )
                }
            }

            var smile = Path()
            smile.move(to: CGPoint(x: cx - r * 0.26, y: cy + r * 0.16))
            smile.addQuadCurve(
                to: CGPoint(x: cx + r * 0.26, y: cy + r * 0.16),
                control: CGPoint(x: cx, y: cy + (mood == .hype ? r * 0.44 : r * 0.36))
            )
            context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 2.1, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 1. Watch Buddy & Safe-to-Spend Ring Complication

struct WatchBuddySafeWidget: Widget {
    let kind = "WatchBuddySafeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchBuddySafeView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Buddy Safe Spend Rings")
        .description("Concentric rings for Safe Today, Cycle Left, and Budget Pace with Buddy.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchBuddySafeView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var safeText: String {
        BudgetSharedBridge.formatLockScreenCurrency(snap.safeToSpendToday, privacyHidden: hidden)
    }
    private var budgetLeftRatio: Double {
        guard snap.totalBudgetLimit > 0 else { return 0.72 }
        return max(0, min(1, snap.remainingBudget / snap.totalBudgetLimit))
    }
    private var dayPaceRatio: Double {
        let denom = max(1, snap.safeToSpendToday)
        return snap.safeToSpendToday > 0 ? max(0, min(1, 1.0 - (snap.todaySpend / (denom * 2.0)))) : 0.15
    }
    private var mood: WatchBuddyBadge.Mood {
        let hour = Calendar.current.component(.hour, from: entry.date)
        if hour >= 22 || hour < 5 { return .asleep }
        if snap.overallProgress >= 0.95 { return .worried }
        return snap.safeToSpendToday > 0 ? .happy : .smile
    }

    private var metrics: [WatchRingMetric] {
        [
            WatchRingMetric(
                label: "LEFT",
                valueText: safeText,
                progress: budgetLeftRatio,
                startColor: WatchWidgetLook.fill,
                endColor: WatchWidgetLook.glow
            ),
            WatchRingMetric(
                label: "PACE",
                valueText: "\(Int(snap.overallProgress * 100))%",
                progress: 1.0 - min(1.0, snap.overallProgress),
                startColor: snap.overallProgress >= 0.9 ? .orange : .mint,
                endColor: snap.overallProgress >= 0.9 ? .yellow : .cyan
            ),
            WatchRingMetric(
                label: "TODAY",
                valueText: BudgetSharedBridge.formatLockScreenCurrency(snap.todaySpend, privacyHidden: hidden),
                progress: dayPaceRatio,
                startColor: .cyan,
                endColor: .blue
            )
        ]
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: Array(metrics.prefix(2)),
                    centerTitle: safeText,
                    centerSubtitle: "SAFE"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: Array(metrics.prefix(2)),
                    centerIcon: "sparkles",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: budgetLeftRatio, in: 0...1) {
                        Text("Safe")
                    } currentValueLabel: {
                        Text(safeText)
                    }
                    .tint(WatchWidgetLook.glow)
                }
            case .accessoryRectangular:
                WatchRectangularDialTelemetry(
                    headerTitle: "BUDDY SAFE SPEND",
                    headerTint: WatchWidgetLook.glow,
                    metrics: [
                        WatchRingMetric(label: "Safe/d", valueText: safeText, progress: budgetLeftRatio, startColor: WatchWidgetLook.fill, endColor: WatchWidgetLook.glow),
                        WatchRingMetric(label: "Left", valueText: BudgetSharedBridge.formatLockScreenCurrency(max(0, snap.remainingBudget), privacyHidden: hidden), progress: 1.0 - min(1, snap.overallProgress), startColor: .mint, endColor: .cyan),
                        WatchRingMetric(label: "Today", valueText: BudgetSharedBridge.formatLockScreenCurrency(snap.todaySpend, privacyHidden: hidden), progress: dayPaceRatio, startColor: .orange, endColor: .yellow)
                    ],
                    centerTitle: safeText
                )
            case .accessoryInline:
                Label("Safe \(safeText)/d · \(Int(budgetLeftRatio * 100))% left", systemImage: "sparkles")
            @unknown default:
                Text(safeText)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/today"))
    }
}

// MARK: - 2. Watch Configurable Accounts, Cash & Cards Ring Complication

private struct WatchCashEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
    var focus: WatchWalletFocus = .totalCash
    var selectedAccount: WatchWalletAccountEntity? = nil
    var hideAmounts: Bool = false
}

private struct WatchCashProvider: AppIntentTimelineProvider {
    private func snapshotFor(_ isPreview: Bool) -> WidgetBudgetSnapshot {
        let saved = BudgetSharedBridge.loadSnapshot()
        let hasAny = saved.hasActiveData
            || (saved.totalAccountsCash ?? 0) > 0
            || (saved.totalAllDebt ?? 0) > 0
            || !saved.recentTransactions.isEmpty
            || !saved.upcomingBills.isEmpty
        return isPreview && !hasAny ? .placeholder : saved
    }

    func placeholder(in context: Context) -> WatchCashEntry {
        WatchCashEntry(date: Date(), snapshot: .placeholder, isPrivacyMode: false)
    }

    func snapshot(for configuration: WatchCashWidgetConfigIntent, in context: Context) async -> WatchCashEntry {
        let effectiveFocus: WatchWalletFocus = configuration.account != nil ? .specificAccount : configuration.focus
        return WatchCashEntry(
            date: Date(),
            snapshot: snapshotFor(context.isPreview),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled(),
            focus: effectiveFocus,
            selectedAccount: configuration.account,
            hideAmounts: configuration.hideAmounts
        )
    }

    func recommendations() -> [AppIntentRecommendation<WatchCashWidgetConfigIntent>] {
        [
            AppIntentRecommendation(intent: WatchCashWidgetConfigIntent(focus: .totalCash), description: "All Accounts Cash"),
            AppIntentRecommendation(intent: WatchCashWidgetConfigIntent(focus: .kohoSpendable), description: "KOHO Spendable"),
            AppIntentRecommendation(intent: WatchCashWidgetConfigIntent(focus: .totalDebt), description: "Total Debt"),
            AppIntentRecommendation(intent: WatchCashWidgetConfigIntent(focus: .netWorth), description: "Net Worth")
        ]
    }

    func timeline(for configuration: WatchCashWidgetConfigIntent, in context: Context) async -> Timeline<WatchCashEntry> {
        let effectiveFocus: WatchWalletFocus = configuration.account != nil ? .specificAccount : configuration.focus
        let entry = WatchCashEntry(
            date: Date(),
            snapshot: BudgetSharedBridge.loadSnapshot(),
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled(),
            focus: effectiveFocus,
            selectedAccount: configuration.account,
            hideAmounts: configuration.hideAmounts
        )
        let refresh = Calendar.current.date(byAdding: .minute, value: 20, to: Date()) ?? Date().addingTimeInterval(1200)
        return Timeline(entries: [entry], policy: .after(refresh))
    }
}

struct WatchCashAccountsWidget: Widget {
    let kind = "WatchCashAccountsWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WatchCashWidgetConfigIntent.self, provider: WatchCashProvider()) { entry in
            WatchCashAccountsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Accounts & Card Cash Rings")
        .description("Cash, KOHO, Debt, and Net Worth concentric ring gauge on Apple Watch.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchCashAccountsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchCashEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode || entry.hideAmounts }

    private var matchedAccount: WidgetAccountBalanceSummary? {
        guard let acct = entry.selectedAccount else { return snap.accountSummaries?.first }
        return snap.accountSummaries?.first(where: { $0.id.uuidString == acct.id }) ?? snap.accountSummaries?.first
    }

    private var displayTitle: String {
        switch entry.focus {
        case .totalCash: return "CASH"
        case .kohoSpendable: return "KOHO"
        case .totalDebt: return "DEBT"
        case .netWorth: return "NET"
        case .specificAccount: return (matchedAccount?.name ?? entry.selectedAccount?.name ?? "ACCT").uppercased()
        }
    }

    private var displayIcon: String {
        switch entry.focus {
        case .totalCash: return "banknote.fill"
        case .kohoSpendable: return "creditcard.fill"
        case .totalDebt: return "chart.line.downtrend.xyaxis"
        case .netWorth: return "building.columns.fill"
        case .specificAccount: return (matchedAccount?.isCredit ?? false) ? "creditcard.fill" : "banknote.fill"
        }
    }

    private var displayTint: Color {
        switch entry.focus {
        case .totalCash: return .green
        case .kohoSpendable: return .teal
        case .totalDebt: return .orange
        case .netWorth: return WatchWidgetLook.glow
        case .specificAccount: return (matchedAccount?.isCredit ?? false) ? .orange : .green
        }
    }

    private var displayAmount: Double {
        switch entry.focus {
        case .totalCash: return snap.resolvedAccountsCash
        case .kohoSpendable: return snap.kohoSpendable ?? snap.resolvedAccountsCash
        case .totalDebt: return max(0, snap.resolvedAllDebt)
        case .netWorth: return snap.resolvedAccountsCash - max(0, snap.resolvedAllDebt)
        case .specificAccount: return matchedAccount?.balance ?? snap.topAccountBalance ?? snap.resolvedAccountsCash
        }
    }

    private var compactValue: String {
        BudgetSharedBridge.formatLockScreenCurrency(displayAmount, privacyHidden: hidden)
    }

    private var cashProgress: Double {
        let total = max(1, snap.resolvedAccountsCash + max(0, snap.resolvedAllDebt))
        return max(0.08, min(1, abs(displayAmount) / total))
    }

    var body: some View {
        let secondaryRing = WatchRingMetric(
            label: "DEBT",
            valueText: BudgetSharedBridge.formatLockScreenCurrency(max(0, snap.resolvedAllDebt), privacyHidden: hidden),
            progress: max(0.06, min(1, snap.resolvedAllDebt / max(1, snap.resolvedAccountsCash + snap.resolvedAllDebt))),
            startColor: .orange,
            endColor: .red
        )
        let primaryRing = WatchRingMetric(
            label: displayTitle,
            valueText: compactValue,
            progress: cashProgress,
            startColor: displayTint,
            endColor: .cyan
        )

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: [primaryRing, secondaryRing],
                    centerTitle: compactValue,
                    centerSubtitle: String(displayTitle.prefix(4))
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [primaryRing, secondaryRing],
                    centerIcon: displayIcon,
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: cashProgress, in: 0...1) {
                        Text(displayTitle)
                    } currentValueLabel: {
                        Text(compactValue)
                    }
                    .tint(displayTint)
                }
            case .accessoryRectangular:
                WatchRectangularDialTelemetry(
                    headerTitle: "ACCOUNTS & CARDS",
                    headerTint: displayTint,
                    metrics: [
                        WatchRingMetric(
                            label: "Cash",
                            valueText: BudgetSharedBridge.formatLockScreenCurrency(snap.resolvedAccountsCash, privacyHidden: hidden),
                            progress: max(0.08, min(1, snap.resolvedAccountsCash / max(1, snap.resolvedAccountsCash + snap.resolvedAllDebt))),
                            startColor: .green,
                            endColor: .mint
                        ),
                        WatchRingMetric(
                            label: "Debt",
                            valueText: BudgetSharedBridge.formatLockScreenCurrency(max(0, snap.resolvedAllDebt), privacyHidden: hidden),
                            progress: secondaryRing.progress,
                            startColor: .orange,
                            endColor: .pink
                        ),
                        WatchRingMetric(
                            label: "Net",
                            valueText: BudgetSharedBridge.formatLockScreenCurrency(snap.resolvedAccountsCash - max(0, snap.resolvedAllDebt), privacyHidden: hidden),
                            progress: cashProgress,
                            startColor: WatchWidgetLook.fill,
                            endColor: WatchWidgetLook.glow
                        )
                    ],
                    centerTitle: compactValue
                )
            case .accessoryInline:
                Label("\(displayTitle.capitalized) \(compactValue)", systemImage: displayIcon)
            @unknown default:
                Text(compactValue)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/cards"))
    }
}

// MARK: - 3. Watch Debt Guard Ring Complication

struct WatchDebtGuardWidget: Widget {
    let kind = "WatchDebtGuardWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchDebtGuardView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Total Debt Guard Ring")
        .description("Remaining loans & credit card debt vs cash reserve in concentric rings.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchDebtGuardView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var debtTotal: Double { max(0, snap.resolvedAllDebt) }
    private var compactDebt: String {
        debtTotal <= 0 ? "$0" : BudgetSharedBridge.formatLockScreenCurrency(debtTotal, privacyHidden: hidden)
    }
    private var paydownProgress: Double {
        let total = max(1, debtTotal + snap.resolvedAccountsCash)
        return debtTotal <= 0 ? 1.0 : max(0.08, min(1, 1.0 - (debtTotal / total)))
    }

    var body: some View {
        let outer = WatchRingMetric(
            label: "CLEAR",
            valueText: compactDebt,
            progress: paydownProgress,
            startColor: debtTotal <= 0 ? .green : .orange,
            endColor: debtTotal <= 0 ? .mint : .red
        )
        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: [outer],
                    centerTitle: debtTotal <= 0 ? "Free" : compactDebt,
                    centerSubtitle: debtTotal <= 0 ? nil : "DEBT"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [outer],
                    centerIcon: debtTotal <= 0 ? "checkmark.seal.fill" : "chart.line.downtrend.xyaxis",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: paydownProgress, in: 0...1) {
                        Text("Debt")
                    } currentValueLabel: {
                        Text(compactDebt)
                    }
                    .tint(debtTotal <= 0 ? .green : .orange)
                }
            case .accessoryRectangular:
                WatchRectangularDialTelemetry(
                    headerTitle: "DEBT GUARD",
                    headerTint: debtTotal <= 0 ? .green : .orange,
                    metrics: [
                        WatchRingMetric(label: "Total", valueText: compactDebt, progress: paydownProgress, startColor: .orange, endColor: .red),
                        WatchRingMetric(label: "Monthly", valueText: BudgetSharedBridge.formatLockScreenCurrency(snap.planTotalDebt, privacyHidden: hidden), progress: 0.45, startColor: .yellow, endColor: .orange),
                        WatchRingMetric(label: "Active", valueText: "\(snap.activeDebtCount ?? 0)", progress: max(0.15, Double(snap.activeDebtCount ?? 0) / 6.0), startColor: .purple, endColor: .pink)
                    ],
                    centerTitle: compactDebt
                )
            case .accessoryInline:
                Label(debtTotal <= 0 ? "Debt Free" : "Debt \(compactDebt)", systemImage: "creditcard.trianglebadge.exclamationmark")
            @unknown default:
                Text(compactDebt)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/cards"))
    }
}

// MARK: - 4. Watch Net Balance & Recent Transactions Ring Complication

struct WatchTransactionsWidget: Widget {
    let kind = "WatchTransactionsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchTransactionsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Balance & Quick Log Ring")
        .description("Net cycle balance, income/expense rings, and your latest activity.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchTransactionsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }
    private var latest: WidgetTransactionSnapshot? { snap.recentTransactions.first }
    private var netCompact: String {
        BudgetSharedBridge.formatLockScreenCurrency(snap.netBalance, privacyHidden: hidden)
    }

    var body: some View {
        let income = max(0, snap.totalIncome)
        let expense = max(0, snap.totalExpense)
        let ceiling = max(1, income, expense)
        let metrics: [WatchRingMetric] = [
            WatchRingMetric(label: "In", valueText: BudgetSharedBridge.formatLockScreenCurrency(income, privacyHidden: hidden), progress: income / ceiling, startColor: .green, endColor: .mint),
            WatchRingMetric(label: "Out", valueText: BudgetSharedBridge.formatLockScreenCurrency(expense, privacyHidden: hidden), progress: expense / ceiling, startColor: .pink, endColor: .orange),
            WatchRingMetric(label: "Net", valueText: netCompact, progress: max(0.08, min(1, abs(snap.netBalance) / ceiling)), startColor: WatchWidgetLook.fill, endColor: WatchWidgetLook.glow)
        ]

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: Array(metrics.prefix(2)),
                    centerTitle: netCompact,
                    centerSubtitle: "NET"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: Array(metrics.prefix(2)),
                    centerIcon: "arrow.up.arrow.down",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: min(1, max(0, expense / ceiling)), in: 0...1) {
                        Text("Net")
                    } currentValueLabel: {
                        Text(netCompact)
                    }
                    .tint(WatchWidgetLook.glow)
                }
            case .accessoryRectangular:
                WatchRectangularDialTelemetry(
                    headerTitle: latest?.title.uppercased() ?? "CYCLE FLOW",
                    headerTint: WatchWidgetLook.glow,
                    metrics: metrics,
                    centerTitle: netCompact
                )
            case .accessoryInline:
                if let latest {
                    Label("\(latest.title) \(BudgetSharedBridge.formatLockScreenCurrency(latest.amount, privacyHidden: hidden))", systemImage: "receipt.fill")
                } else {
                    Label("Net \(netCompact)", systemImage: "dollarsign.circle.fill")
                }
            @unknown default:
                Text(netCompact)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/log"))
    }
}
