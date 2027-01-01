import Foundation
import Combine
import Network
#if canImport(UIKit)
import UIKit
#endif
#if canImport(WatchConnectivity) && (os(iOS) || os(watchOS))
import WatchConnectivity
#endif

@MainActor
final class CrossDeviceSyncService: NSObject, ObservableObject {
    static let shared = CrossDeviceSyncService()

    @Published var lastSyncDate: Date?
    @Published var syncStatusText: String = "Local SQLite • App Group Widgets"
    @Published var connectedPeers: [String] = []
    @Published var isP2PSyncActive: Bool = false
    @Published var isWatchPaired: Bool = false
    @Published var isWatchAppInstalled: Bool = false

    private let icloudKey = "h2_icloud_sync_packet_v1"
    private let icloudBudStyleKey = BudgetSharedConstants.budCoinStyleKey
    private let icloudBuddyOutfitKey = BudgetSharedConstants.buddyOutfitKey
    private let appGroupPacketKey = "h2_shared_sync_packet_v1"
    private let bonjourType = "_h2finance-sync._tcp"
    // iCloud KVS becomes a live channel as soon as the target carries the
    // `com.apple.developer.ubiquity-kvstore-identifier` entitlement; without it the calls are harmless no-ops.
    private let isICloudKVSEnabled = true
    // WatchConnectivity reaches BudgetWatch once the watch target declares this app as its companion.
    private let isWatchConnectivityEnabled = true

    /// Only the seeded owner vaults (h2 Personal, h2e Family, h2b Business) ever travel between devices,
    /// so stale automated-test or demo profiles can never be resurrected from another device.
    static let syncableOwnerUsernames: Set<String> = ["h2", "h2e", "h2b"]

