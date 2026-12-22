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
    init() {
        BudgetAppShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .tint(H2Theme.royalPurple)
        }
    }
}
