#if canImport(FirebaseFirestore)
import SwiftUI

/// Shows whether the current profile is in sync, and asks before sending a very large deletion.
struct CloudSyncStatusView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject var session: CloudSyncSession
    @State private var isConfirming = false

    var body: some View {
        Section {
            status
            if session.notSent > 0 {
                LabeledContent(store.l("Can't sync until fixed (check the name and amount)"), value: "\(session.notSent)")
            }
            if session.transfers > 0 {
                LabeledContent(store.l("Transfers from other apps (only in card balances here)"), value: "\(session.transfers)")
            }
            if session.wasRefused {
                Text(store.l("The cloud didn't accept a change, so it may have been undone here. Check your latest edits."))
                    .foregroundStyle(H2Theme.notice)
            }
        } header: {
            Text(store.l("Sync"))
        } footer: {
            Text(store.l("Changes sync with the BUDget web and Android apps while this app is open. If two devices change the same thing, the last one to reach the cloud is kept."))
        }
        .listRowBackground(H2Theme.obsidianSurface)

        CloudDeviceOnlySection()
    }

    @ViewBuilder
    private var status: some View {
        switch session.status {
        case .connecting:
            LabeledContent(store.l("Connecting…")) { ProgressView() }
        case .upToDate:
            Label(store.l("Up to date"), systemImage: "checkmark.icloud.fill").foregroundStyle(.green)
        case .waiting:
            Label(store.l("Changes waiting to sync"), systemImage: "arrow.triangle.2.circlepath.icloud").foregroundStyle(H2Theme.notice)
        case .offline:
            Label(store.l("Offline. Changes will sync when you're back online."), systemImage: "icloud.slash").foregroundStyle(.secondary)
        case .stopped(let reason):
            Label(store.l(reason.message), systemImage: "exclamationmark.icloud.fill").foregroundStyle(H2Theme.notice)
        case .confirmDeletions(let count):
            Label(store.l("Sync is paused because a lot was deleted on this device."), systemImage: "exclamationmark.icloud.fill")
                .foregroundStyle(H2Theme.notice)
            LabeledContent(store.l("Deleted items"), value: "\(count)")
            Button(store.l("Bring them back")) { session.resolveDeletions(.undo) }
            Button(store.l("Delete them everywhere"), role: .destructive) { isConfirming = true }
                .alert(store.l("Delete them everywhere?"), isPresented: $isConfirming) {
                    Button(store.l("Delete"), role: .destructive) { session.resolveDeletions(.send) }
                    Button(store.l("Cancel"), role: .cancel) {}
                } message: {
                    Text(store.l("They'll be removed from your other devices too."))
                }
        }
    }
}

struct CloudDeviceOnlySection: View {
    @EnvironmentObject private var store: AppDataStore

    var body: some View {
        Section {
            ForEach(["Family and business data", "Investment accounts and gold", "Bank connections", "Card and ID vault", "Receipt photos and places you spent", "Faith and health", "Passwords and PINs"], id: \.self) {
                Label(store.l($0), systemImage: "iphone")
            }
        } header: {
            Text(store.l("On this device only"))
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }
}
#endif
