import AVFoundation
import Combine
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// How each prayer lets you know, picked one by one.
enum PrayerSound: String, CaseIterable, Identifiable {
    case off, silent, sound, shortAthan, fullAthan
    static let key = "h2_prayer_sounds_v1"

    var id: String { rawValue }
    var title: String { switch self { case .off: "Off"; case .silent: "Muted"; case .sound: "Notification sound"; case .shortAthan: "Athan, short"; case .fullAthan: "Athan, full" } }
    var note: String { switch self { case .off: "Nothing for this prayer."; case .silent: "It shows up quietly."; case .sound: "One short sound."; case .shortAthan: "The first 30 seconds."; case .fullAthan: "The first 30 seconds, then tap to hear it all." } }
    var icon: String { switch self { case .off: "bell.slash.fill"; case .silent: "speaker.slash.fill"; case .sound: "bell.fill"; case .shortAthan: "speaker.wave.1.fill"; case .fullAthan: "speaker.wave.3.fill" } }
    var isAthan: Bool { self == .shortAthan || self == .fullAthan }

    /// "asr:silent,fajr:fullAthan"
    static func read(_ text: String?) -> [Prayer: PrayerSound] {
        (text ?? "").split(separator: ",").reduce(into: [:]) { found, part in
            let pair = part.split(separator: ":")
            if pair.count == 2, let prayer = Prayer(rawValue: String(pair[0])), let sound = PrayerSound(rawValue: String(pair[1])) { found[prayer] = sound }
        }
    }
    static func write(_ sounds: [Prayer: PrayerSound]) -> String { sounds.map { "\($0.key.rawValue):\($0.value.rawValue)" }.sorted().joined(separator: ",") }

    /// Prayers turned off before this was added stay off.
    static func of(_ prayer: Prayer) -> PrayerSound {
        let saved = UserDefaults.standard
        guard saved.bool(forKey: PrayerReminders.enabledKey) else { return .off }
        if (saved.string(forKey: PrayerReminders.mutedKey) ?? "").split(separator: ",").contains(Substring(prayer.rawValue)) { return .off }
        return read(saved.string(forKey: key))[prayer] ?? .sound
    }

    static func set(_ sound: PrayerSound, for prayers: [Prayer]) {
        let saved = UserDefaults.standard, wasOn = saved.bool(forKey: PrayerReminders.enabledKey)
        // Turning on the first one doesn't turn on the other four.
        var muted = wasOn ? Set((saved.string(forKey: PrayerReminders.mutedKey) ?? "").split(separator: ",").map(String.init)) : Set(Prayer.allCases.map(\.rawValue))
        var all = read(saved.string(forKey: key))
        for prayer in prayers { if sound == .off { muted.insert(prayer.rawValue) } else { muted.remove(prayer.rawValue); all[prayer] = sound } }
        saved.set(muted.sorted().joined(separator: ","), forKey: PrayerReminders.mutedKey)
        saved.set(write(all), forKey: key)
        saved.set(muted.count < Prayer.allCases.count, forKey: PrayerReminders.enabledKey)
    }

    var notification: UNNotificationSound? {
        switch self {
        case .off, .silent: nil
        case .sound: .default
        case .shortAthan, .fullAthan: Athan.isReady ? UNNotificationSound(named: UNNotificationSoundName(Athan.shortName)) : .default
        }
    }
}

