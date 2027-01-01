import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Shared Section Telemetry Helper

struct WatchSectionsSnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetBudgetSnapshot
    let isPrivacyMode: Bool
    let isPreview: Bool
    // Body Hydration / Sleep / Stand
    let stepsFrac: Double
    let waterML: Double
    let waterGoalML: Double
    let sleepHrs: Double
    let sleepGoalHrs: Double
    let standHrs: Double
    let standGoalHrs: Double
    // Planner / Prayer / Study / Notes / Lists
    let plannerOpen: Int
    let plannerUrgent: Int
    let prayerDone: Int
    let listItemsCount: Int
    let classCount: Int
    let notesCount: Int
    let pinnedNoteTitle: String?
}

private struct WatchSectionsProvider: TimelineProvider {
    static func buildEntry(at now: Date, isPreview: Bool) -> WatchSectionsSnapshotEntry {
        let defaults = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        let savedSnap = BudgetSharedBridge.loadSnapshot()
        let usePlaceholder = isPreview && !savedSnap.hasActiveData
        let snap = usePlaceholder ? .placeholder : savedSnap

        // Body telemetry
        let bodyDict = defaults.dictionary(forKey: "h2_widget_body_v1")
        let isTodayBody = (bodyDict?["day"] as? Double).map {
            Calendar.current.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: now)
        } ?? false
        func pair(_ key: String, defaultVal: Double, defaultGoal: Double) -> (Double, Double) {
            let arr = bodyDict?[key] as? [Double] ?? []
            let val = isTodayBody ? (arr.first ?? defaultVal) : (isPreview ? defaultVal : 0)
            let goal = max(1, arr.last ?? defaultGoal)
            return (val, goal)
        }
        let stepsP = pair("steps", defaultVal: 6_240, defaultGoal: 8_000)
        let waterP = pair("water", defaultVal: 1_650, defaultGoal: 2_500)
        let sleepP = pair("sleep", defaultVal: 7.4, defaultGoal: 8.0)
        let standP = pair("stand", defaultVal: 9, defaultGoal: 12)

        // Planner & Prayer
        let planner = PlannerSharedBridge.load() ?? (isPreview ? .placeholder : WidgetPlannerSnapshot(openCount: 0, urgentCount: 0, tasks: [], updatedAt: now))
        let prayerDict = defaults.dictionary(forKey: BudgetSharedConstants.prayerProgressKey) ?? [:]
        let isPrayerToday = (prayerDict["day"] as? Double).map {
            Calendar.current.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: now)
        } ?? false
        let prayerDone = isPrayerToday ? min(5, max(0, prayerDict["done"] as? Int ?? 0)) : (isPreview ? 3 : 0)

        // Lists, Classes & Notes
        let lists = defaults.array(forKey: "h2_widget_lists_v1") as? [[String: Any]] ?? []
        let classesDict = defaults.dictionary(forKey: "h2_widget_classes_v1") ?? [:]
        let weekClasses = classesDict["week"] as? [[String: Any]] ?? []
        let notes = NotesSharedBridge.load() ?? (isPreview ? .placeholder : nil)

        return WatchSectionsSnapshotEntry(
            date: now,
            snapshot: snap,
            isPrivacyMode: BudgetSharedBridge.isPrivacyModeEnabled(),
            isPreview: isPreview,
            stepsFrac: min(1, max(0, stepsP.0 / stepsP.1)),
            waterML: waterP.0,
            waterGoalML: waterP.1,
            sleepHrs: sleepP.0,
            sleepGoalHrs: sleepP.1,
            standHrs: standP.0,
            standGoalHrs: standP.1,
            plannerOpen: planner.openCount,
            plannerUrgent: planner.urgentCount,
            prayerDone: prayerDone,
            listItemsCount: lists.isEmpty && isPreview ? 5 : lists.count,
            classCount: weekClasses.isEmpty && isPreview ? 4 : weekClasses.count,
            notesCount: notes?.totalCount ?? 0,
            pinnedNoteTitle: notes?.pinnedTitle
        )
    }

    func placeholder(in context: Context) -> WatchSectionsSnapshotEntry {
        Self.buildEntry(at: Date(), isPreview: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchSectionsSnapshotEntry) -> Void) {
        completion(Self.buildEntry(at: Date(), isPreview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchSectionsSnapshotEntry>) -> Void) {
        let now = Date()
        let next = Calendar.current.date(byAdding: .minute, value: 25, to: now) ?? now.addingTimeInterval(1500)
        completion(Timeline(entries: [Self.buildEntry(at: now, isPreview: false)], policy: .after(next)))
    }
}

