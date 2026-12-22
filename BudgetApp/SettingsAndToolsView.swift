import SwiftUI
import UniformTypeIdentifiers

struct SettingsAndToolsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @StateObject private var syncService = CrossDeviceSyncService.shared
    @StateObject private var locationService = LocationService.shared

    @State private var editableName = ""
    @State private var editableEmail = ""
    @State private var selectedCurrency: SupportedCurrency = .cad
    @State private var selectedAccent: H2ThemeAccent = .royalPurple
    @State private var cycleStartDay = 1

    @State private var csvShareURL: URL? = nil
    @State private var jsonShareURL: URL? = nil
    @State private var showingImporter = false
    @State private var statusBanner: String? = nil
    @State private var showingClearAlert = false
    @State private var showingTipsSheet = false

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    if let statusBanner {
                        Section {
                            Label(statusBanner, systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }

                    // MARK: - Active Account & Personalization
                    Section("Account & Personalization") {
                        if let profile = store.activeProfile {
                            HStack(spacing: 12) {
                                Text(profile.avatarEmoji)
                                    .font(.title2)
                                    .frame(width: 44, height: 44)
                                    .background(store.activeAccent.primary.opacity(0.25))
                                    .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.displayName)
                                        .font(.headline.bold())
                                        .foregroundStyle(.white)
                                    Text("@\(profile.username) • \(profile.role.rawValue)")
                                        .font(.caption)
                                        .foregroundStyle(store.activeAccent.highlight)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 4)
                        }

                        TextField("Display Name", text: $editableName)
                        TextField("Email", text: $editableEmail)
                            .h2EmailKeyboard()

                        Picker("Currency", selection: $selectedCurrency) {
                            ForEach(SupportedCurrency.allCases) { curr in
                                Text("\(curr.rawValue) (\(curr.symbolPrefix))").tag(curr)
                            }
                        }

                        Picker("Theme Accent", selection: $selectedAccent) {
                            ForEach(H2ThemeAccent.allCases) { accent in
                                Text(accent.rawValue).tag(accent)
                            }
                        }

                        Stepper("Cycle Start Day: \(cycleStartDay)", value: $cycleStartDay, in: 1...28)

                        Button {
                            store.updateActiveProfileSettings(
                                displayName: editableName,
                                email: editableEmail,
                                currency: selectedCurrency,
                                themeAccent: selectedAccent,
                                cycleStartDay: cycleStartDay
                            )
                            statusBanner = "Profile settings saved and synced."
                        } label: {
                            Label("Save Profile Preferences", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(store.activeAccent.highlight)
                        }

                        Button(role: .destructive) {
                            dismiss()
                            store.signOut()
                        } label: {
                            Label("Switch Account / Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - Multi-Device Database & Sync
                    Section("Database & Cross-Device Sync") {
                        HStack {
                            Label("SQLite Vault Accounts", systemImage: "cylinder.split.1x2.fill")
                            Spacer()
                            Text("\(store.profiles.count) stored")
                                .foregroundStyle(store.activeAccent.highlight)
                        }

                        Toggle(isOn: Binding(
                            get: { syncService.isP2PSyncActive },
                            set: { syncService.toggleP2PSync($0) }
                        )) {
                            Label("Local Wi-Fi Sync (iPhone, iPad, Mac, TV)", systemImage: "wifi.circle.fill")
                        }
                        .tint(store.activeAccent.primary)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(syncService.syncStatusText)
                                .font(.caption.bold())
                                .foregroundStyle(store.activeAccent.highlight)
                            if !syncService.connectedPeers.isEmpty {
                                Text("Connected: \(syncService.connectedPeers.joined(separator: ", "))")
                                    .font(.caption2)
                                    .foregroundStyle(.green)
                            } else {
                                Text("Syncs via App Group, iCloud Key-Value Store, WatchConnectivity & Bonjour.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        HStack {
                            Button("Push Sync Now") {
                                store.broadcastCrossDeviceSync()
                                statusBanner = "Broadcasted encrypted snapshot to linked devices."
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.activeAccent.primary)

                            Spacer()

                            Button("Pull Cloud") {
                                store.pullRemoteSyncNow()
                                statusBanner = "Checked iCloud & device sync inbox."
                            }
                            .buttonStyle(.bordered)
                            .tint(store.activeAccent.highlight)
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - System Surfaces, Location & Security
                    Section("System Surfaces, GPS & Security") {
                        Toggle(isOn: $store.isPrivacyMode) {
                            Label("Privacy Mode (Hide Amounts)", systemImage: "eye.slash.fill")
                        }
                        .tint(store.activeAccent.primary)

                        Toggle(isOn: $store.isBiometricLockEnabled) {
                            Label("Require Face ID / Touch ID", systemImage: "faceid")
                        }
                        .tint(store.activeAccent.primary)

                        Toggle(isOn: $store.autoLocationTagEnabled) {
                            Label("Auto-Tag GPS on Purchases", systemImage: "location.fill")
                        }
                        .tint(store.activeAccent.primary)

                        if !locationService.isAuthorized {
                            Button {
                                locationService.requestPermissionIfNeeded()
                                statusBanner = "Location permission requested for Spending Map."
                            } label: {
                                Label("Grant Location Permission", systemImage: "location.circle")
                                    .foregroundStyle(store.activeAccent.highlight)
                            }
                        }

                        Toggle(isOn: Binding(
                            get: { store.billNotificationsEnabled },
                            set: { enabled in
                                Task {
                                    if enabled {
                                        let granted = await NotificationAndSecurityService.requestNotificationPermission()
                                        store.billNotificationsEnabled = granted
                                        if granted {
                                            await NotificationAndSecurityService.scheduleBillReminders(for: store.monthlyBills)
                                            statusBanner = "Bill reminders scheduled 1 day before each due date."
                                        } else {
                                            statusBanner = "Enable Notifications in System Settings for alerts."
                                        }
                                    } else {
                                        store.billNotificationsEnabled = false
                                        await NotificationAndSecurityService.clearBillReminders()
                                    }
                                }
                            }
                        )) {
                            Label("Bill Due Reminders", systemImage: "bell.badge.fill")
                        }
                        .tint(store.activeAccent.primary)

                        #if os(iOS)
                        HStack {
                            Label("Dynamic Island Live Pulse", systemImage: "island.fill")
                            Spacer()
                            Button(store.isLiveActivityActive ? "Stop" : "Start") {
                                if store.isLiveActivityActive {
                                    store.stopLiveActivity()
                                    statusBanner = "Live Activity stopped."
                                } else {
                                    store.startLiveActivity()
                                    statusBanner = "Live Budget Pulse started on Dynamic Island."
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.isLiveActivityActive ? .red : store.activeAccent.primary)
                        }
                        #endif
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - Widgets & Siri Ecosystem
                    Section("Widgets, Watch, TV & Siri") {
                        VStack(alignment: .leading, spacing: 8) {
                            ecosystemRow(icon: "rectangle.grid.2x2.fill", color: store.activeAccent.highlight, title: "Home & Lock Screen Widgets", detail: "All 4 widgets (H² Pulse, Category Tracker, Upcoming Bills, Savings Goals) work on Home Screen, Lock Screen & StandBy.")
                            ecosystemRow(icon: "applewatch.watchface", color: .purple, title: "Watch & TV Companion", detail: "Quick-log on Apple Watch & view living-room Wealth Board on Apple TV.")
                            ecosystemRow(icon: "waveform", color: .teal, title: "Siri & Apple Pay Shortcuts", detail: "Auto-capture Apple Pay taps, card last4 & GPS location.")
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - New User Tips & Tricks + About App & Developer
                    Section("Tips, Tricks & Guides") {
                        Button {
                            showingTipsSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "lightbulb.max.fill")
                                    .font(.title3)
                                    .foregroundStyle(.yellow)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Tips & Tricks for New Users")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.white)
                                    Text("Master Apple Pay auto-tap, Lock Screen widgets, Bill Splitting, GPS Map & Kid Mode.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)

                        ecosystemRow(
                            icon: "sparkles.rectangle.stack.fill",
                            color: store.activeAccent.highlight,
                            title: "Pro Tip: Apple Pay Shortcuts Trigger",
                            detail: "Create a Personal Automation on iPhone (When I tap any card -> Open URL budgetapp://add?amount=...) to auto-tag your card & GPS!"
                        )
                        ecosystemRow(
                            icon: "lock.iphone",
                            color: .purple,
                            title: "Pro Tip: Lock Screen & Control Center",
                            detail: "Customize your Lock Screen to pin Safe-to-Spend, Next Due Bill, Category Gauge & Savings circular/rectangular widgets."
                        )
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section("About H² Finance & Developer") {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Image("AppLogo")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 40, height: 40)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("H² Finance • Obsidian Royal Edition")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.white)
                                    Text("v3.0 • Multi-Platform Wealth & Family OS")
                                        .font(.caption)
                                        .foregroundStyle(store.activeAccent.highlight)
                                }
                            }

                            Text("Built with SwiftUI, Liquid Glass, SwiftData SQLite isolation, Apple Intelligence & Receipt Scanning, MapKit Spending Maps, Wallet Card tracking, and live cross-device sync across iPhone, iPad, Mac, Apple Watch & Apple TV.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Text("👑")
                                    .font(.title3)
                                    .frame(width: 36, height: 36)
                                    .background(store.activeAccent.primary.opacity(0.25))
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Developed by Hisham (@elhisham)")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.white)
                                    Text("iOS & Multi-Platform Apple Ecosystem Developer")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if let linkURL = URL(string: "https://linktr.ee/elhisham") {
                                Link(destination: linkURL) {
                                    HStack {
                                        Label("linktr.ee/elhisham", systemImage: "link.circle.fill")
                                            .font(.subheadline.bold())
                                        Spacer()
                                        Text("Open Linktree")
                                            .font(.caption.bold())
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption.bold())
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(H2Theme.accentGradient(accent: store.activeAccent))
                                    )
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - Export & Backup
                    Section("Export & Backup") {
                        if let csvURL = csvShareURL {
                            ShareLink(item: csvURL) {
                                Label("Share CSV Ledger (\(store.transactions.count) rows)", systemImage: "tablecells")
                            }
                        }

                        if let jsonURL = jsonShareURL {
                            ShareLink(item: jsonURL) {
                                Label("Share Full JSON Backup", systemImage: "externaldrive.badge.icloud")
                            }
                        }

                        Button {
                            showingImporter = true
                        } label: {
                            Label("Restore From JSON Backup", systemImage: "arrow.down.doc")
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    // MARK: - Monthly Cycle & Reset
                    Section("Monthly Cycle") {
                        Button {
                            store.resetAllBillsPaidStatus()
                            statusBanner = "All bills and debts marked unpaid for the new month."
                        } label: {
                            Label("Start New Billing Month", systemImage: "calendar.badge.plus")
                        }

                        if store.activeProfile?.isSeededWithBlueprint == true {
                            Button {
                                store.resetToExcelBlueprint()
                                statusBanner = "Excel blueprint restored."
                            } label: {
                                Label("Reload Excel Blueprint", systemImage: "arrow.counterclockwise")
                            }
                        } else {
                            Button {
                                store.resetToFresh()
                                statusBanner = "Starter account template restored."
                            } label: {
                                Label("Reset to Starter Template", systemImage: "arrow.counterclockwise")
                            }
                        }

                        Button(role: .destructive) {
                            showingClearAlert = true
                        } label: {
                            Label("Clear All Transactions", systemImage: "trash")
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
            }
            .navigationTitle("Command Center")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                if let p = store.activeProfile {
                    editableName = p.displayName
                    editableEmail = p.email
                    selectedCurrency = p.currency
                    selectedAccent = p.themeAccent
                    cycleStartDay = p.cycleStartDay
                }
                prepareExportFiles()
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                guard case .success(let urls) = result,
                      let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer {
                    if accessing { url.stopAccessingSecurityScopedResource() }
                }
                if let data = try? Data(contentsOf: url), store.importBackupJSON(from: data) {
                    statusBanner = "Backup restored successfully!"
                    prepareExportFiles()
                } else {
                    statusBanner = "Could not import backup JSON file."
                }
            }
            .alert("Clear All Transactions?", isPresented: $showingClearAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Delete All", role: .destructive) {
                    store.clearAllTransactions()
                    prepareExportFiles()
                }
            } message: {
                Text("This permanently clears your logged transactions while keeping your categories, bills, and savings goals.")
            }
            .sheet(isPresented: $showingTipsSheet) {
                H2TipsAndTricksSheet()
            }
        }
    }

    private func ecosystemRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func prepareExportFiles() {
        let tempDir = FileManager.default.temporaryDirectory
        let csvURL = tempDir.appendingPathComponent("H2Finance_Ledger.csv")
        let csvText = store.exportTransactionsCSV()
        try? csvText.write(to: csvURL, atomically: true, encoding: .utf8)
        csvShareURL = csvURL

        let jsonURL = tempDir.appendingPathComponent("H2Finance_Backup.json")
        if let jsonData = store.exportBackupJSON() {
            try? jsonData.write(to: jsonURL, options: .atomic)
            jsonShareURL = jsonURL
        }
    }
}
struct H2TipsAndTricksSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    private let tips: [(icon: String, color: Color, title: String, subtitle: String)] = [
        ("applelogo", Color(red: 0.753, green: 0.518, blue: 0.988), "Auto-Log Every Apple Pay Purchase", "In the iPhone Shortcuts app, create a Transaction Automation that opens budgetapp://add?amount=AMOUNT&title=MERCHANT&card=1234&autolocate=1. H² Finance opens pre-filled with GPS location and updates your card balance automatically."),
        ("lock.iphone", .purple, "Lock Screen, StandBy & Action Button", "Long-press your Lock Screen and add H² Finance Circular, Rectangular, or Inline widgets to monitor Safe-to-Spend, Next Due Bill, Category Limits, and Savings Goals without unlocking."),
        ("person.2.circle.fill", .pink, "Family Sharing, Kid Mode & Bill Splits", "Go to Plan & Family -> Family & Splits to add a partner, roommate, or kid profile with a PIN and monthly allowance cap. Split dinner or utility bills and mark e-Transfers settled in one tap."),
        ("map.fill", .teal, "GPS Spending Map & No-Spend Streak", "Open Ledger & Map to see geotagged pins for every purchase. Switch to Calendar to view bill due dots and build your emerald No-Spend Day streak."),
        ("laptopcomputer.and.iphone", .indigo, "Sync Across iPhone, iPad, Mac, Watch & Apple TV", "Enable Local Wi-Fi Sync in Settings or keep iCloud enabled. Logging a $5 coffee on Apple Watch updates your iPhone widgets, Mac sidebar, and Apple TV Living Room Wealth Board."),
        ("wand.and.stars", .orange, "H² AI Coach & Camera Receipt Scanner", "Inside Add Transaction (+), type plain English like 'Spent $18.40 at Chipotle' or scan a paper receipt with Camera/Photo Library to auto-fill merchant, category, and total.")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("WELCOME TO H² FINANCE")
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundStyle(store.activeAccent.highlight)
                                .kerning(1.2)
                            Text("Tips & Tricks for New Users")
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .foregroundStyle(.white)
                            Text("Get the most out of every feature built into your Obsidian Royal wealth workspace.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

                        ForEach(tips, id: \.title) { tip in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: tip.icon)
                                    .font(.title3.bold())
                                    .foregroundStyle(tip.color)
                                    .frame(width: 42, height: 42)
                                    .background(tip.color.opacity(0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(tip.title)
                                        .font(.system(.headline, design: .rounded, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text(tip.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Tips & Tricks")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