    static func isSyncableOwner(_ username: String) -> Bool {
        syncableOwnerUsernames.contains(username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    /// Companion devices (Watch / TV) carry a reduced ledger schema, so their packets are merged
    /// field-by-field instead of replacing the iPhone's full bundle.
    static func isCompanionSource(_ deviceName: String) -> Bool {
        deviceName == "Apple Watch" || deviceName == "Apple TV"
    }

    var onReceiveRemotePacket: ((H2CrossDeviceSyncPacket) -> Void)?

    /// Keys shared with the Watch app for queued (transferUserInfo) expense delivery.
    nonisolated static let watchTransactionKey = "watchTransaction"
    nonisolated static let watchAccountIdKey = "accountId"
    nonisolated static let watchSnapshotRequestKey = "requestSnapshot"
    nonisolated static let watchEraseKey = "erase"

    /// Expenses logged on the Watch. Buffered until the store is ready so a queued delivery is never dropped.
    var onReceiveCompanionTransactions: (([AppTransaction], UUID) -> Void)? {
        didSet { flushPendingCompanionTransactions() }
    }
    private var pendingCompanionTransactions: [(transactions: [AppTransaction], accountId: UUID)] = []

    /// Asked to rebuild and send a fresh snapshot (e.g. the Watch app was just installed or has no data).
    var onWatchNeedsSnapshot: (() -> Void)?

    private var listener: NWListener?
    private var browser: NWBrowser?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var peerNames: [ObjectIdentifier: String] = [:]
    private var lastOutgoingPayload: Data?
    private var lastWatchPayload: Data?

    override init() {
        super.init()
        if isICloudKVSEnabled {
            setupICloudObserver()
        }
        if isWatchConnectivityEnabled {
            setupWatchConnectivity()
        }
        updateStatusSummary()
    }

    static var currentDeviceName: String {
        #if os(macOS)
        return Host.current().localizedName ?? "Mac"
        #elseif os(tvOS)
        return "Apple TV"
        #elseif os(watchOS)
        return "Apple Watch"
        #elseif canImport(UIKit)
        return UIDevice.current.name
        #else
        return "Apple Device"
        #endif
    }

    // MARK: - Broadcast Outgoing Packet

    /// - Parameters:
    ///   - iCloudPacket: What other devices get. Profiles that sync with BUDget Cloud are left out.
    ///   - watchPacket: What the paired Watch gets, without passwords or PINs.
    func broadcastPacket(_ packet: H2CrossDeviceSyncPacket, iCloudPacket: H2CrossDeviceSyncPacket, watchPacket: H2CrossDeviceSyncPacket) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let rawData = try? encoder.encode(packet) else { return }

        // 1. App Group UserDefaults (Widgets, Extensions, Local Host)
        let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        shared.set(rawData, forKey: appGroupPacketKey)

        // 2. Compressed payload for iCloud KVS, WatchConnectivity & Network peers
        let compressed = (try? (rawData as NSData).compressed(using: .lzfse) as Data) ?? rawData
        lastOutgoingPayload = compressed

        if isICloudKVSEnabled {
            if let style = packet.budCoinStyleRaw, !style.isEmpty {
                NSUbiquitousKeyValueStore.default.set(style, forKey: icloudBudStyleKey)
            }
            if let outfit = packet.activeAppIconRaw, !outfit.isEmpty {
                NSUbiquitousKeyValueStore.default.set(outfit, forKey: icloudBuddyOutfitKey)
            }
            if let studioData = UserDefaults(suiteName: BudgetSharedConstants.appGroupID)?.data(forKey: BudgetSharedConstants.widgetStudioConfigKey) {
                NSUbiquitousKeyValueStore.default.set(studioData, forKey: BudgetSharedConstants.widgetStudioConfigKey)
            }
        }
        if isICloudKVSEnabled, let raw = try? encoder.encode(iCloudPacket),
           case let shared = (try? (raw as NSData).compressed(using: .lzfse) as Data) ?? raw, shared.count < 900_000 {
            NSUbiquitousKeyValueStore.default.set(shared, forKey: icloudKey)
            NSUbiquitousKeyValueStore.default.synchronize()
        } else if isICloudKVSEnabled {
            NSUbiquitousKeyValueStore.default.synchronize()
        }

        // 3. WatchConnectivity
        #if canImport(WatchConnectivity) && (os(iOS) || os(watchOS))
        if isWatchConnectivityEnabled, WCSession.isSupported(), let raw = try? encoder.encode(watchPacket) {
            let forWatch = (try? (raw as NSData).compressed(using: .lzfse) as Data) ?? raw
            lastWatchPayload = forWatch
            sendSnapshotToWatch(forWatch, session: WCSession.default)
        }
        #endif

        // 4. Network Framework Bonjour Sync (iPhone <-> iPad <-> Mac <-> Apple TV)
        for conn in connections.values where conn.state == .ready {
            sendFramedData(compressed, over: conn)
        }

        lastSyncDate = Date()
        updateStatusSummary()
    }

    func pullLatestPacketFromCloudOrGroup() -> H2CrossDeviceSyncPacket? {
        if isICloudKVSEnabled {
            NSUbiquitousKeyValueStore.default.synchronize()
            if let cloudData = NSUbiquitousKeyValueStore.default.data(forKey: icloudKey),
               let packet = decodePossiblyCompressedPacket(cloudData) {
                return packet
            }
        }
        let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        if let localData = shared.data(forKey: appGroupPacketKey),
           let packet = decodePossiblyCompressedPacket(localData) {
            return packet
        }
        return nil
    }

    private func decodePossiblyCompressedPacket(_ data: Data) -> H2CrossDeviceSyncPacket? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let direct = try? decoder.decode(H2CrossDeviceSyncPacket.self, from: data) {
            return direct
        }
        if let decompressed = try? (data as NSData).decompressed(using: .lzfse) as Data,
           let packet = try? decoder.decode(H2CrossDeviceSyncPacket.self, from: decompressed) {
            return packet
        }
        return nil
    }

    func clearSyncPacket() {
        lastOutgoingPayload = nil
        lastWatchPayload = nil
        lastSyncDate = nil
        #if os(iOS) && canImport(WatchConnectivity)
        // The last account is gone, so the Watch forgets its copy too.
        if WCSession.isSupported(), WCSession.default.activationState == .activated {
            try? WCSession.default.updateApplicationContext([Self.watchEraseKey: Date().timeIntervalSince1970])
        }
        #endif
        let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        shared.removeObject(forKey: appGroupPacketKey)
        if isICloudKVSEnabled {
            NSUbiquitousKeyValueStore.default.removeObject(forKey: icloudKey)
            NSUbiquitousKeyValueStore.default.synchronize()
        }
        updateStatusSummary()
    }

    private func updateStatusSummary() {
        var channels = ["SQLite", "App Group"]
        if isICloudKVSEnabled { channels.append("iCloud") }
        #if canImport(WatchConnectivity) && (os(iOS) || os(watchOS))
        if isWatchConnectivityEnabled && isWatchPaired {
            channels.append(isWatchAppInstalled ? "Apple Watch" : "Apple Watch (install BUDget in the Watch app)")
        }
        #endif
        syncStatusText = channels.joined(separator: " • ")
    }