/// The athan someone picked. It's their own recording, so it stays on this device.
@MainActor
final class Athan: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = Athan()
    nonisolated static let shortName = "h2-athan.caf"
    private static let fullKey = "h2_athan_file_v1", nameKey = "h2_athan_name_v1"
    @Published private(set) var isPlaying = false
    @Published private(set) var name = UserDefaults.standard.string(forKey: nameKey) ?? ""
    private var player: AVAudioPlayer?

    private static var support: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }
    /// iOS looks for notification sounds here.
    private static var short: URL { FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Sounds", isDirectory: true).appendingPathComponent(shortName) }
    private static var full: URL? { UserDefaults.standard.string(forKey: fullKey).map { support.appendingPathComponent($0) } }
    static var isReady: Bool { FileManager.default.fileExists(atPath: short.path) }

    /// Keeps the whole file for playing in the app & makes a 29-second one, because iOS stops notification sounds at 30.
    func use(_ url: URL) async -> Bool {
        stop()
        let allowed = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        let kept = "H2Athan.\(url.pathExtension.isEmpty ? "mp3" : url.pathExtension.lowercased())", to = Self.support.appendingPathComponent(kept), short = Self.short
        let worked = await Task.detached { () -> Bool in
            let files = FileManager.default
            do {
                try files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                try files.createDirectory(at: short.deletingLastPathComponent(), withIntermediateDirectories: true)
                let data = try Data(contentsOf: url)
                try data.write(to: to, options: .atomic)
                try? files.removeItem(at: short)
                try Self.shorten(to, to: short)
                return true
            } catch { return false }
        }.value
        guard worked else { return false }
        UserDefaults.standard.set(kept, forKey: Self.fullKey)
        name = url.deletingPathExtension().lastPathComponent
        UserDefaults.standard.set(name, forKey: Self.nameKey)
        return true
    }

    nonisolated static func shorten(_ from: URL, to: URL, seconds: Double = 29) throws {
        let source = try AVAudioFile(forReading: from), format = source.processingFormat, rate = format.sampleRate
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: format.channelCount, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        let result = try AVAudioFile(forWriting: to, settings: settings, commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        var left = AVAudioFrameCount(min(Double(source.length), seconds * rate)), started = false
        while left > 0, source.framePosition < source.length {
            guard let part = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: min(16_384, left)) else { throw CocoaError(.fileReadUnknown) }
            try source.read(into: part, frameCount: min(16_384, left))
            guard part.frameLength > 0 else { break }
            if let sound = part.floatChannelData {
                // Skips the quiet at the start, but never more than 10 seconds of it.
                if !started, Double(source.framePosition) < 10 * rate, !(0..<Int(part.frameLength)).contains(where: { abs(sound[0][$0]) > 0.01 }) { continue }
                started = true
                // Fades out over the last second & a half.
                let fade = 1.5 * rate
                if Double(left) < fade + Double(part.frameLength), !format.isInterleaved {
                    for channel in 0..<Int(format.channelCount) { for frame in 0..<Int(part.frameLength) { sound[channel][frame] *= Float(min(1, max(0, (Double(left) - Double(frame)) / fade))) } }
                }
            }
            try result.write(from: part)
            left -= min(left, part.frameLength)
        }
    }

    func play(short isShort: Bool = false) {
        guard let url = isShort ? Self.short : Self.full, let new = try? AVAudioPlayer(contentsOf: url) else { return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        new.delegate = self
        player = new
        isPlaying = new.play()
    }
    func stop() { player?.stop(); player = nil; isPlaying = false }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.stop() } }
}

/// One prayer: its notification, its alarm & a way to hear it.
struct PrayerControlView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var athan = Athan.shared
    let prayer: Prayer
    @AppStorage(PrayerSound.key) private var sounds = ""
    @AppStorage(PrayerReminders.mutedKey) private var muted = ""
    @AppStorage(PrayerReminders.enabledKey) private var isOn = false
    @AppStorage(PrayerAlarms.key) private var alarms = ""
    @AppStorage(PrayerAlarms.fajrAgainKey) private var fajrAgain = false
    @AppStorage(PrayerAlarms.fajrEarlyKey) private var fajrEarly = 0
    @State private var isPicking = false
    @State private var problem: String?

    var body: some View {
        let now = PrayerSound.of(prayer)
        ToolPage(title: prayer.title) {
            if let next = PrayerReminders.upcoming().first(where: { $0.prayer == prayer })?.date {
                BuddyHero(label: Calendar.current.isDateInToday(next) ? store.l("Today") : store.l("Tomorrow"), amount: next.formatted(date: .omitted, time: .shortened), note: store.l("It follows the new time every day."), place: .prayer, isShort: true).padding(.horizontal)
            }
            if PrayerAlarms.isAvailable { PrayerAlarmToggle(prayer: prayer, isCard: true) }
            HalalCard {
                Text(store.l("Notification")).h2Heading()
                ForEach(PrayerSound.allCases) { sound in
                    Button { pick(sound) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: sound.icon).font(.system(size: 18, weight: .bold)).foregroundStyle(now == sound ? .black : H2Theme.primaryText).frame(width: 46, height: 46).background(now == sound ? AnyShapeStyle(H2Theme.pop(BuddyPlace.prayer.tint)) : AnyShapeStyle(H2Theme.obsidianElevated), in: .circle)
                            VStack(alignment: .leading, spacing: 1) { Text(store.l(sound.title)).font(.system(size: 18, weight: .heavy, design: .rounded)); Text(store.l(sound.note)).font(.subheadline).foregroundStyle(.secondary) }
                            Spacer(minLength: 0)
                            if now == sound { Image(systemName: "checkmark").font(.headline.bold()).foregroundStyle(H2Theme.pop(BuddyPlace.prayer.tint)) }
                        }
                        .frame(minHeight: 54).contentShape(.rect)
                    }
                    .buttonStyle(.h2Press).accessibilityAddTraits(now == sound ? .isSelected : [])
                }
                Button { PrayerSound.set(now, for: Prayer.allCases); save(); H2Haptic.success() } label: { Text(store.l("Use this for all five")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }.buttonStyle(.bordered)
                if let problem { Text(store.l(problem)).font(.caption).foregroundStyle(H2Theme.notice) }
            }
            HalalCard {
                Text(store.l("My athan")).h2Heading()
                Text(Athan.isReady ? athan.name : store.l("Pick a recording you like from Files. Until then, the usual sound plays.")).font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button { isPicking = true } label: { Label(store.l(Athan.isReady ? "Change" : "Pick a file"), systemImage: "folder.fill").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.borderedProminent).tint(store.activeAccent.primary)
                    if Athan.isReady { Button { athan.isPlaying ? athan.stop() : athan.play() } label: { Label(store.l(athan.isPlaying ? "Stop" : "Play"), systemImage: athan.isPlaying ? "stop.fill" : "play.fill").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.bordered) }
                }
                Text(store.l("iPhone stops a notification sound at 30 seconds. Tap the notification to hear the full athan.")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.audio]) { result in
            guard case .success(let url) = result else { return }
            Task { problem = await athan.use(url) ? nil : "That file couldn't be used. Try an MP3 or M4A."; save() }
        }
        .onChange(of: "\(fajrAgain)\(fajrEarly)") { save() }
        .onDisappear { athan.stop() }
    }

    private func pick(_ sound: PrayerSound) {
        PrayerSound.set(sound, for: [prayer])
        H2Haptic.tap()
        if sound.isAthan, !Athan.isReady { isPicking = true }
        Task {
            if sound != .off, !(await NotificationAndSecurityService.requestNotificationPermission()) { problem = "Notifications are off for BUDget in iPhone Settings." }
            await PrayerReminders.refresh(language: store.appLanguage)
        }
    }
    private func save() { Task { await PrayerReminders.refresh(language: store.appLanguage) } }
}

