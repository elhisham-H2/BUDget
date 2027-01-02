import SwiftUI
import UserNotifications
#if os(iOS)
import UIKit
#endif

/// Shared low-latency Taptic Engine feedback controller used across the entire app.
@MainActor
enum H2Haptic {
    static let enabledDefaultsKey = "h2_haptics_enabled_v1"
    static let strengthDefaultsKey = "h2_haptics_strength_v1"

    enum StrengthLevel: String, CaseIterable, Identifiable {
        case subtle = "Subtle"
        case crisp = "Crisp"
        case strong = "Strong"
        var id: String { rawValue }
        var scale: Double {
            switch self {
            case .subtle: return 0.68
            case .crisp: return 1.0
            case .strong: return 1.32
            }
        }
    }

    static var isEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: enabledDefaultsKey) == nil { return true }
            return UserDefaults.standard.bool(forKey: enabledDefaultsKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledDefaultsKey)
        }
    }

    static var strengthLevel: StrengthLevel {
        get {
            let raw = UserDefaults.standard.string(forKey: strengthDefaultsKey) ?? StrengthLevel.crisp.rawValue
            return StrengthLevel(rawValue: raw) ?? .crisp
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: strengthDefaultsKey)
        }
    }

    private static var scale: Double { strengthLevel.scale }

    #if os(iOS)
    private static let lightGen = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidGen = UIImpactFeedbackGenerator(style: .rigid)
    private static let selectionGen = UISelectionFeedbackGenerator()
    private static let notifyGen = UINotificationFeedbackGenerator()
    #endif

    static func warmUp() {
        guard isEnabled else { return }
        #if os(iOS)
        lightGen.prepare()
        mediumGen.prepare()
        selectionGen.prepare()
        notifyGen.prepare()
        #endif
    }

    private static func clamped(_ strength: Double) -> CGFloat {
        CGFloat(min(1.0, max(0.15, strength * scale)))
    }

    static func selection() {
        guard isEnabled else { return }
        #if os(iOS)
        selectionGen.prepare()
        selectionGen.selectionChanged()
        selectionGen.prepare()
        #endif
    }

    static func light(_ strength: Double = 0.6) {
        guard isEnabled else { return }
        #if os(iOS)
        lightGen.prepare()
        lightGen.impactOccurred(intensity: clamped(strength))
        lightGen.prepare()
        #endif
    }

    static func tap(_ strength: Double = 0.72) {
        guard isEnabled else { return }
        #if os(iOS)
        mediumGen.prepare()
        mediumGen.impactOccurred(intensity: clamped(strength))
        mediumGen.prepare()
        #endif
    }

    static func heavy(_ strength: Double = 0.92) {
        guard isEnabled else { return }
        #if os(iOS)
        heavyGen.prepare()
        heavyGen.impactOccurred(intensity: clamped(strength))
        heavyGen.prepare()
        #endif
    }

    static func soft(_ strength: Double = 0.72) {
        guard isEnabled else { return }
        #if os(iOS)
        softGen.prepare()
        softGen.impactOccurred(intensity: clamped(strength))
        softGen.prepare()
        #endif
    }

    static func rigid(_ strength: Double = 0.8) {
        guard isEnabled else { return }
        #if os(iOS)
        rigidGen.prepare()
        rigidGen.impactOccurred(intensity: clamped(strength))
        rigidGen.prepare()
        #endif
    }

    static func bead() {
        rigid(0.82)
    }

    static func success() { notify(.success) }
    static func warning() { notify(.warning) }
    static func failure() { notify(.error) }

    /// Crisp 2-beat tactile pop when opening cards, passes, or Apple Wallet sheets.
    static func cardPop() {
        guard isEnabled else { return }
        #if os(iOS)
        mediumGen.prepare()
        mediumGen.impactOccurred(intensity: clamped(0.78))
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(55))
            guard isEnabled else { return }
            lightGen.prepare()
            lightGen.impactOccurred(intensity: clamped(0.58))
        }
        #endif
    }

    /// Snappy double pulse for copying, scanning, pinning passes, or major confirms.
    static func doubleTap() {
        guard isEnabled else { return }
        #if os(iOS)
        rigidGen.prepare()
        rigidGen.impactOccurred(intensity: clamped(0.76))
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            guard isEnabled else { return }
            lightGen.prepare()
            lightGen.impactOccurred(intensity: clamped(0.68))
        }
        #endif
    }

    #if os(iOS)
    private static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard isEnabled else { return }
        notifyGen.prepare()
        notifyGen.notificationOccurred(type)
        notifyGen.prepare()
    }
    #else
    private enum StubNotify { case success, warning, error }
    private static func notify(_ type: StubNotify) {}
    #endif
}