    // MARK: - iCloud KVS Observer

    private func setupICloudObserver() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleICloudChange(_:)),
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default
        )
        NSUbiquitousKeyValueStore.default.synchronize()
    }

    @objc private func handleICloudChange(_ notification: Notification) {
        if let style = NSUbiquitousKeyValueStore.default.string(forKey: icloudBudStyleKey), !style.isEmpty {
            UserDefaults.standard.set(style, forKey: BudgetSharedConstants.budCoinStyleKey)
            BudgetSharedBridge.setBudCoinStyle(style)
        }
        if let outfit = NSUbiquitousKeyValueStore.default.string(forKey: icloudBuddyOutfitKey), !outfit.isEmpty {
            BudgetSharedBridge.setBuddyOutfitRaw(outfit)
            UserDefaults.standard.set(outfit, forKey: "appIcon")
        }
        if let studioData = NSUbiquitousKeyValueStore.default.data(forKey: BudgetSharedConstants.widgetStudioConfigKey),
           let decodedStudio = try? JSONDecoder().decode(WidgetStudioConfig.self, from: studioData) {
            let localStudio = WidgetStudioConfig.load()
            if decodedStudio.updatedAt >= localStudio.updatedAt {
                WidgetStudioConfig.save(decodedStudio)
            }
        }
        if let data = NSUbiquitousKeyValueStore.default.data(forKey: icloudKey),
           let packet = decodePossiblyCompressedPacket(data) {
            Task { @MainActor in
                self.lastSyncDate = Date()
                self.onReceiveRemotePacket?(packet)
            }
        }
    }

    // MARK: - Local Network Bonjour Sync (Disabled until secure pairing exists)

    func toggleP2PSync(_ enabled: Bool, currentPacket: H2CrossDeviceSyncPacket? = nil) {
        stopNetworkSync()
        isP2PSyncActive = false
        updateStatusSummary()
    }

    private func startNetworkSync() {
        stopNetworkSync()
        isP2PSyncActive = false
    }

    private func stopNetworkSync() {
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
        for conn in connections.values {
            conn.cancel()
        }
        connections.removeAll()
        peerNames.removeAll()
        connectedPeers = []
    }

    private func registerConnection(_ conn: NWConnection, peerLabel: String) {
        let key = ObjectIdentifier(conn)
        connections[key] = conn
        peerNames[key] = peerLabel

        conn.stateUpdateHandler = { [weak self] state in
            let service = self
            Task { @MainActor in
                guard let service else { return }
                switch state {
                case .ready:
                    service.connectedPeers = Array(Set(service.peerNames.values)).sorted()
                    service.updateStatusSummary()
                    service.receiveFramedData(from: conn)
                    if let payload = service.lastOutgoingPayload {
                        service.sendFramedData(payload, over: conn)
                    }
                case .failed, .cancelled:
                    service.connections.removeValue(forKey: key)
                    service.peerNames.removeValue(forKey: key)
                    service.connectedPeers = Array(Set(service.peerNames.values)).sorted()
                    service.updateStatusSummary()
                default:
                    break
                }
            }
        }
        conn.start(queue: .main)
    }

    private func sendFramedData(_ data: Data, over conn: NWConnection) {
        var length = UInt32(data.count).bigEndian
        var frame = Data(bytes: &length, count: 4)
        frame.append(data)
        conn.send(content: frame, completion: .contentProcessed { _ in })
    }

    private func receiveFramedData(from conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] headerData, _, isComplete, error in
            guard let self, let headerData, headerData.count == 4, error == nil else {
                if isComplete || error != nil {
                    Task { @MainActor in conn.cancel() }
                }
                return
            }
            let length = headerData.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
            guard length > 0 && length < 5_000_000 else { return }

            conn.receive(minimumIncompleteLength: Int(length), maximumLength: Int(length)) { [weak self] bodyData, _, _, bodyError in
                guard let self else { return }
                if let bodyData, bodyError == nil {
                    Task { @MainActor in
                        if let packet = self.decodePossiblyCompressedPacket(bodyData) {
                            self.lastSyncDate = Date()
                            self.onReceiveRemotePacket?(packet)
                        }
                        self.receiveFramedData(from: conn)
                    }
                }
            }
        }
    }

    // MARK: - WatchConnectivity

    private func flushPendingCompanionTransactions() {
        guard let handler = onReceiveCompanionTransactions, !pendingCompanionTransactions.isEmpty else { return }
        let queued = pendingCompanionTransactions
        pendingCompanionTransactions.removeAll()
        for item in queued {
            handler(item.transactions, item.accountId)
        }
    }

    fileprivate func receiveCompanionTransactions(_ transactions: [AppTransaction], accountId: UUID) {
        lastSyncDate = Date()
        if let handler = onReceiveCompanionTransactions {
            handler(transactions, accountId)
        } else {
            pendingCompanionTransactions.append((transactions, accountId))
        }
    }

    #if canImport(WatchConnectivity) && (os(iOS) || os(watchOS))
    /// Sends the latest snapshot to the Watch. Application context keeps only the newest copy; if it's
    /// too large for a context, the snapshot goes as a file transfer instead.
    fileprivate func sendSnapshotToWatch(_ compressed: Data, session: WCSession) {
        guard session.activationState == .activated else { return }
        #if os(iOS)
        guard session.isPaired, session.isWatchAppInstalled else { return }
        #endif
        do {
            try session.updateApplicationContext(["syncPacket": compressed])
            #if os(iOS)
            // The context can take a while to arrive, so an open Watch app also gets it right away.
            if session.isReachable, compressed.count < 60_000 {
                session.sendMessageData(compressed, replyHandler: nil, errorHandler: nil)
            }
            #endif
        } catch {
            // Only the newest snapshot matters, so drop any older file still waiting to go.
            session.outstandingFileTransfers.forEach { $0.cancel() }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("watch-sync-\(UUID().uuidString).h2sync")
            if (try? compressed.write(to: url, options: .atomic)) != nil {
                session.transferFile(url, metadata: ["kind": "syncPacket"])
            }
        }
    }

    fileprivate func watchSessionBecameAvailable(_ session: WCSession) {
        if let payload = lastWatchPayload {
            sendSnapshotToWatch(payload, session: session)
        } else {
            onWatchNeedsSnapshot?()
        }
    }
    #endif

    private func setupWatchConnectivity() {
        #if canImport(WatchConnectivity) && (os(iOS) || os(watchOS))
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        #endif
    }
}