// MARK: - 19. Watch All-In-One Life Rings Complication (Budget · Body · Routine)

struct WatchLifeRingsComplication: Widget {
    let kind = "WatchLifeRingsComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSectionsProvider()) { entry in
            WatchLifeRingsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("BUDget 3 Life Rings")
        .description("All-in-one triple ring dial: Budget Left, Daily Activity & Tasks/Prayers.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchLifeRingsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSectionsSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var budgetLeftFrac: Double {
        guard snap.totalBudgetLimit > 0 else { return 0.75 }
        return max(0, min(1, snap.remainingBudget / snap.totalBudgetLimit))
    }
    private var routineFrac: Double {
        if entry.prayerDone > 0 { return min(1, Double(entry.prayerDone) / 5.0) }
        return entry.plannerOpen == 0 ? 1.0 : max(0.15, 1.0 - min(1.0, Double(entry.plannerOpen) / 8.0))
    }

    var body: some View {
        let safeStr = BudgetSharedBridge.formatLockScreenCurrency(snap.safeToSpendToday, privacyHidden: entry.isPrivacyMode)
        let metrics: [WatchRingMetric] = [
            WatchRingMetric(
                label: "BUDGET",
                valueText: "\(Int((budgetLeftFrac * 100).rounded()))%",
                progress: budgetLeftFrac,
                startColor: WatchWidgetLook.fill,
                endColor: WatchWidgetLook.glow
            ),
            WatchRingMetric(
                label: "BODY",
                valueText: "\(Int((entry.stepsFrac * 100).rounded()))%",
                progress: entry.stepsFrac,
                startColor: .cyan,
                endColor: .mint
            ),
            WatchRingMetric(
                label: "LIFE",
                valueText: "\(Int((routineFrac * 100).rounded()))%",
                progress: routineFrac,
                startColor: .orange,
                endColor: .yellow
            )
        ]

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerTitle: "\(Int(((budgetLeftFrac + entry.stepsFrac + routineFrac) / 3.0 * 100).rounded()))%",
                    centerSubtitle: "LIFE"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerIcon: "dial.high.fill",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: budgetLeftFrac, in: 0...1) {
                        Text("Life")
                    } currentValueLabel: {
                        Text(safeStr)
                    }
                    .tint(WatchWidgetLook.glow)
                }
            case .accessoryRectangular:
                WatchRectangularTripleRings(
                    headerTitle: "BUDGET LIFE RINGS",
                    headerIcon: "sparkles",
                    headerTint: WatchWidgetLook.glow,
                    badgeText: safeStr,
                    metrics: metrics
                )
            case .accessoryInline:
                Label("Budget \(Int(budgetLeftFrac * 100))% · Body \(Int(entry.stepsFrac * 100))% · Life \(Int(routineFrac * 100))%", systemImage: "sparkles")
            @unknown default:
                Text(safeStr)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/life"))
    }
}

// MARK: - 20. Watch Top 3 Category Budgets Rings Complication

