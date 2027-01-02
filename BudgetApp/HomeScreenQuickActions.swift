import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The shortcuts shown when BUDget's Home Screen icon is touched & held.
enum HomeScreenQuickAction: String, CaseIterable, Identifiable {
    case addExpense = "add-expense"
    case addIncome = "add-income"
    case vault
    case coach

    var id: String { rawValue }

    /// Localization key.
    var title: String {
        switch self {
        case .addExpense: return "Add Expense"
        case .addIncome: return "Add Income"
        case .vault: return "Health Card & Passes"
        case .coach: return "Ask Buddy H²"
        }
    }

    var icon: String {
        switch self {
        case .addExpense: return "plus.circle.fill"
        case .addIncome: return "arrow.down.left.circle.fill"
        case .vault: return "cross.case.fill"
        case .coach: return "sparkles"
        }
    }
}

/// Holds the chosen shortcut until the app is ready to show it.
@MainActor
@Observable
final class QuickActionCenter {
    static let shared = QuickActionCenter()
    var pending: HomeScreenQuickAction?

    /// Hands over the waiting shortcut once, and only when the app is unlocked & free to show it.
    func take(whenReady isReady: Bool) -> HomeScreenQuickAction? {
        guard isReady, let action = pending else { return nil }
        pending = nil
        return action
    }
}

struct QuickActionPresenter: ViewModifier {
    @ObservedObject var store: AppDataStore
    @Binding var selectedTab: Int
    /// False while the app is signed out, locked, showing the splash screen or showing another sheet.
    let isReady: Bool

    @State private var presented: HomeScreenQuickAction?

    func body(content: Content) -> some View {
        content
            .onChange(of: QuickActionCenter.shared.pending, initial: true) { presentIfReady() }
            .onChange(of: isReady) { presentIfReady() }
            .onChange(of: store.appLanguage, initial: true) { registerShortcuts() }
            .sheet(item: $presented, onDismiss: presentIfReady) { action in
                screen(for: action)
                    .environmentObject(store)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
    }

    @ViewBuilder
    private func screen(for action: HomeScreenQuickAction) -> some View {
        switch action {
        case .addExpense:
            AddTransactionView(selectedTab: $selectedTab, isPresentedAsSheet: true)
        case .addIncome:
            AddTransactionView(selectedTab: $selectedTab, isPresentedAsSheet: true, initialType: .income)
        case .vault:
            let _ = SecureVaultStore.shared.loadOpenItems()
            CardVaultView(initialItemId: SecureVaultStore.shared.healthCard?.id)
        case .coach:
            PlanGate(feature: .coach) { AICoachView() }
        }
    }

    private func presentIfReady() {
        // A shortcut never replaces a sheet that's already open, so nothing half-typed is lost.
        if let action = QuickActionCenter.shared.take(whenReady: isReady && presented == nil) {
            presented = action
        }
    }

    private func registerShortcuts() {
        #if os(iOS)
        UIApplication.shared.shortcutItems = HomeScreenQuickAction.allCases.map { action in
            UIApplicationShortcutItem(
                type: action.rawValue,
                localizedTitle: store.l(action.title),
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: action.icon)
            )
        }
        #endif
    }
}

#if os(iOS)
/// Receives the shortcut when it launches the app.
final class BudgetAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let item = options.shortcutItem {
            QuickActionCenter.shared.pending = HomeScreenQuickAction(rawValue: item.type)
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = BudgetSceneDelegate.self
        return configuration
    }
}

/// Receives the shortcut when the app is already running.
final class BudgetSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let action = HomeScreenQuickAction(rawValue: shortcutItem.type)
        QuickActionCenter.shared.pending = action
        completionHandler(action != nil)
    }
}
#endif