/// If BUDget is closed halfway through typing a purchase, a quiet reminder comes a little later.
enum UnsavedReminder {
    private static let id = "h2_unsaved_purchase"
    static func set(title: String, amount: String) {
        let content = UNMutableNotificationContent()
        content.title = H2L10n.t("You didn't save that yet", language: H2L10n.currentLanguage)
        content.body = H2L10n.t("Open BUDget to finish logging it.", language: H2L10n.currentLanguage)
        content.sound = .default
        content.userInfo = ["deepLink": "budgetapp://tab/add"]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 180, repeats: false)))
    }
    static func clear() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }
}

// MARK: - In-App Feedback & Direct @h2.buddy DM

nonisolated enum H2FeedbackCategory: String, CaseIterable, Identifiable, Sendable {
    case idea = "Feature Idea"
    case bug = "Bug Report"
    case widgets = "Widgets & Watch"
    case praise = "Just Saying Hi"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .idea: return "lightbulb.fill"
        case .bug: return "ladybug.fill"
        case .widgets: return "apps.iphone"
        case .praise: return "heart.fill"
        }
    }

    var tint: Color {
        switch self {
        case .idea: return .yellow
        case .bug: return .orange
        case .widgets: return .cyan
        case .praise: return .pink
        }
    }
}

nonisolated enum H2FeedbackSupport {
    static let instagramHandle = "h2.buddy"
    static let instagramDMURL = URL(string: "https://ig.me/m/h2.buddy")!
    static let instagramProfileURL = URL(string: "https://www.instagram.com/h2.buddy/")!

    static func compose(
        category: H2FeedbackCategory,
        message: String,
        includeDiagnostics: Bool,
        diagnostics: String
    ) -> String {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines: [String] = [
            "BUDget Feedback — \(category.rawValue)"
        ]
        if !trimmed.isEmpty {
            lines.append("")
            lines.append(trimmed)
        }
        if includeDiagnostics {
            let cleanDiag = diagnostics.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanDiag.isEmpty {
                lines.append("")
                lines.append("--- Device Info (No financial data) ---")
                lines.append(cleanDiag)
            }
        }
        return lines.joined(separator: "\n")
    }

    @MainActor
    static func nonSensitiveDiagnostics(languageCode: String, currencyCode: String) -> String {
        let info = Bundle.main.infoDictionary
        let shortVersion = info?["CFBundleShortVersionString"] as? String ?? "3.1"
        let build = info?["CFBundleVersion"] as? String ?? "18"
        #if os(iOS)
        let osText = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        let deviceText = UIDevice.current.model
        #else
        let osText = ProcessInfo.processInfo.operatingSystemVersionString
        let deviceText = "Apple"
        #endif
        return "App: BUDget \(shortVersion) (\(build)) | \(deviceText) · \(osText) | Lang: \(languageCode) | Currency: \(currencyCode)"
    }
}