struct WatchCategoryBudgetsComplication: Widget {
    let kind = "WatchCategoryBudgetsComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchCategoryBudgetsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Budgets & Category Rings")
        .description("Live spending progress rings for your top 3 budget categories.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchCategoryBudgetsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var topCategories: [WidgetCategorySnapshot] {
        Array(entry.snapshot.categories.sorted { $0.budgetLimit > $1.budgetLimit }.prefix(3))
    }

    var body: some View {
        Group {
            if !topCategories.isEmpty {
                let metrics: [WatchRingMetric] = topCategories.map { cat in
                    WatchRingMetric(
                        id: cat.id.uuidString,
                        label: String(cat.name.prefix(6)).uppercased(),
                        valueText: entry.isPrivacyMode ? "•••" : BudgetSharedBridge.formatLockScreenCurrency(max(0, cat.remaining), privacyHidden: false),
                        progress: cat.progress,
                        startColor: cat.color,
                        endColor: cat.progress >= 0.9 ? .orange : cat.color.opacity(0.85)
                    )
                }
                let lead = topCategories[0]
                switch family {
                case .accessoryCircular:
                    WatchConcentricRingsDial(
                        metrics: metrics,
                        centerTitle: "\(Int((lead.progress * 100).rounded()))%",
                        centerSubtitle: String(lead.name.prefix(5)).uppercased()
                    )
                case .accessoryCorner:
                    WatchConcentricRingsDial(
                        metrics: metrics,
                        centerIcon: lead.iconName,
                        isCornerGlyph: true
                    )
                    .padding(2)
                    .widgetLabel {
                        Gauge(value: lead.progress, in: 0...1) {
                            Text(String(lead.name.prefix(8)))
                        } currentValueLabel: {
                            Text("\(Int(lead.progress * 100))%")
                        }
                        .tint(lead.color)
                    }
                case .accessoryRectangular:
                    WatchRectangularTripleRings(
                        headerTitle: "BUDGET CATEGORIES",
                        headerIcon: "chart.pie.fill",
                        headerTint: WatchWidgetLook.glow,
                        badgeText: "\(Int(entry.snapshot.overallProgress * 100))% used",
                        metrics: metrics
                    )
                case .accessoryInline:
                    Label("\(lead.name): \(Int(lead.progress * 100))% used", systemImage: "chart.pie.fill")
                @unknown default:
                    Text("\(Int(lead.progress * 100))%")
                }
            } else {
                WatchRingEmptySlot(
                    family: family,
                    icon: "chart.pie.fill",
                    startColor: WatchWidgetLook.fill,
                    endColor: WatchWidgetLook.glow,
                    cornerTitle: "Budgets",
                    circularShort: "0%",
                    fullTitle: "CATEGORIES",
                    fullSubtitle: "Add budgets in BUDget"
                )
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/categories"))
    }
}

// MARK: - 21. Watch Hydration, Sleep & Stand Concentric Rings Complication

struct WatchSleepWaterComplication: Widget {
    let kind = "WatchSleepWaterComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSectionsProvider()) { entry in
            WatchSleepWaterView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Water, Sleep & Stand Rings")
        .description("Hydration goal, sleep duration & stand hours in 3 concentric rings.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchSleepWaterView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSectionsSnapshotEntry

    var body: some View {
        let waterFrac = min(1, max(0, entry.waterML / max(1, entry.waterGoalML)))
        let sleepFrac = min(1, max(0, entry.sleepHrs / max(1, entry.sleepGoalHrs)))
        let standFrac = min(1, max(0, entry.standHrs / max(1, entry.standGoalHrs)))

        let metrics: [WatchRingMetric] = [
            WatchRingMetric(
                label: "WATER",
                valueText: BudgetSharedBridge.formatWater(entry.waterML, compact: true),
                progress: waterFrac,
                startColor: .cyan,
                endColor: .blue
            ),
            WatchRingMetric(
                label: "SLEEP",
                valueText: String(format: "%.1fh", entry.sleepHrs),
                progress: sleepFrac,
                startColor: .indigo,
                endColor: .purple
            ),
            WatchRingMetric(
                label: "STAND",
                valueText: "\(Int(entry.standHrs))h",
                progress: standFrac,
                startColor: .mint,
                endColor: .green
            )
        ]

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerTitle: String(format: "%.1fh", entry.sleepHrs),
                    centerIcon: "drop.fill"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerIcon: "drop.fill",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: waterFrac, in: 0...1) {
                        Text("Water")
                    } currentValueLabel: {
                        Text(BudgetSharedBridge.formatWater(entry.waterML, compact: true))
                    }
                    .tint(.cyan)
                }
            case .accessoryRectangular:
                WatchRectangularTripleRings(
                    headerTitle: "HYDRATION · SLEEP",
                    headerIcon: "drop.fill",
                    headerTint: .cyan,
                    badgeText: "\(Int(waterFrac * 100))%",
                    metrics: metrics
                )
            case .accessoryInline:
                Label("\(BudgetSharedBridge.formatWater(entry.waterML, compact: true)) · Sleep \(String(format: "%.1fh", entry.sleepHrs))", systemImage: "drop.fill")
            @unknown default:
                Text(String(format: "%.1fh", entry.sleepHrs))
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/sleepwater"))
    }
}

// MARK: - 22. Watch Work Earnings, Tax & Mileage Rings Complication

