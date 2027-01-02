import Combine
import CoreLocation
import EventKit
import MapKit
import SwiftUI

/// One thing that matters right now, in a few words.
struct BuddyMoment: Identifiable, Equatable {
    enum Action: Equatable { case next, spend, pay(UUID), qibla, directions(String, Double, Double), car, plan }
    var id: String
    var place: BuddyPlace
    var title: String
    var note: String
    var button: String
    var action: Action = .next
}

/// What Buddy knows about today. Everything is worked out on this device.
struct DayFacts {
    struct Event: Equatable { var title: String, start: Date, latitude: Double?, longitude: Double?, travel: TimeInterval? }
    struct Bill { var id: UUID, name: String, amount: String, days: Int }
    var now = Date()
    var spend: String?
    var left = ""
    var leftLabel = "Money left"
    var overBy: String?
    var spentToday: String?
    var bills: [Bill] = []
    var prayer: (name: String, date: Date)?
    var showsQibla = false
    var weather: HangoutWeather.Advice?
    var event: Event?
    var carService: String?
    var daysUntilBirthday: Int?
}

enum MomentMaker {
    /// The most urgent thing first. Money is always there, so there's always something to see.
    static func moments(_ facts: DayFacts, time: (Date) -> String, l: (String) -> String) -> [BuddyMoment] {
        var list: [BuddyMoment] = []
        let hour = Calendar.current.component(.hour, from: facts.now)
        func minutes(_ date: Date) -> Int { Int((date.timeIntervalSince(facts.now) / 60).rounded()) }
        func inMinutes(_ count: Int) -> String { count < 1 ? l("Now") : "\(l("In")) \(count) \(l(count == 1 ? "minute" : "minutes"))" }

        if facts.daysUntilBirthday == 0 {
            list.append(BuddyMoment(id: "birthday", place: .birthday, title: l("Happy birthday!"), note: l("Today"), button: l("Thanks, Buddy")))
        }
        if let event = facts.event {
            let away = minutes(event.start)
            if let travel = event.travel, let latitude = event.latitude, let longitude = event.longitude, away > 0 {
                let leave = event.start.addingTimeInterval(-travel - 5 * 60)
                if minutes(leave) <= 90 {
                    let isTime = minutes(leave) <= 5
                    list.append(BuddyMoment(id: "travel", place: .travel, title: isTime ? l("Leave now.") : "\(l("Leave at")) \(time(leave)).", note: "\(event.title), \(time(event.start))", button: l("Directions"), action: .directions(event.title, latitude, longitude)))
                }
            } else if (0...120).contains(away) {
                list.append(BuddyMoment(id: "event", place: .travel, title: event.title, note: away > 60 ? time(event.start) : inMinutes(away), button: l("Got it")))
            }
        }
        if let prayer = facts.prayer, (0...45).contains(minutes(prayer.date)) {
            list.append(BuddyMoment(id: "prayer", place: .prayer, title: "\(prayer.name).", note: inMinutes(minutes(prayer.date)), button: l(facts.showsQibla ? "Show the qibla" : "Got it"), action: facts.showsQibla ? .qibla : .next))
        }
        if hour >= 22 || hour < 4 {
            list.append(BuddyMoment(id: "night", place: .night, title: l("Good night."), note: facts.spentToday.map { "\(l("You spent")) \($0) \(l("Today").lowercased())" } ?? l("Nothing left to do today"), button: l("Sleep well")))
        }
        if (5..<20).contains(hour), let weather = facts.weather {
            let words: (BuddyPlace, String, String)? = switch weather {
            case .snow: (.snow, "Dress warm.", "Snow today")
            case .wet: (.rain, "Take an umbrella.", "Rain today")
            case .thunder: (.rain, "Stay inside.", "Thunderstorms today")
            case .freezing: (.money, "Bundle up.", "Very cold today")
            case .cold: (.money, "Take a jacket.", "Chilly today")
            case .hot, .windy, .good: nil
            }
            if let words { list.append(BuddyMoment(id: "weather", place: words.0, title: l(words.1), note: l(words.2), button: l("Got it"))) }
        }
        for bill in facts.bills.filter({ (0...3).contains($0.days) }).prefix(2) {
            let due = bill.days == 0 ? l("Due today") : "\(l("Due in")) \(bill.days) \(l(bill.days == 1 ? "day" : "days"))"
            list.append(BuddyMoment(id: "bill-\(bill.id)", place: .bill, title: "\(bill.name), \(bill.amount)", note: due, button: l("I paid it"), action: .pay(bill.id)))
        }
        let money = BuddyMoment(id: "money", place: .money, title: facts.spend.map { "\($0) \(l("to spend."))" } ?? facts.left, note: l(facts.spend == nil ? facts.leftLabel : "Today"), button: l("I spent it"), action: .spend)
        list.append(money)
        if let over = facts.overBy {
            list.append(BuddyMoment(id: "slow", place: .slow, title: l("Slow down."), note: "\(l("Over your budget by")) \(over)", button: l("See the plan"), action: .plan))
        }
        if let service = facts.carService {
            list.append(BuddyMoment(id: "car", place: .car, title: "\(service).", note: l("Your car needs this soon"), button: l("My Car"), action: .car))
        }
        return list
    }
}