#if canImport(WatchConnectivity) && (os(iOS) || os(watchOS))
extension CrossDeviceSyncService: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        #if os(iOS)
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        #else
        let paired = true
        let installed = true
        #endif
        Task { @MainActor in
            self.isWatchPaired = paired
            self.isWatchAppInstalled = installed
            self.updateStatusSummary()
            // Hand the freshest owner snapshot to the Watch as soon as the session is live.
            if activationState == .activated {
                self.watchSessionBecameAvailable(session)
            }
        }
    }

    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    /// Fires when the Watch app is installed (or the paired watch changes) — send it data right away.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        Task { @MainActor in
            self.isWatchPaired = paired
            self.isWatchAppInstalled = installed
            self.updateStatusSummary()
            if installed {
                self.watchSessionBecameAvailable(session)
            }
        }
    }
    #endif

    /// Queued, guaranteed delivery of an expense logged on the Watch.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let data = userInfo[CrossDeviceSyncService.watchTransactionKey] as? Data,
              let rawAccountId = userInfo[CrossDeviceSyncService.watchAccountIdKey] as? String,
              let accountId = UUID(uuidString: rawAccountId) else { return }
        Task { @MainActor in
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            guard let transaction = try? decoder.decode(AppTransaction.self, from: data) else { return }
            self.receiveCompanionTransactions([transaction], accountId: accountId)
        }
    }

    /// The Watch asks for a snapshot when it has no data yet.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard message[CrossDeviceSyncService.watchSnapshotRequestKey] as? Bool == true else { return }
        Task { @MainActor in
            // A repeat of the last snapshot isn't delivered again, so build a new one when the store is ready.
            if let rebuild = self.onWatchNeedsSnapshot { rebuild() } else { self.watchSessionBecameAvailable(session) }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext["syncPacket"] as? Data else { return }
        Task { @MainActor in
            if let packet = self.decodePossiblyCompressedPacket(data) {
                self.lastSyncDate = Date()
                self.onReceiveRemotePacket?(packet)
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        Task { @MainActor in
            if let packet = self.decodePossiblyCompressedPacket(messageData) {
                self.lastSyncDate = Date()
                self.onReceiveRemotePacket?(packet)
            }
        }
    }
}
#endif
