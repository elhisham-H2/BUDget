//
//  BudgetAppApp.swift
//  BudgetApp
//
//  Created by Hisham Hisham on 2026-10-26.
//

import SwiftUI
import AppIntents

@main
struct BudgetAppApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(BudgetAppDelegate.self) private var appDelegate
    #endif

    init() {
        BudgetAppShortcuts.updateAppShortcutParameters()
        H2TipsCatalog.configure()
        #if os(iOS)
        BigTitles.use()
        #endif
        // iOS opens BUDget in the background when you arrive somewhere, before any screen is shown.
        NearbyCardService.shared.resume()
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .task {
                    await SupportedCurrency.refreshLiveRates()
                }
        }
        #if os(iOS)
        .backgroundTask(.appRefresh(PrayerAlarms.topUp)) {
            await PrayerReminders.refresh(language: H2L10n.currentLanguage)
            await PrayerAlarms.scheduleTopUp()
        }
        #endif

        #if os(macOS)
        MenuBarExtra("BUDget", systemImage: "dollarsign.circle.fill") {
            MacMenuBarExtraView()
        }
        .menuBarExtraStyle(.window)
        #endif
    }
}

#if os(macOS)
private struct MacMenuBarExtraView: View {
    @Environment(\.openWindow) private var openWindow
    @State private var snapshot: WidgetBudgetSnapshot = BudgetSharedBridge.loadSnapshot()
    @State private var isPrivacy: Bool = BudgetSharedBridge.isPrivacyModeEnabled()
    @State private var loggedBanner: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("BUDget Live")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(isPrivacy ? "••••" : BudgetSharedBridge.formatCurrency(snapshot.safeToSpendToday))
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                        .foregroundStyle(snapshot.safeToSpendToday >= 0 ? .green : .red)
                }
                Spacer()
                Button {
                    isPrivacy.toggle()
                    BudgetSharedBridge.setPrivacyModeEnabled(isPrivacy)
                } label: {
                    Image(systemName: isPrivacy ? "eye.slash.fill" : "eye.fill")
                }
                .buttonStyle(.bordered)
                .help("Toggle Privacy Mode")
            }

            Text("Monthly Left: \(isPrivacy ? "••••" : BudgetSharedBridge.formatCurrency(snapshot.remainingBudget))")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                quickSpendButton(title: "☕️ $5", amount: 5, label: "Coffee", categoryHint: "Dining")
                quickSpendButton(title: "🥗 $15", amount: 15, label: "Lunch", categoryHint: "Dining")
                quickSpendButton(title: "🛍️ $25", amount: 25, label: "Quick Spend", categoryHint: "Everyday")
            }

            if let loggedBanner {
                Text(loggedBanner)
                    .font(.caption2.bold())
                    .foregroundStyle(.green)
            }

            Divider()

            HStack {
                Button("Open BUDget") {
                    openWindow(id: "main")
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
                .buttonStyle(.borderedProminent)
                Spacer()
                Button("Refresh") {
                    snapshot = BudgetSharedBridge.loadSnapshot()
                    isPrivacy = BudgetSharedBridge.isPrivacyModeEnabled()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .frame(width: 280)
        .onAppear {
            snapshot = BudgetSharedBridge.loadSnapshot()
            isPrivacy = BudgetSharedBridge.isPrivacyModeEnabled()
        }
    }

    private func quickSpendButton(title: String, amount: Double, label: String, categoryHint: String) -> some View {
        Button(title) {
            let action = WidgetPendingAction(
                kind: .logTransaction,
                title: label,
                amount: amount,
                isIncome: false,
                categoryId: nil,
                categoryNameHint: categoryHint,
                notes: "Quick logged from Mac Menu Bar"
            )
            BudgetSharedBridge.enqueueAction(action)
            loggedBanner = "Queued \(BudgetSharedBridge.formatCurrency(amount)) \(label)"
        }
        .buttonStyle(.bordered)
    }
}
#endif