/// Looks at the calendar, the weather & how long the drive takes. Each part only runs if it was allowed.
@MainActor
final class BuddyDay: ObservableObject {
    static let calendarKey = "h2_buddy_sees_day_v1"
    static let shared = BuddyDay()
    @Published private(set) var event: DayFacts.Event?
    @Published private(set) var weather: HangoutWeather.Advice?
    private let events = EKEventStore()

    /// Asks for calendar access. Only ever called from the switch in Settings.
    func allowCalendar() async -> Bool { (try? await events.requestFullAccessToEvents()) == true }

    func refresh(now: Date = Date()) async {
        let here = LocationService.shared.isAuthorized ? LocationService.shared.currentLocation?.coordinate : nil
        if let spot = here ?? PrayerReminders.place {
            weather = await HangoutForecast.shared.weather(latitude: spot.latitude, longitude: spot.longitude, on: now)?.advice
        } else {
            weather = nil
        }
        event = await nextEvent(from: here, now: now)
        // A class in the next three hours counts too, unless the calendar already has something.
        if event == nil, let next = ListKeeper.shared.lists.upcoming(after: now, count: 1).first, next.date < now.addingTimeInterval(3 * 3_600) { event = DayFacts.Event(title: next.item.name, start: next.date, latitude: nil, longitude: nil, travel: nil) }
        SharedBuddy.save(event: event.map { next in (next.title, next.start, next.travel.map { next.start.addingTimeInterval(-$0 - 5 * 60) }) })
    }

    private func nextEvent(from here: CLLocationCoordinate2D?, now: Date) async -> DayFacts.Event? {
        guard UserDefaults.standard.bool(forKey: Self.calendarKey), EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        let range = events.predicateForEvents(withStart: now, end: now.addingTimeInterval(5 * 3_600), calendars: nil)
        let next = events.events(matching: range)
            .filter { !$0.isAllDay && $0.startDate > now && $0.status != .canceled && $0.calendar.title != "BUDget" }
            .min { $0.startDate < $1.startDate }
        guard let next, let title = next.title, let start = next.startDate else { return nil }
        var event = DayFacts.Event(title: title, start: start, latitude: nil, longitude: nil, travel: nil)
        if let there = next.structuredLocation?.geoLocation?.coordinate {
            (event.latitude, event.longitude) = (there.latitude, there.longitude)
            if let here {
                let request = MKDirections.Request()
                request.source = MKMapItem(location: CLLocation(latitude: here.latitude, longitude: here.longitude), address: nil)
                request.destination = MKMapItem(location: CLLocation(latitude: there.latitude, longitude: there.longitude), address: nil)
                request.transportType = .automobile
                request.arrivalDate = start
                event.travel = try? await MKDirections(request: request).calculateETA().expectedTravelTime
            }
        }
        return event
    }
}

/// The colours of the screen. Plain Black always stays black, & only the circle behind Buddy changes.
struct MomentWorld {
    static let colourfulKey = "h2_moments_colour_v1"
    let sky: Color, globe: Color, ground: Color, ink: Color, buttonInk: Color
    let isDark: Bool, showsGlobe: Bool