struct FeedbackCenterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var store: AppDataStore

    @State private var category: H2FeedbackCategory = .idea
    @State private var message: String = ""
    @State private var includeDiagnostics: Bool = true
    @State private var didCelebrate: Bool = false
    @State private var handleCopied: Bool = false
    @State private var feedbackCopied: Bool = false

    private var diagnosticsText: String {
        H2FeedbackSupport.nonSensitiveDiagnostics(
            languageCode: store.appLanguage.rawValue,
            currencyCode: store.activeProfile?.currency.rawValue ?? "CAD"
        )
    }

    private var composedMessage: String {
        H2FeedbackSupport.compose(
            category: category,
            message: message,
            includeDiagnostics: includeDiagnostics,
            diagnostics: diagnosticsText
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    heroHeader
                    directInstagramCard
                    composerCard
                    actionButtons
                }
                .padding()
                .frame(maxWidth: 640)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Feedback & @h2.buddy"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }

    private var heroHeader: some View {
        HalalCard {
            HStack(spacing: 14) {
                BudGlyphView(mood: didCelebrate ? .hype : .cheer)
                    .frame(width: 68, height: 68)
                    .scaleEffect(didCelebrate && !reduceMotion ? 1.08 : 1.0)
                    .animation(reduceMotion ? .none : .spring(response: 0.38, dampingFraction: 0.65), value: didCelebrate)

                VStack(alignment: .leading, spacing: 4) {
                    Text(didCelebrate ? store.l("Bud ¢: Thank you!") : store.l("Talk straight to H²"))
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                    Text(didCelebrate
                         ? store.l("Your note is copied and ready — paste it right into your @h2.buddy DM!")
                         : store.l("Ideas, bugs, widget requests, or just saying salam — every message goes straight to the creator."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var directInstagramCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "paperplane.circle.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Message @h2.buddy"))
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                        Text("instagram.com/h2.buddy")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button {
                        copyText("@\(H2FeedbackSupport.instagramHandle)")
                        withAnimation { handleCopied = true }
                        H2Haptic.tap()
                    } label: {
                        Label(handleCopied ? store.l("Copied") : store.l("Copy Handle"), systemImage: handleCopied ? "checkmark.circle.fill" : "doc.on.doc")
                            .font(.caption.weight(.bold))
                    }
                    .buttonStyle(.bordered)
                }

                HStack(spacing: 10) {
                    Button {
                        H2Haptic.success()
                        openURL(H2FeedbackSupport.instagramDMURL)
                    } label: {
                        Label(store.l("Open Instagram DM"), systemImage: "bubble.left.and.bubble.right.fill")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)

                    Button {
                        openURL(H2FeedbackSupport.instagramProfileURL)
                    } label: {
                        Label(store.l("Profile"), systemImage: "arrow.up.right")
                            .font(.subheadline.weight(.bold))
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var composerCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(store.l("Write Feedback"))
                    .font(.system(.headline, design: .rounded, weight: .heavy))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(H2FeedbackCategory.allCases) { item in
                            let selected = category == item
                            Button {
                                category = item
                                H2Haptic.tap(0.5)
                            } label: {
                                Label(store.l(item.rawValue), systemImage: item.icon)
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        selected
                                        ? AnyShapeStyle(item.tint.opacity(0.24))
                                        : AnyShapeStyle(H2Theme.obsidianElevated),
                                        in: .capsule
                                    )
                                    .overlay(
                                        Capsule().stroke(selected ? item.tint : Color.white.opacity(0.1), lineWidth: 1)
                                    )
                                    .foregroundStyle(selected ? item.tint : H2Theme.primaryText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                TextField(
                    store.l("What should BUDget do next, or what can be smoother?"),
                    text: $message,
                    axis: .vertical
                )
                .lineLimit(4...8)
                .padding(12)
                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 14, style: .continuous))

                Toggle(isOn: $includeDiagnostics) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Include basic device info"))
                            .font(.subheadline.weight(.semibold))
                        Text(store.l("Version, device & language only — never balances or transactions."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(store.activeAccent.primary)
            }
        }
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button {
                copyText(composedMessage)
                H2Haptic.success()
                withAnimation {
                    didCelebrate = true
                    feedbackCopied = true
                }
                openURL(H2FeedbackSupport.instagramDMURL)
            } label: {
                Label(store.l("Copy Note & Open @h2.buddy DM"), systemImage: "paperplane.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)

            HStack(spacing: 10) {
                Button {
                    copyText(composedMessage)
                    H2Haptic.success()
                    withAnimation {
                        didCelebrate = true
                        feedbackCopied = true
                    }
                } label: {
                    Label(feedbackCopied ? store.l("Copied!") : store.l("Copy Only"), systemImage: feedbackCopied ? "checkmark" : "doc.on.doc")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)

                ShareLink(item: composedMessage) {
                    Label(store.l("Share Feedback"), systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func copyText(_ value: String) {
        #if os(iOS)
        UIPasteboard.general.string = value
        #endif
    }
}