struct WatchWorkMileageComplication: Widget {
    let kind = "WatchWorkMileageComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchWorkMileageView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Work, Tax & Mileage Rings")
        .description("YTD earnings, tax reserve & business kilometres driven on your watch.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchWorkMileageView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }

    var body: some View {
        let earnings = snap.workYTDEarnings ?? 0
        let tax = snap.workTaxReserve ?? 0
        let km = snap.workKmDriven ?? 0
        let taxFrac = earnings > 0 ? min(1, max(0.08, tax / max(1, earnings * 0.30))) : 0.08
        let earnStr = BudgetSharedBridge.formatLockScreenCurrency(earnings, privacyHidden: hidden)
        let taxStr = BudgetSharedBridge.formatLockScreenCurrency(tax, privacyHidden: hidden)
        let kmStr = "\(Int(km.rounded()))km"

        let metrics: [WatchRingMetric] = [
            WatchRingMetric(label: "EARNED", valueText: earnStr, progress: min(1, max(0.08, earnings / 10_000.0)), startColor: .green, endColor: .mint),
            WatchRingMetric(label: "TAX", valueText: taxStr, progress: taxFrac, startColor: .orange, endColor: .yellow),
            WatchRingMetric(label: "KM", valueText: kmStr, progress: min(1, max(0.08, km / 5_000.0)), startColor: .cyan, endColor: .blue)
        ]

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerTitle: earnStr,
                    centerSubtitle: "WORK"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerIcon: "briefcase.fill",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: taxFrac, in: 0...1) {
                        Text("Work")
                    } currentValueLabel: {
                        Text(earnStr)
                    }
                    .tint(.green)
                }
            case .accessoryRectangular:
                WatchRectangularTripleRings(
                    headerTitle: "WORK & MILEAGE",
                    headerIcon: "briefcase.fill",
                    headerTint: .green,
                    badgeText: kmStr,
                    metrics: metrics
                )
            case .accessoryInline:
                Label("Work \(earnStr) · Tax \(taxStr) · \(kmStr)", systemImage: "briefcase.fill")
            @unknown default:
                Text(earnStr)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/work"))
    }
}

// MARK: - 23. Watch Car Care, Fuel & Service Ring Complication

struct WatchCarCareComplication: Widget {
    let kind = "WatchCarCareComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchCarCareView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("My Car & Fuel Ring")
        .description("Latest fuel fill-up, next service reminder & trip km on Apple Watch.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchCarCareView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }
    private var hidden: Bool { entry.isPrivacyMode }

    var body: some View {
        let fuel = snap.carLastFuelSpend ?? 0
        let fuelStr = fuel > 0 ? BudgetSharedBridge.formatLockScreenCurrency(fuel, privacyHidden: hidden) : "$0"
        let serviceNote = snap.carNextServiceText ?? "Service OK"
        let kmStr = "\(Int((snap.workKmDriven ?? 0).rounded()))km"
        let fuelRing = WatchRingMetric(label: "FUEL", valueText: fuelStr, progress: min(1, max(0.15, fuel / 100.0)), startColor: .orange, endColor: .red)
        let serviceRing = WatchRingMetric(label: "CARE", valueText: String(serviceNote.prefix(8)), progress: 0.72, startColor: .cyan, endColor: .mint)

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: [fuelRing, serviceRing],
                    centerTitle: fuelStr,
                    centerSubtitle: "FUEL"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: [fuelRing, serviceRing],
                    centerIcon: "car.fill",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: fuelRing.progress, in: 0...1) {
                        Text("Car")
                    } currentValueLabel: {
                        Text(fuelStr)
                    }
                    .tint(.orange)
                }
            case .accessoryRectangular:
                WatchRectangularDialTelemetry(
                    headerTitle: "MY CAR & FUEL",
                    headerTint: .orange,
                    metrics: [
                        WatchRingMetric(label: "Fuel", valueText: fuelStr, progress: fuelRing.progress, startColor: .orange, endColor: .red),
                        WatchRingMetric(label: "Trips", valueText: kmStr, progress: 0.55, startColor: .cyan, endColor: .blue),
                        WatchRingMetric(label: "Service", valueText: String(serviceNote.prefix(12)), progress: 0.75, startColor: .mint, endColor: .green)
                    ],
                    centerIcon: "car.fill"
                )
            case .accessoryInline:
                Label("Fuel \(fuelStr) · \(serviceNote)", systemImage: "car.fill")
            @unknown default:
                Text(fuelStr)
            }
        }
        .privacySensitive()
        .widgetURL(URL(string: "budgetapp://watch/car"))
    }
}

// MARK: - 24. Watch Privacy Shield & Vault Security Rings Complication

