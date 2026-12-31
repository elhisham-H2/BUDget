import SwiftUI
import UserNotifications

/// Two small nudges before bed for people who sleep with their Apple Watch on: charge it, then wear it.
enum Bedtime {
    static let onKey = "h2_bed_on_v1", timeKey = "h2_bed_time_v1"
    static let charge = 60, wear = 15
    private static let ids = ["h2_bed_charge", "h2_bed_wear"]

    /// Minutes after midnight, going back over midnight when it has to.
    static func before(_ bed: Int, by minutes: Int) -> Int { ((bed - minutes) % 1_440 + 1_440) % 1_440 }

    /// The middle one of the times you fell asleep lately, to the nearest 5 minutes. Nights are counted from noon, so 23:50 & 00:10 are close.
    static func usual(_ asleep: [Date], calendar: Calendar = .current) -> Int? {
        let nights = Dictionary(grouping: asleep) { calendar.startOfDay(for: $0.addingTimeInterval(-43_200)) }.values.compactMap { $0.min() }
        let times = nights.map { date in (calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date) - 720 + 1_440) % 1_440 }.sorted()
        guard times.count >= 3 else { return nil }
        return ((times[times.count / 2] + 2) / 5 * 5 + 720) % 1_440
    }

    /// `false` means notifications are off.
    @discardableResult
    static func refresh() async -> Bool {
        let center = UNUserNotificationCenter.current(), saved = UserDefaults.standard
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard saved.bool(forKey: onKey) else { return true }
        guard await NotificationAndSecurityService.requestNotificationPermission() else { return false }
        let bed = saved.object(forKey: timeKey) as? Int ?? 23 * 60
        let words = [("Charge your Apple Watch", "Bed's in an hour. A quick charge now covers the whole night.", charge), ("Put your Apple Watch on", "Bed's in 15 minutes. Wear it so it can track your sleep.", wear)]
        for (id, item) in zip(ids, words) {
            let content = UNMutableNotificationContent(), at = before(bed, by: item.2)
            (content.title, content.body, content.sound) = (H2L10n.t(item.0, language: H2L10n.currentLanguage), H2L10n.t(item.1, language: H2L10n.currentLanguage), .default)
            content.userInfo = ["deepLink": "budgetapp://tool/health"]
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: at / 60, minute: at % 60), repeats: true)))
        }
        return true
    }
}

struct BedtimeCard: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var book = BodyBook.shared
    @AppStorage(Bedtime.onKey) private var isOn = false
    @AppStorage(Bedtime.timeKey) private var bed = 23 * 60
    @State private var isBlocked = false

    var body: some View {
        HalalCard {
            Toggle(isOn: $isOn) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(store.l("Apple Watch at bedtime"), systemImage: "applewatch").font(.headline)
                    Text(store.l("Charge it an hour before bed, then put it on 15 minutes before.")).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .tint(store.activeAccent.primary)
            if isOn {
                DatePicker(store.l("Bedtime"), selection: Binding(get: { Calendar.current.date(bySettingHour: bed / 60, minute: bed % 60, second: 0, of: Date()) ?? Date() }, set: { let parts = Calendar.current.dateComponents([.hour, .minute], from: $0); bed = (parts.hour ?? 23) * 60 + (parts.minute ?? 0) }), displayedComponents: .hourAndMinute).font(.headline)
                HStack { HealthNumber("Charge", ClassTime.clock(Bedtime.before(bed, by: Bedtime.charge))); HealthNumber("Wear", ClassTime.clock(Bedtime.before(bed, by: Bedtime.wear))) }
                if let usual = book.usualBedtime, abs(usual - bed) >= 15 {
                    Button { bed = usual; H2Haptic.success() } label: { Label("\(store.l("Use my usual bedtime")), \(ClassTime.clock(usual))", systemImage: "sparkles").font(.subheadline.bold()).frame(minHeight: 44) }.buttonStyle(.plain)
                }
                if isBlocked { Text(store.l("Notifications are off for BUDget. Turn them on in iPhone Settings.")).font(.caption).foregroundStyle(H2Theme.notice) }
            }
        }
        .onChange(of: isOn) { update() }
        .onChange(of: bed) { update() }
    }
    private func update() { Task { isBlocked = !(await Bedtime.refresh()) } }
}
