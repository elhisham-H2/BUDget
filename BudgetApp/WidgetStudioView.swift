import SwiftUI
#if canImport(WidgetKit) && !os(tvOS)
import WidgetKit
#endif

/// Unified in-app studio for customizing Home Screen, Lock Screen, and Apple Watch widgets alongside app themes.
struct WidgetStudioView: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var config: WidgetStudioConfig = WidgetStudioConfig.load()
    @State private var previewKind: PreviewWidgetKind = .activity
    @State private var savedBannerVisible = false

    private enum PreviewWidgetKind: String, CaseIterable, Identifiable {
        case activity = "Activity"
        case weather = "Weather"
        case calendar = "Calendar"
        case clock = "Clock"
        var id: String { rawValue }
    }

    var body: some View {
        ToolPage(title: "Widget Studio") {
            previewCarousel
            presetsBar
            surfaceThemeCard
            widgetModesCard
            togglesCard
            syncFooterCard
        }
        .onChange(of: config) { _, updated in
            persistAndReload(updated)
        }
    }

    // MARK: - Live Widget Preview Carousel

    private var previewCarousel: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(store.l("Live Widget Preview"), systemImage: "rectangle.3.group.fill")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                    if savedBannerVisible {
                        Label(store.l("Synced"), systemImage: "checkmark.circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                            .transition(.opacity)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(PreviewWidgetKind.allCases) { kind in
                            let selected = previewKind == kind
                            Button {
                                H2Haptic.tap()
                                withAnimation(.spring(response: 0.25)) {
                                    previewKind = kind
                                }
                            } label: {
                                Text(store.l(kind.rawValue))
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(selected ? .white : H2Theme.primaryText)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(
                                        selected ? AnyShapeStyle(store.activeAccent.primary) : AnyShapeStyle(H2Theme.obsidianSurface),
                                        in: .capsule
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                livePreviewSurface
                    .frame(height: 176)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var isLightPreview: Bool {
        config.surfaceTheme == .appleCleanLight || config.surfaceTheme == .warmPaper
    }

    private var previewInk: Color {
        isLightPreview ? Color(red: 0.08, green: 0.09, blue: 0.13) : .white
    }

    private var previewSubInk: Color {
        isLightPreview ? Color(red: 0.30, green: 0.33, blue: 0.40) : .white.opacity(0.72)
    }

    private var previewCardFill: Color {
        isLightPreview ? Color.black.opacity(0.06) : Color.white.opacity(0.09)
    }

    private var previewAccent: Color {
        isLightPreview ? store.activeAccent.primary : store.activeAccent.inkHighlight
    }

    private var livePreviewSurface: some View {
        ZStack(alignment: .topLeading) {
            previewBackground(for: config.surfaceTheme)

            if config.showBorderGlow && config.surfaceTheme != .pureOLED {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [store.activeAccent.primary.opacity(isLightPreview ? 0.18 : 0.30), .clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 120
                        )
                    )
                    .frame(width: 190, height: 190)
                    .offset(x: 170, y: -20)
            }

            if config.showMascots {
                Image(SeasonLook.outfit(AppIconChoice.current).buddy)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 48, height: 74)
                    .opacity(0.24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(10)
            }

            Group {
                switch previewKind {
                case .activity:
                    activityPreviewContent
                case .weather:
                    weatherPreviewContent
                case .calendar:
                    calendarPreviewContent
                case .clock:
                    clockPreviewContent
                }
            }
            .padding(16)
        }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(isLightPreview ? Color.black.opacity(0.09) : Color.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
    }

    @ViewBuilder
    private func previewBackground(for theme: WidgetStudioConfig.SurfaceTheme) -> some View {
        switch theme {
        case .followApp:
            Color(red: 0.05, green: 0.06, blue: 0.09)
        case .obsidianGlass:
            LinearGradient(
                colors: [Color(red: 0.07, green: 0.08, blue: 0.11), Color(red: 0.03, green: 0.04, blue: 0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .appleCleanLight:
            LinearGradient(
                colors: [Color(red: 0.96, green: 0.97, blue: 0.99), Color(red: 0.90, green: 0.93, blue: 0.98)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .pureOLED:
            Color.black
        case .auroraGlow:
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.10, blue: 0.18), Color(red: 0.12, green: 0.06, blue: 0.22)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .royalVelvet:
            LinearGradient(
                colors: [Color(red: 0.13, green: 0.06, blue: 0.24), Color(red: 0.05, green: 0.03, blue: 0.10)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .warmPaper:
            LinearGradient(
                colors: [Color(red: 0.98, green: 0.96, blue: 0.92), Color(red: 0.94, green: 0.90, blue: 0.84)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    @ViewBuilder
    private var activityPreviewContent: some View {
        switch config.activityStyle {
        case .numbersFirst:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("ACTIVITY NUMBERS", systemImage: "figure.walk")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(previewAccent)
                    Spacer()
                    Text("8,420 steps")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.green)
                }
                HStack(spacing: 10) {
                    previewMetricTile(title: "MOVE", value: "540", unit: "kcal", color: Color(red: 0.98, green: 0.28, blue: 0.35), frac: 0.82)
                    previewMetricTile(title: "EXERCISE", value: "32", unit: "min", color: .green, frac: 0.90)
                    previewMetricTile(title: "STAND", value: "10", unit: "hrs", color: .cyan, frac: 0.83)
                }
                Spacer(minLength: 0)
            }
        case .ringsAndNumbers:
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Color.pink.opacity(0.22), lineWidth: 8).frame(width: 78, height: 78)
                    Circle().trim(from: 0, to: 0.82).stroke(Color.pink, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 78, height: 78)
                    Circle().stroke(Color.green.opacity(0.22), lineWidth: 7).frame(width: 56, height: 56)
                    Circle().trim(from: 0, to: 0.9).stroke(Color.green, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 56, height: 56)
                    Circle().stroke(Color.cyan.opacity(0.22), lineWidth: 6).frame(width: 36, height: 36)
                    Circle().trim(from: 0, to: 0.83).stroke(Color.cyan, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 36, height: 36)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("540 / 600 kcal").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Color(red: 0.98, green: 0.32, blue: 0.42))
                    Text("32 / 30 min · Exercise").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.green)
                    Text("8,420 steps · 2.1L water").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(previewSubInk)
                }
                Spacer(minLength: 0)
            }
        case .buddyVines:
            VStack(alignment: .leading, spacing: 8) {
                Label("BUDDY ACTIVITY", systemImage: "leaf.fill")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(.green)
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    VStack(alignment: .leading) {
                        Text("8,420").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(previewInk)
                        Text("Steps today").font(.caption2.bold()).foregroundStyle(previewSubInk)
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("540 kcal").font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(.orange)
                        Text("7h 40m sleep").font(.caption2.bold()).foregroundStyle(previewSubInk)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func previewMetricTile(title: String, value: String, unit: String, color: Color, frac: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(previewInk)
                Text(unit).font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(previewSubInk)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.20))
                    Capsule().fill(color).frame(width: geo.size.width * frac)
                }
            }
            .frame(height: 5)
        }
        .padding(8)
        .background(previewCardFill, in: .rect(cornerRadius: 12, style: .continuous))
    }

    private var weatherPreviewContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TORONTO")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(previewAccent)
                    Text("-2°")
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .foregroundStyle(previewInk)
                    Text("Partly Cloudy · Feels -6°")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(previewSubInk)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.system(size: 24))
                        .symbolRenderingMode(.multicolor)
                    if config.weatherStyle == .appleDetailed {
                        Text("H:1° L:-7°")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(previewInk)
                        Text("64% RH · 18 km/h")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(previewSubInk)
                    }
                }
            }
            Spacer(minLength: 0)
            if config.weatherStyle != .minimalAir {
                HStack(spacing: 12) {
                    ForEach([("Now", "-2°", "cloud.sun.fill"), ("3PM", "-1°", "sun.max.fill"), ("6PM", "-4°", "moon.stars.fill"), ("9PM", "-6°", "cloud.fill")], id: \.0) { h in
                        VStack(spacing: 3) {
                            Text(h.0).font(.system(size: 9, weight: .bold)).foregroundStyle(previewSubInk)
                            Image(systemName: h.2).font(.system(size: 12)).symbolRenderingMode(.multicolor)
                            Text(h.1).font(.system(size: 11, weight: .heavy)).foregroundStyle(previewInk)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 6)
                .background(previewCardFill, in: .rect(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private var calendarPreviewContent: some View {
        HStack(spacing: 14) {
            if config.calendarStyle == .appleMonthAndAgenda {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Date().formatted(.dateTime.month(.wide)).uppercased())
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(.red)
                    Text("\(Calendar.current.component(.day, from: Date()))")
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .foregroundStyle(previewInk)
                    Text(Date().formatted(.dateTime.weekday(.wide)))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(previewSubInk)
                    Spacer(minLength: 0)
                }
                .frame(width: 108, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(config.calendarStyle == .todayTimeline ? "TODAY TIMELINE" : "UP NEXT")
                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                    .foregroundStyle(previewAccent)
                ForEach([("Morning review", "9:30 AM", Color.orange), ("Gym & Hydration", "5:00 PM", Color.green), ("Wind-down sleep prep", "10:15 PM", Color.indigo)], id: \.0) { row in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(row.2).frame(width: 3, height: 22)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(row.0).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(previewInk)
                            Text(row.1).font(.system(size: 9, weight: .semibold)).foregroundStyle(previewSubInk)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(6)
                    .background(previewCardFill, in: .rect(cornerRadius: 9, style: .continuous))
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var clockPreviewContent: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(config.clockStyle == .standByDesk ? "STANDBY DESK" : "LOCAL TIME")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(previewAccent)
                Text(Date().formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 38, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(previewInk)
                Text(Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(previewSubInk)
                Spacer(minLength: 0)
                Label(config.clockStyle == .dualWorld ? "Toronto · London · Tokyo" : "Alarm 7:00 AM", systemImage: config.clockStyle == .dualWorld ? "globe" : "alarm.fill")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(previewInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(previewCardFill, in: .capsule)
            }
            Spacer()
            if config.clockStyle == .appleDialAndCities {
                ZStack {
                    Circle().fill(previewCardFill).frame(width: 78, height: 78)
                    Circle().stroke(previewAccent.opacity(0.8), lineWidth: 2).frame(width: 78, height: 78)
                    Image(systemName: "clock.fill").font(.system(size: 30)).foregroundStyle(previewAccent)
                }
            }
        }
    }

    // MARK: - Presets & Cards

    private var presetsBar: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.l("One-Tap Presets"))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                HStack(spacing: 8) {
                    presetButton(title: "Apple Clean", icon: "sparkles", apply: {
                        config.surfaceTheme = .appleCleanLight
                        config.activityStyle = .numbersFirst
                        config.weatherStyle = .appleDetailed
                        config.calendarStyle = .appleMonthAndAgenda
                        config.clockStyle = .appleDialAndCities
                        config.showMascots = false
                        config.showBorderGlow = false
                    })
                    presetButton(title: "Obsidian Pro", icon: "moon.stars.fill", apply: {
                        config.surfaceTheme = .obsidianGlass
                        config.activityStyle = .ringsAndNumbers
                        config.weatherStyle = .appleDetailed
                        config.calendarStyle = .appleMonthAndAgenda
                        config.clockStyle = .appleDialAndCities
                        config.showMascots = true
                        config.showBorderGlow = true
                    })
                    presetButton(title: "Buddy Cozy", icon: "leaf.fill", apply: {
                        config.surfaceTheme = .auroraGlow
                        config.activityStyle = .buddyVines
                        config.weatherStyle = .buddyAtmosphere
                        config.calendarStyle = .compactList
                        config.clockStyle = .standByDesk
                        config.showMascots = true
                        config.showBorderGlow = true
                    })
                }
            }
        }
    }

    private func presetButton(title: String, icon: String, apply: @escaping () -> Void) -> some View {
        Button {
            H2Haptic.success()
            withAnimation(.spring(response: 0.3)) { apply() }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Text(store.l(title))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(H2Theme.primaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.h2Press)
    }

    private var surfaceThemeCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.l("Widget Surface Theme"))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                Text(store.l("Applies across Home Screen & Lock Screen widgets automatically."))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 10)], spacing: 10) {
                    ForEach(WidgetStudioConfig.SurfaceTheme.allCases) { theme in
                        let selected = config.surfaceTheme == theme
                        Button {
                            H2Haptic.tap()
                            config.surfaceTheme = theme
                        } label: {
                            VStack(spacing: 6) {
                                previewBackground(for: theme)
                                    .frame(height: 44)
                                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(selected ? store.activeAccent.primary : Color.gray.opacity(0.35), lineWidth: selected ? 2.5 : 1)
                                    )
                                    .overlay(alignment: .topTrailing) {
                                        if selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 14))
                                                .foregroundStyle(store.activeAccent.primary)
                                                .padding(4)
                                        }
                                    }
                                Text(store.l(theme.rawValue))
                                    .font(.system(size: 11, weight: selected ? .bold : .medium, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var widgetModesCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(store.l("Widget Display Modes"))
                    .font(.system(.headline, design: .rounded, weight: .bold))

                modePickerRow(
                    title: "Activity & Numbers",
                    icon: "flame.fill",
                    tint: .pink,
                    selection: $config.activityStyle,
                    allCases: WidgetStudioConfig.ActivityStyle.allCases,
                    label: { $0.rawValue }
                )

                modePickerRow(
                    title: "Weather Layout",
                    icon: "cloud.sun.fill",
                    tint: .cyan,
                    selection: $config.weatherStyle,
                    allCases: WidgetStudioConfig.WeatherStyle.allCases,
                    label: { $0.rawValue }
                )

                modePickerRow(
                    title: "Calendar & Agenda",
                    icon: "calendar",
                    tint: .red,
                    selection: $config.calendarStyle,
                    allCases: WidgetStudioConfig.CalendarStyle.allCases,
                    label: { $0.rawValue }
                )

                modePickerRow(
                    title: "Clock Style",
                    icon: "clock.fill",
                    tint: .orange,
                    selection: $config.clockStyle,
                    allCases: WidgetStudioConfig.ClockStyle.allCases,
                    label: { $0.rawValue }
                )
            }
        }
    }

    private func modePickerRow<T: Hashable & Identifiable>(
        title: String,
        icon: String,
        tint: Color,
        selection: Binding<T>,
        allCases: [T],
        label: @escaping (T) -> String
    ) -> some View {
        HStack {
            Label {
                Text(store.l(title))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
            } icon: {
                Image(systemName: icon).foregroundStyle(tint)
            }
            Spacer()
            Picker(store.l(title), selection: selection) {
                ForEach(allCases) { item in
                    Text(store.l(label(item))).tag(item)
                }
            }
            .labelsHidden()
        }
    }

    private var togglesCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.l("Visual Details & Watch"))
                    .font(.system(.headline, design: .rounded, weight: .bold))

                Toggle(store.l("Show Buddy & Bud Mascots"), isOn: $config.showMascots)
                    .tint(store.activeAccent.primary)

                Toggle(store.l("Show Orbital Halo & Glow"), isOn: $config.showBorderGlow)
                    .tint(store.activeAccent.primary)

                Toggle(store.l("Compact Numbers on Watch Corner"), isOn: $config.preferCompactCornerNumbers)
                    .tint(store.activeAccent.primary)

                Button(role: .destructive) {
                    H2Haptic.tap()
                    config = WidgetStudioConfig()
                } label: {
                    Label(store.l("Reset Widget Studio Defaults"), systemImage: "arrow.counterclockwise")
                        .font(.subheadline.bold())
                }
                .padding(.top, 4)
            }
        }
    }

    private var syncFooterCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 6) {
                Label(store.l("Synced to Home Screen, iCloud & Apple Watch"), systemImage: "applewatch.and.arrow.forward")
                    .font(.subheadline.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Text(store.l("Every widget picks up your theme immediately, and you can also long-press any widget on your Home Screen and tap Edit Widget to customize each slot individually."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func persistAndReload(_ updated: WidgetStudioConfig) {
        WidgetStudioConfig.save(updated)
        if let encoded = try? JSONEncoder().encode(updated) {
            NSUbiquitousKeyValueStore.default.set(encoded, forKey: BudgetSharedConstants.widgetStudioConfigKey)
            NSUbiquitousKeyValueStore.default.synchronize()
        }
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        NotificationCenter.default.post(name: .h2SharedTelemetryChanged, object: nil)
        store.syncExternalSurfaces()
        store.broadcastCrossDeviceSync()

        withAnimation(.easeInOut(duration: 0.2)) {
            savedBannerVisible = true
        }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) {
                    savedBannerVisible = false
                }
            }
        }
    }
}
