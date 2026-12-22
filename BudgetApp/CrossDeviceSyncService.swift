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
    @Published var syncStatusText: String = "SQLite • iCloud KVS"
    @Published var connectedPeers: [String] = []
    @Published var isP2PSyncActive: Bool = false
    @Published var isWatchPaired: Bool = false

    private let icloudKey = "h2_icloud_sync_packet_v1"
    private let appGroupPacketKey = "h2_shared_sync_packet_v1"
    private let bonjourType = "_h2finance-sync._tcp"

    var onReceiveRemotePacket: ((H2CrossDeviceSyncPacket) -> Void)?

    private var listener: NWListener?
    private var browser: NWBrowser?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var peerNames: [ObjectIdentifier: String] = [:]
    private var lastOutgoingPayload: Data?

    override init() {
        super.init()
        setupICloudObserver()
        setupWatchConnectivity()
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

    func broadcastPacket(_ packet: H2CrossDeviceSyncPacket) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let rawData = try? encoder.encode(packet) else { return }

        // 1. App Group UserDefaults (Widgets, Extensions, Local Host)
        let shared = UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard
        shared.set(rawData, forKey: appGroupPacketKey)

        // 2. Compressed payload for iCloud KVS, WatchConnectivity & Network peers
        let compressed = (try? (rawData as NSData).compressed(using: .lzfse) as Data) ?? rawData
        lastOutgoingPayload = compressed

        if compressed.count < 900_000 {
            NSUbiquitousKeyValueStore.default.set(compressed, forKey: icloudKey)
            NSUbiquitousKeyValueStore.default.synchronize()
        }

        // 3. WatchConnectivity
        #if canImport(WatchConnectivity) && (os(iOS) || os(watchOS))
        if WCSession.isSupported() {
            let session = WCSession.default
            if session.activationState == .activated {
                try? session.updateApplicationContext(["syncPacket": compressed])
                if session.isReachable {
                    session.sendMessageData(compressed, replyHandler: nil, errorHandler: nil)
                }
            }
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
        NSUbiquitousKeyValueStore.default.synchronize()
        if let cloudData = NSUbiquitousKeyValueStore.default.data(forKey: icloudKey),
           let packet = decodePossiblyCompressedPacket(cloudData) {
            return packet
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

    private func updateStatusSummary() {
        var channels: [String] = ["SQLite", "iCloud KVS"]
        if isWatchPaired { channels.append("Watch") }
        if !connectedPeers.isEmpty { channels.append("\(connectedPeers.count) Device(s)") }
        else if isP2PSyncActive { channels.append("Wi-Fi Discovery") }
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
        if let data = NSUbiquitousKeyValueStore.default.data(forKey: icloudKey),
           let packet = decodePossiblyCompressedPacket(data) {
            Task { @MainActor in
                self.lastSyncDate = Date()
                self.onReceiveRemotePacket?(packet)
            }
        }
    }

    // MARK: - Local Network Bonjour Sync (Network Framework)

    func toggleP2PSync(_ enabled: Bool, currentPacket: H2CrossDeviceSyncPacket? = nil) {
        if enabled {
            startNetworkSync()
            isP2PSyncActive = true
            if let currentPacket {
                broadcastPacket(currentPacket)
            }
        } else {
            stopNetworkSync()
            isP2PSyncActive = false
        }
        updateStatusSummary()
    }

    private func startNetworkSync() {
        guard listener == nil else { return }
        let params = NWParameters.tcp
        params.includePeerToPeer = true

        if let newListener = try? NWListener(using: params) {
            let serviceName = String(Self.currentDeviceName.prefix(40))
            newListener.service = NWListener.Service(name: serviceName, type: bonjourType)
            newListener.newConnectionHandler = { [weak self] conn in
                let service = self
                Task { @MainActor in
                    service?.registerConnection(conn, peerLabel: "Nearby Apple Device")
                }
            }
            newListener.start(queue: .main)
            self.listener = newListener
        }

        let browseDesc = NWBrowser.Descriptor.bonjour(type: bonjourType, domain: nil)
        let newBrowser = NWBrowser(for: browseDesc, using: params)
        newBrowser.browseResultsChangedHandler = { [weak self] results, _ in
            let service = self
            Task { @MainActor in
                guard let service else { return }
                let myName = String(Self.currentDeviceName.prefix(40))
                for result in results {
                    if case let .service(name: name, type: _, domain: _, interface: _) = result.endpoint,
                       name != myName,
                       !service.peerNames.values.contains(name) {
                        let conn = NWConnection(to: result.endpoint, using: params)
                        service.registerConnection(conn, peerLabel: name)
                    }
                }
            }
        }
        newBrowser.start(queue: .main)
        self.browser = newBrowser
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
        #else
        let paired = true
        #endif
        Task { @MainActor in
            self.isWatchPaired = paired
            self.updateStatusSummary()
        }
    }

    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
    #endif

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