struct WatchSecurityShieldComplication: Widget {
    let kind = "WatchSecurityShieldComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSnapshotProvider()) { entry in
            WatchSecurityShieldView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Privacy Shield & Vault Rings")
        .description("Live DNS Privacy Shield status, Password Health score & Vault items count.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchSecurityShieldView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSnapshotEntry

    private var snap: WidgetBudgetSnapshot { entry.snapshot }

    var body: some View {
        let shieldOn = snap.vpnShieldActive ?? false
        let score = max(0, min(100, snap.passwordHealthScore ?? 88))
        let itemsCount = snap.vaultItemCount ?? 0

        let metrics: [WatchRingMetric] = [
            WatchRingMetric(
                label: "SCORE",
                valueText: "\(score)%",
                progress: Double(score) / 100.0,
                startColor: shieldOn ? .green : .orange,
                endColor: shieldOn ? .mint : .yellow
            ),
            WatchRingMetric(
                label: "SHIELD",
                valueText: shieldOn ? "ON" : "PAUSED",
                progress: shieldOn ? 1.0 : 0.15,
                startColor: shieldOn ? .mint : .gray,
                endColor: shieldOn ? .cyan : .gray
            ),
            WatchRingMetric(
                label: "VAULT",
                valueText: "\(itemsCount)",
                progress: min(1, max(0.10, Double(itemsCount) / 25.0)),
                startColor: WatchWidgetLook.fill,
                endColor: WatchWidgetLook.glow
            )
        ]

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerTitle: "\(score)%",
                    centerIcon: shieldOn ? "checkmark.shield.fill" : "shield.lefthalf.filled"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerIcon: shieldOn ? "checkmark.shield.fill" : "shield",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: Double(score) / 100.0, in: 0...1) {
                        Text("Shield")
                    } currentValueLabel: {
                        Text(shieldOn ? "ON" : "\(score)%")
                    }
                    .tint(shieldOn ? .green : .orange)
                }
            case .accessoryRectangular:
                WatchRectangularTripleRings(
                    headerTitle: "SHIELD & VAULT",
                    headerIcon: shieldOn ? "checkmark.shield.fill" : "shield.fill",
                    headerTint: shieldOn ? .green : .orange,
                    badgeText: shieldOn ? "Active" : "Paused",
                    metrics: metrics
                )
            case .accessoryInline:
                Label("Shield \(shieldOn ? "Active" : "Paused") · Vault \(score)%", systemImage: "checkmark.shield.fill")
            @unknown default:
                Text("\(score)%")
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/security"))
    }
}

// MARK: - 25. Watch Classes, Lists & Notes Rings Complication

struct WatchStudyNotesListsComplication: Widget {
    let kind = "WatchStudyNotesListsComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchSectionsProvider()) { entry in
            WatchStudyNotesListsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("School, Lists & Notes Rings")
        .description("Weekly classes, shopping/to-do lists & pinned notes rings at a glance.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct WatchStudyNotesListsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchSectionsSnapshotEntry

    var body: some View {
        let total = entry.classCount + entry.listItemsCount + entry.notesCount
        let metrics: [WatchRingMetric] = [
            WatchRingMetric(
                label: "CLASSES",
                valueText: "\(entry.classCount)",
                progress: min(1, max(0.08, Double(entry.classCount) / 8.0)),
                startColor: .blue,
                endColor: .cyan
            ),
            WatchRingMetric(
                label: "LISTS",
                valueText: "\(entry.listItemsCount)",
                progress: min(1, max(0.08, Double(entry.listItemsCount) / 10.0)),
                startColor: .orange,
                endColor: .yellow
            ),
            WatchRingMetric(
                label: "NOTES",
                valueText: "\(entry.notesCount)",
                progress: min(1, max(0.08, Double(entry.notesCount) / 10.0)),
                startColor: WatchWidgetLook.fill,
                endColor: WatchWidgetLook.glow
            )
        ]

        Group {
            switch family {
            case .accessoryCircular:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerTitle: "\(total)",
                    centerSubtitle: "ITEMS"
                )
            case .accessoryCorner:
                WatchConcentricRingsDial(
                    metrics: metrics,
                    centerIcon: "graduationcap.fill",
                    isCornerGlyph: true
                )
                .padding(2)
                .widgetLabel {
                    Gauge(value: min(1, Double(total) / 20.0), in: 0...1) {
                        Text("Study")
                    } currentValueLabel: {
                        Text("\(total)")
                    }
                    .tint(.blue)
                }
            case .accessoryRectangular:
                WatchRectangularTripleRings(
                    headerTitle: "SCHOOL · LISTS · NOTES",
                    headerIcon: "graduationcap.fill",
                    headerTint: .cyan,
                    badgeText: entry.pinnedNoteTitle.map { String($0.prefix(10)) },
                    metrics: metrics
                )
            case .accessoryInline:
                Label("\(entry.classCount) classes · \(entry.listItemsCount) lists · \(entry.notesCount) notes", systemImage: "graduationcap.fill")
            @unknown default:
                Text("\(total)")
            }
        }
        .widgetURL(URL(string: "budgetapp://watch/study"))
    }
}
