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
        #if os(iOS)
        BigTitles.use()
        #endif
        // iOS opens BUDget in the background when you arrive somewhere, before any screen is shown.
        NearbyCardService.shared.resume()
    }

    var body: some Scene {
        WindowGroup {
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
    }
}