    init(place: BuddyPlace, accent: H2ThemeAccent, scheme: ColorScheme, isColourful: Bool) {
        let black = Color.black, dark = scheme == .dark
        if accent.isOnBlack {
            (sky, globe, ground, isDark, showsGlobe) = (black, accent.isPlain ? place.tint : accent.highlight.mix(with: .white, by: 0.3, in: .device), Color(white: 0.085), true, true)
        } else if isColourful {
            let tint = place.tint
            if dark {
                (sky, globe, ground, isDark, showsGlobe) = (black.mix(with: tint, by: 0.2, in: .device), tint, black.mix(with: tint, by: 0.36, in: .device), true, true)
            } else {
                (sky, globe, ground, isDark, showsGlobe) = (tint, tint.mix(with: .white, by: 0.45, in: .device), tint.mix(with: .black, by: 0.72, in: .device), false, true)
            }
        } else if accent == .plainWhite {
            (sky, globe, ground, isDark, showsGlobe) = (.white, place.tint.mix(with: .white, by: 0.25, in: .device), Color(red: 0.9, green: 0.91, blue: 0.93), false, true)
        } else {
            let pale = accent.highlight.mix(with: .white, by: 0.55, in: .device)
            (sky, globe, ground, isDark, showsGlobe) = (dark ? black.mix(with: accent.deepTint, by: 0.5, in: .device) : accent.primary, pale, dark ? accent.deepTint : black.mix(with: accent.deepTint, by: 0.8, in: .device), true, true)
        }
        ink = isDark ? .white : Color(red: 0.06, green: 0.05, blue: 0.09)
        // The button sits on the ground, which is pale only in Plain White.
        buttonInk = accent == .plainWhite && !isColourful ? Color(red: 0.06, green: 0.05, blue: 0.09) : .white
    }
}