/// A real alarm that rings in silent mode, one switch away.
struct PrayerAlarmToggle: View {
    @EnvironmentObject private var store: AppDataStore
    let prayer: Prayer
    var isCard = false
    @AppStorage(PrayerAlarms.key) private var alarms = ""
    @AppStorage(PrayerAlarms.fajrAgainKey) private var fajrAgain = false
    @AppStorage(PrayerAlarms.fajrEarlyKey) private var fajrEarly = 0
    @State private var isBlocked = false

    private var isOn: Bool { alarms.split(separator: ",").contains(Substring(prayer.rawValue)) }

    var body: some View { if isCard { HalalCard { content } } else { content } }

    @ViewBuilder private var content: some View {
        let next = PrayerReminders.upcoming().first { $0.prayer == prayer }?.date
        Toggle(isOn: Binding(get: { isOn }, set: { flip($0) })) {
            Label {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(store.l(prayer.title)) \(store.l("alarm"))").font(.system(size: 18, weight: .heavy, design: .rounded))
                    Text(isOn ? next.map { "\(store.l("Rings")) \($0.addingTimeInterval(prayer == .fajr ? -Double(fajrEarly) * 60 : 0).formatted(date: .omitted, time: .shortened)), \(store.l("and moves with the time each day"))" } ?? "" : store.l("Rings even in silent mode")).font(.subheadline).foregroundStyle(.secondary)
                }
            } icon: { Image(systemName: "alarm.fill").foregroundStyle(H2Theme.pop(BuddyPlace.prayer.tint)) }
        }
        .tint(H2Theme.pop(BuddyPlace.prayer.tint)).frame(minHeight: 48)
        if isOn, prayer == .fajr, isCard {
            Picker(store.l("Ring for Fajr"), selection: $fajrEarly) {
                Text(store.l("At the time")).tag(0)
                ForEach([10, 15, 30, 45, 60], id: \.self) { Text("\($0) \(store.l("minutes before"))").tag($0) }
            }
            Toggle(store.l("Ring again 10 minutes later"), isOn: $fajrAgain).tint(H2Theme.pop(BuddyPlace.prayer.tint))
        }
        if isBlocked { Text(store.l("Allow alarms for BUDget in iPhone Settings.")).font(.caption).foregroundStyle(H2Theme.notice) }
    }

    private func flip(_ on: Bool) {
        var names = Set(alarms.split(separator: ",").map(String.init))
        if on { names.insert(prayer.rawValue) } else { names.remove(prayer.rawValue) }
        alarms = names.sorted().joined(separator: ",")
        H2Haptic.tap()
        Task {
            if on { isBlocked = !(await PrayerAlarms.ask()) }
            await PrayerReminders.refresh(language: store.appLanguage)
            await PrayerAlarms.refresh(language: store.appLanguage)
            PrayerAlarms.scheduleTopUp()
        }
    }
}
