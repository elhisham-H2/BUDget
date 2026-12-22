import SwiftUI

@main
struct BudgetTVApp: App {
    @StateObject private var store = TVFinanceStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