/// The first screen of the app: Buddy, a few words & one button. Swipe for the next thing.
struct MomentsStage: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @AppStorage(MomentWorld.colourfulKey) private var isColourful = false
    let moments: [BuddyMoment]
    var onAction: (BuddyMoment.Action) -> Void
    var onBuddy: () -> Void
    var onBud: () -> Void = {}
    var onTalk: () -> Void
    var onSettings: () -> Void
    var onMoney: () -> Void = {}
    var onWeather: () -> Void = {}
    var onFaith: () -> Void = {}
    @ObservedObject private var weather = WeatherCenter.shared
    @ObservedObject private var measurements = MeasurementStore.shared
    @ObservedObject private var reactor = BuddyReactor.shared
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Faith.islamic.key) private var islamic = false
    @AppStorage(Faith.jewish.key) private var jewish = false
    @AppStorage(Faith.christian.key) private var christian = false
    @State private var current: String?
    @State private var tapCount = 0
    @State private var budFlipCount = 0
    @State private var budSparkleCount = 0
    @State private var sceneHeight: CGFloat = 300

    private var index: Int { moments.firstIndex { $0.id == current } ?? 0 }
    private var isCompactHeight: Bool { verticalSizeClass == .compact }

    private func world(_ place: BuddyPlace) -> MomentWorld {
        MomentWorld(place: place, accent: store.activeAccent, scheme: scheme, isColourful: isColourful)
    }

    var body: some View {
        if let moment = moments.isEmpty ? nil : moments[index] {
            let world = world(scene(moment))
            VStack(spacing: 0) {
                topRow(world, compact: isCompactHeight)
                if isCompactHeight {
                    landscapePages
                    HStack(spacing: 14) {
                        if showsMoney { moneyPair(world, compact: true) }
                        Spacer(minLength: 0)
                        bottomRow(moment, world, compact: true)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 10)
                    .frame(maxWidth: .infinity)
                    .background {
                        if moment.place == .night { Blanket(color: blanket(world), rise: min(sceneHeight * 0.28, 72)) } else { world.ground.padding(.top, -3) }
                    }
                } else {
                    pages
                    VStack(spacing: 16) {
                        if showsMoney { moneyPair(world) }
                        bottomRow(moment, world)
                    }
                    .padding(.top, showsMoney && moment.place != .night ? 20 : 0)
                    .frame(maxWidth: .infinity)
                    .background {
                        if moment.place == .night { Blanket(color: blanket(world), rise: sceneHeight * 0.33) } else { world.ground.padding(.top, -3) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .top) { world.sky.padding(.top, -900) }
            .mask(alignment: .bottom) {
                // Only the bottom corners are round. The sky carries on above.
                UnevenRoundedRectangle(bottomLeadingRadius: isCompactHeight ? 32 : 44, bottomTrailingRadius: isCompactHeight ? 32 : 44, style: .continuous).padding(.top, -900)
            }
            .animation(reducesMotion ? nil : .easeInOut(duration: 0.3), value: moment.id)
            .task(id: scenePhase) { if scenePhase == .active { await weather.refresh() } }
            .onChange(of: outside, initial: true) { _, now in
                guard let now else { return }
                let place = scene(BuddyMoment(id: "", place: .money, title: "", note: "", button: ""))
                SharedBuddy.save(weather: place == .rain ? "rain" : place == .snow ? "snow" : wear(.money) == .chilly ? "cold" : wear(.money) == .sunglasses ? "sun" : now.icon.isEmpty ? "" : "mild")
            }
            .onChange(of: store.buddyStage, initial: true) { _, stage in SharedBuddy.save(growth: stage) }
            .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
            .sensoryFeedback(.selection, trigger: moment.id)
            .accessibilityAction(named: Text(store.l("Next"))) { move(by: 1) }
        }
    }

    // MARK: The weather outside

    private var outside: HangoutWeather? { weather.hours.first.map { HangoutWeather(hour: $0) } }
    private var isDaytime: Bool { (7..<19).contains(Calendar.current.component(.hour, from: Date())) }

    /// On the money page Buddy stands in real precipitation (snow/sleet/rain), never fake snow on dry cold days.
    private func scene(_ moment: BuddyMoment) -> BuddyPlace {
        guard moment.place == .money, let hour = outside?.hour else { return moment.place }
        switch hour.atmosphere(isDaytime: isDaytime) {
        case .snow, .hailSleet: return .snow
        case .rain, .thunder: return .rain
        default: return .money
        }
    }
    /// Live atmosphere particles around Buddy; keeps birthday/night/grow special effects intact.
    private func air(_ moment: BuddyMoment) -> BuddyPlace {
        guard moment.place != .birthday, moment.place != .night, let hour = outside?.hour else { return moment.place }
        switch hour.atmosphere(isDaytime: isDaytime) {
        case .snow, .hailSleet: return .snow
        case .rain, .thunder: return .rain
        default: return moment.place
        }
    }
    private func atmosphere(for moment: BuddyMoment) -> WeatherAtmosphere? {
        guard moment.place != .birthday, moment.place != .night, moment.place != .grow else { return nil }
        return outside?.hour.atmosphere(isDaytime: isDaytime)
    }
    private func wear(_ place: BuddyPlace) -> BuddyWear? {
        guard place != .night, let outside else { return nil }
        if outside.hour.temperature <= 3 { return .chilly }
        return isDaytime && outside.hour.temperature >= 16 && ["clearsky", "fair"].contains { outside.hour.symbol.hasPrefix($0) } ? .sunglasses : nil
    }

    @ViewBuilder private func weatherBadge(_ world: MomentWorld) -> some View {
        if let outside {
            Button(action: onWeather) {
                HStack(spacing: 6) {
                    Image(systemName: outside.icon).symbolRenderingMode(.multicolor).font(.system(size: 17)).symbolEffect(.pulse, options: .repeating.speed(0.4), isActive: !reducesMotion)
                    VStack(alignment: .leading, spacing: 0) {
                        RollingText(measurements.prefs.formatTemperature(outside.hour.temperature)).font(.system(.subheadline, design: .rounded, weight: .heavy))
                        if abs(outside.hour.feelsLike - outside.hour.temperature) >= 1.5 { Text("\(store.l("Feels")) \(measurements.prefs.formatTemperature(outside.hour.feelsLike))").font(.system(size: 11, weight: .bold, design: .rounded)).opacity(0.75) }
                    }
                }
                .foregroundStyle(world.ink)
                .padding(.horizontal, 12).frame(minHeight: 40)
                .background(world.ink.opacity(0.12), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.h2Press)
            .transition(.scale.combined(with: .opacity))
            .accessibilityLabel("\(store.l("Weather")), \(WeatherCenter.degrees(outside.hour.temperature)), \(store.l("Feels like")) \(WeatherCenter.degrees(outside.hour.feelsLike))")
        }
    }

    /// One tap to prayer times, holy books & more, for people with a faith section on.
    @ViewBuilder private func faithButton(_ world: MomentWorld) -> some View {
        if islamic || jewish || christian {
            Button(action: onFaith) {
                Group {
                    if islamic { KaabaIcon(size: 24) } else { Image(systemName: jewish ? Faith.jewish.icon : Faith.christian.icon).font(.system(size: 17, weight: .bold)).foregroundStyle(world.ink) }
                }
                .frame(width: 40, height: 40).background(world.ink.opacity(0.12), in: .circle).frame(width: 44, height: 44).contentShape(.circle)
            }
            .buttonStyle(.h2Press)
            .accessibilityLabel(store.l("Faith"))
        }
    }

    /// At night the money sits on Buddy's blanket.
    private func blanket(_ world: MomentWorld) -> Color { world.isDark && !isColourful ? Color(red: 0.2, green: 0.2, blue: 0.33) : world.ground }

    /// One thing to a page. Swipe either way to see the rest.
    private var pages: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(moments) { item in
                    let place = scene(item)
                    let world = world(place)
                    VStack(spacing: 0) {
                        words(item, world)
                        Spacer(minLength: 0)
                        ZStack(alignment: .bottomTrailing) {
                            Button { tapCount += 1; reactor.poke(); onBuddy() } label: {
                                BuddySceneView(place: place, picture: Image(SeasonLook.outfit(icon).buddy), globe: world.globe, ground: world.ground, isDark: world.isDark, showsGlobe: world.showsGlobe, hasLightFace: SeasonLook.outfit(icon) == .white, isAlive: item.id == moments[index].id, isTuckedIn: true, mood: item.place == .night ? nil : reactor.mood, growth: store.buddyStage, wear: wear(place))
                                    .modifier(BuddyJump())
                                    .modifier(Shiver(isOn: wear(place) == .chilly))
                                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sceneHeight = $0 }
                            }
                            .buttonStyle(.plain)
                            .simultaneousGesture(
                                LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                                    tapCount += 1
                                    reactor.pet()
                                }
                            )
                            .accessibilityLabel(store.l("What do you need?"))

                            if item.place != .night {
                                budPeekButton(for: item, compact: false)
                                    .padding(.trailing, 18)
                                    .padding(.bottom, 12)
                            }
                        }
                        .frame(maxWidth: 520)
                    }
                    .containerRelativeFrame(.horizontal)
                    .background { AirAround(place: air(item), ink: world.ink, isOn: item.id == moments[index].id, atmosphere: atmosphere(for: item)) }
                    .id(item.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .guideTarget(.buddy)
    }

    private var landscapePages: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(moments) { item in
                    let place = scene(item)
                    let world = world(place)
                    HStack(alignment: .bottom, spacing: 14) {
                        words(item, world, compact: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        ZStack(alignment: .bottomTrailing) {
                            Button { tapCount += 1; reactor.poke(); onBuddy() } label: {
                                BuddySceneView(place: place, picture: Image(SeasonLook.outfit(icon).buddy), globe: world.globe, ground: world.ground, isDark: world.isDark, showsGlobe: world.showsGlobe, hasLightFace: SeasonLook.outfit(icon) == .white, isAlive: item.id == moments[index].id, isTuckedIn: true, mood: item.place == .night ? nil : reactor.mood, growth: store.buddyStage, wear: wear(place))
                                    .modifier(BuddyJump())
                                    .modifier(Shiver(isOn: wear(place) == .chilly))
                                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sceneHeight = $0 }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l("What do you need?"))

                            if item.place != .night {
                                budPeekButton(for: item, compact: true)
                                    .padding(.trailing, 4)
                                    .padding(.bottom, 6)
                            }
                        }
                        .frame(maxWidth: 180)
                    }
                    .padding(.trailing, 18)
                    .containerRelativeFrame(.horizontal)
                    .background { AirAround(place: air(item), ink: world.ink, isOn: item.id == moments[index].id, atmosphere: atmosphere(for: item)) }
                    .id(item.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .guideTarget(.buddy)
    }

    private func move(by step: Int) {
        guard moments.count > 1 else { return }
        withAnimation(reducesMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85)) {
            current = moments[(index + step + moments.count) % moments.count].id
        }
    }

    @ViewBuilder
    private func budPeekButton(for item: BuddyMoment, compact: Bool) -> some View {
        let brief = store.buddyBudBrief
        let mood: BudMood = item.place == .slow ? .comfort : item.place == .birthday || item.place == .grow ? .hype : brief.budMood
        let chipText: String = brief.isOverBudget ? store.l("Plan?") : brief.canTreatYourself ? store.l("Treat!") : "¢"

        Button {
            tapCount += 1
            budFlipCount += 1
            budSparkleCount += 1
            onBud()
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    BudCoinBadge(size: compact ? 12 : 14)
                    if chipText != "¢" { Text(chipText) }
                }
                .font(.system(size: compact ? 10 : 11, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color(red: 0.56, green: 0.30, blue: 0.12), in: Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 4, y: 2)

                ZStack {
                    BudSparkleBurst(trigger: budSparkleCount)
                        .frame(width: compact ? 56 : 74, height: compact ? 56 : 74)
                    H2ReactionParticles(trigger: budSparkleCount)
                        .frame(width: compact ? 60 : 80, height: compact ? 60 : 80)
                    LivingBud(
                        mood: mood,
                        isAlive: item.id == moments[index].id,
                        size: compact ? 42 : 58,
                        flipTrigger: budFlipCount
                    )
                    .h2Floating(enabled: !compact && item.id == moments[index].id, distance: 2.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.h2Press)
        .accessibilityLabel(store.l("Buddy & Bud"))
    }

    private func topRow(_ world: MomentWorld, compact: Bool = false) -> some View {
        VStack(spacing: compact ? 4 : 8) {
            HStack(spacing: 8) {
                H2LogoSettingsButton(size: compact ? 34 : 38, showBadge: false, action: onSettings)
                    .guideTarget(.settings)
                AskBuddyButton(ink: world.ink)
                weatherBadge(world)
                Spacer(minLength: 0)
                faithButton(world)
                Button { withAnimation { store.isPrivacyMode.toggle() } } label: {
                    Image(systemName: store.isPrivacyMode ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(world.ink)
                        .frame(width: compact ? 38 : 44, height: compact ? 38 : 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.l(store.isPrivacyMode ? "Show amounts" : "Hide amounts"))
            }
            HStack(spacing: 6) {
                ForEach(moments) { item in
                    Capsule().fill(world.ink.opacity(item.id == moments[index].id ? 1 : 0.28)).frame(width: item.id == moments[index].id ? 18 : 6, height: 6)
                }
            }
            .animation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.72), value: index)
            .opacity(moments.count > 1 ? 1 : 0)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 22)
        .padding(.top, compact ? 2 : 4)
    }

    private func words(_ moment: BuddyMoment, _ world: MomentWorld, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(moment.note)
                .font(.system(compact ? .subheadline : .title3, design: .rounded, weight: .bold))
                .opacity(0.92)
            RollingText(moment.title)
                .font(.system(size: compact ? 36 : 56, weight: .heavy, design: .rounded))
                .tracking(compact ? -1.0 : -1.6)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .foregroundStyle(world.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 26)
        .padding(.top, compact ? 2 : 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .guideTarget(.balance)
    }

    private var showsMoney: Bool {
        !store.cards.isEmpty && !store.isBusinessWorkspace && !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode
    }

    /// What's there now, & what's left once every loan, card & friend is paid back.
    private func moneyPair(_ world: MomentWorld, compact: Bool = false) -> some View {
        Button(action: onMoney) {
            HStack(spacing: 0) {
                amount("Left now", store.moneyLeft, compact: compact)
                Capsule().fill(world.buttonInk.opacity(0.25)).frame(width: compact ? 2 : 3, height: compact ? 26 : 34).padding(.horizontal, compact ? 12 : 18)
                amount("After debts", store.moneyAfterDebt, compact: compact)
                if !compact { Spacer(minLength: 0) }
            }
            .foregroundStyle(world.buttonInk)
            .contentShape(.rect)
        }
        .buttonStyle(.h2Press)
        .frame(maxWidth: compact ? nil : 520)
        .padding(.horizontal, compact ? 0 : 26)
    }

    private func amount(_ label: String, _ value: Double, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(store.l(label)).font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .bold)).opacity(0.75)
            RollingText(store.money(value))
                .font(.system(compact ? .headline : .title2, design: .rounded, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }

    private func bottomRow(_ moment: BuddyMoment, _ world: MomentWorld, compact: Bool = false) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            Button {
                tapCount += 1
                if moment.action == .next { move(by: 1) } else { onAction(moment.action) }
            } label: {
                Text(moment.button)
                    .font(.system(compact ? .subheadline : .title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(world.buttonInk == .white ? Color.black : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, compact ? 20 : 0)
                    .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 48 : 64)
                    .background(world.buttonInk, in: .capsule)
            }
            .guideTarget(.logEntry)
            Button { tapCount += 1; onTalk() } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: compact ? 18 : 22, weight: .bold))
                    .foregroundStyle(world.buttonInk)
                    .frame(width: compact ? 48 : 64, height: compact ? 48 : 64)
                    .background(world.buttonInk.opacity(0.17), in: .circle)
            }
            .accessibilityLabel(store.l("Tell Buddy"))
        }
        .buttonStyle(.h2Press)
        .frame(maxWidth: compact ? nil : 520)
        .padding(.horizontal, compact ? 0 : 22)
        .padding(.top, compact ? 0 : 8)
        .padding(.bottom, compact ? 0 : 22)
    }
}

/// A small shake when it's freezing.
private struct Shiver: ViewModifier {
    let isOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    func body(content: Content) -> some View {
        content.phaseAnimator(isOn && !reducesMotion ? [0.0, -1.6, 1.6, -1.6, 1.6, 0, 0] : [0.0]) { view, shift in view.offset(x: shift) } animation: { $0 == 0 ? .easeInOut(duration: 1.4) : .linear(duration: 0.07) }
    }
}

/// Everything else, one tap on Buddy away.
struct BuddyMenu: View {
    enum Stop: Identifiable, Hashable { case tab(Int), tool(PowerTool); var id: Self { self } }
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    var onPick: (Stop) -> Void

    private struct Tile: Identifiable { var id: String, icon: String, tint: Color, stop: Stop }
    private var tiles: [Tile] {
        [
            Tile(id: "Money", icon: "dollarsign", tint: H2Theme.pop(BuddyPlace.money.tint), stop: .tab(3)),
            Tile(id: "Plan", icon: "calendar", tint: BuddyPlace.snow.tint, stop: .tab(1)),
            Tile(id: "Cards & IDs", icon: "creditcard.fill", tint: Color(white: 0.95), stop: .tool(.vault)),
            Tile(id: "Places", icon: "mappin", tint: BuddyPlace.car.tint, stop: .tool(.places)),
            Tile(id: "Car", icon: "car.fill", tint: H2Theme.pop(BuddyPlace.travel.tint), stop: .tool(.car)),
            Tile(id: "Friends", icon: "person.2.fill", tint: BuddyPlace.birthday.tint, stop: .tool(.friends)),
            Tile(id: "Activity", icon: "list.bullet", tint: BuddyPlace.bill.tint, stop: .tab(2)),
            Tile(id: "Invest", icon: "leaf.fill", tint: BuddyPlace.car.tint, stop: .tab(4))
        ]
    }

    var body: some View {
        let dark = scheme == .dark
        ScrollView {
            VStack(spacing: 18) {
                HStack(alignment: .bottom) {
                    Text(store.l("What do you need?"))
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .tracking(-1)
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer(minLength: 0)
                    LivingBuddy(picture: Image(SeasonLook.outfit(icon).buddy), hasLightFace: SeasonLook.outfit(icon) == .white).frame(height: 150).rotationEffect(.degrees(8))
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(tiles) { tile in
                        Button { dismiss(); onPick(tile.stop) } label: {
                            VStack(alignment: .leading) {
                                Image(systemName: tile.icon)
                                    .font(.system(size: 30, weight: .bold))
                                    .foregroundStyle(dark ? tile.tint : .black)
                                Spacer(minLength: 22)
                                Text(store.l(tile.id))
                                    .font(.system(.title3, design: .rounded, weight: .heavy))
                                    .foregroundStyle(dark ? .white : .black)
                            }
                            .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
                            .padding(18)
                            .background(dark ? AnyShapeStyle(H2Theme.obsidianElevated) : AnyShapeStyle(tile.tint), in: .rect(cornerRadius: 32, style: .continuous))
                            .h2HoverLift(cornerRadius: 32, accent: tile.tint)
                        }
                        .buttonStyle(.h2Press)
                    }
                }
            }
            .padding(20)
            .padding(.top, 12)
        }
        .background(H2Theme.obsidianBlack.ignoresSafeArea())
        .presentationDragIndicator(.visible)
    }
}
