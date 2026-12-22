import SwiftUI

@main
struct BudgetWatch_Watch_AppApp: App {
    @StateObject private var store = WatchFinanceStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
