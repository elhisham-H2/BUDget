import Foundation
import Security
import SwiftUI

// MARK: - Password rules

nonisolated enum PasswordRule: String, CaseIterable, Identifiable, Sendable {
    case length, uppercase, lowercase, number, special, notPersonal

    static let minimumLength = 10

    var id: String { rawValue }

    /// Localization key.
    var title: String {
        switch self {
        case .length: return "At least 10 characters"
        case .uppercase: return "One uppercase letter"
        case .lowercase: return "One lowercase letter"
        case .number: return "One number"
        case .special: return "One special character (!@#…)"
        case .notPersonal: return "No name, username, email, phone or birthday"
        }
    }

    func isMet(by password: String, personal: PersonalInfo) -> Bool {
        switch self {
        case .length: return password.count >= Self.minimumLength
        case .uppercase: return password.contains(where: \.isUppercase)
        case .lowercase: return password.contains(where: \.isLowercase)
        case .number: return password.contains(where: \.isNumber)
        case .special: return password.contains { !$0.isLetter && !$0.isNumber && !$0.isWhitespace }
        case .notPersonal: return !password.isEmpty && !personal.appears(in: password)
        }
    }

    static func unmet(by password: String, personal: PersonalInfo) -> [PasswordRule] {
        allCases.filter { !$0.isMet(by: password, personal: personal) }
    }
}

/// Details a password must not contain.
nonisolated struct PersonalInfo: Equatable, Sendable {
    var name = ""
    var username = ""
    var email = ""
    var phone = ""
    var birthDate: Date?

    func appears(in password: String) -> Bool {
        let lower = password.lowercased()
        let words = [name, username, email.split(separator: "@").first.map(String.init) ?? ""]
            .flatMap { $0.lowercased().split { !$0.isLetter && !$0.isNumber } }
            .filter { $0.count >= 3 }
        if words.contains(where: { lower.contains($0) }) { return true }

        // Compare digits only, so "1999-04-12" and "19990412" are the same.
        let digits = password.filter(\.isNumber)
        let phoneDigits = phone.filter(\.isNumber)
        if phoneDigits.count >= 7, digits.contains(phoneDigits.suffix(7)) { return true }
        if let birthDate {
            let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: birthDate)
            if let year = parts.year, let month = parts.month, let day = parts.day {
                let y = String(year), m = String(format: "%02d", month), d = String(format: "%02d", day)
                if [y, m + d + y.suffix(2), d + m + y.suffix(2)].contains(where: { digits.contains($0) }) { return true }
            }
        }
        return false
    }
}

struct PasswordRulesView: View {
    @EnvironmentObject var store: AppDataStore
    let password: String
    let personal: PersonalInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(PasswordRule.allCases) { rule in
                let isMet = rule.isMet(by: password, personal: personal)
                Label(store.l(rule.title), systemImage: isMet ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(isMet ? Color.green : Color.secondary)
                    .accessibilityValue(store.l(isMet ? "Done" : "Not yet"))
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Private contact details

/// Phone & birthday. Kept only in this iPhone's Keychain: never synced, backed up, exported or sent anywhere.
nonisolated struct ContactDetails: Codable, Equatable, Sendable {
    var phone = ""
    var birthDate: Date?

    var isEmpty: Bool { phone.isEmpty && birthDate == nil }

    private static func account(_ profileID: UUID) -> String { "contact-\(profileID.uuidString)" }

    static func load(for profileID: UUID) -> ContactDetails {
        PrivateKeychain.read(account(profileID)).flatMap { try? JSONDecoder().decode(ContactDetails.self, from: $0) } ?? ContactDetails()
    }

    func save(for profileID: UUID) {
        if isEmpty {
            PrivateKeychain.delete(Self.account(profileID))
        } else if let data = try? JSONEncoder().encode(self) {
            PrivateKeychain.write(data, Self.account(profileID))
        }
    }

    static func remove(for profileID: UUID) { PrivateKeychain.delete(account(profileID)) }
}

nonisolated enum PrivateKeychain {
    private static let service = "ca.sheridancollege.BudgetApp.private"

    private static func baseQuery(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func read(_ account: String) -> Data? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess ? result as? Data : nil
    }

    @discardableResult
    static func write(_ data: Data, _ account: String) -> Bool {
        delete(account)
        var item = baseQuery(account)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ account: String) {
        SecItemDelete(baseQuery(account) as CFDictionary)
    }
}

// MARK: - Store

extension AppDataStore {
    func personalInfo(for profile: UserAccountProfile) -> PersonalInfo {
        let contact = ContactDetails.load(for: profile.id)
        return PersonalInfo(name: profile.displayName, username: profile.username, email: profile.email, phone: contact.phone, birthDate: contact.birthDate)
    }

    // MARK: Usernames

    /// Usernames are compared without capitals or outer spaces, & no two accounts can share one.
    func isUsernameAvailable(_ username: String) -> Bool {
        let clean = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return !clean.isEmpty && !Self.isReservedOwnerUsername(clean) && !profiles.contains { $0.username.lowercased() == clean }
    }

    /// The name itself when it's free, otherwise the name with the first free number after it.
    func uniqueUsername(from username: String) -> String {
        guard profiles.contains(where: { $0.username.lowercased() == username }) else { return username }
        var number = 2
        while profiles.contains(where: { $0.username.lowercased() == "\(username)\(number)" }) { number += 1 }
        return "\(username)\(number)"
    }

    // MARK: Connected accounts

    /// Accounts one person has proved are theirs. They can switch between them without signing in again.
    /// Each keeps its own username, password & budget.
    var linkedAccounts: [UserAccountProfile] {
        guard let activeProfile else { return [] }
        let group = accountGroups[activeProfile.id.uuidString]
        let order = WorkspaceMode.allCases
        return profiles
            .filter { $0.id == activeProfile.id || (group != nil && accountGroups[$0.id.uuidString] == group) }
            .sorted { (order.firstIndex(of: $0.workspaceMode) ?? 0) < (order.firstIndex(of: $1.workspaceMode) ?? 0) }
    }

    /// Kid & employee accounts can't be connected, or they could switch into the account that supervises them.
    static func canConnect(_ profile: UserAccountProfile) -> Bool {
        profile.role != .kid && profile.role != .employee
    }

    var connectableAccounts: [UserAccountProfile] {
        guard let activeProfile, Self.canConnect(activeProfile) else { return [] }
        let linked = Set(linkedAccounts.map(\.id))
        return profiles.filter { !linked.contains($0.id) && Self.canConnect($0) }
    }

    /// Call only after the person proved the other account is theirs.
    func connectAccounts(_ first: UUID, _ second: UUID) {
        guard first != second, let a = profiles.first(where: { $0.id == first }), let b = profiles.first(where: { $0.id == second }),
              Self.canConnect(a), Self.canConnect(b) else { return }
        var groups = accountGroups
        let kept = groups[first.uuidString] ?? UUID().uuidString
        if let old = groups[second.uuidString] {
            for (id, group) in groups where group == old { groups[id] = kept }
        }
        groups[first.uuidString] = kept
        groups[second.uuidString] = kept
        accountGroups = groups
        broadcastCrossDeviceSync()
    }

    func disconnectAccount(_ id: UUID) {
        var groups = accountGroups
        guard let group = groups.removeValue(forKey: id.uuidString) else { return }
        let left = groups.filter { $0.value == group }.keys
        if left.count == 1 { left.forEach { groups[$0] = nil } }
        accountGroups = groups
        broadcastCrossDeviceSync()
    }

    func switchToLinkedAccount(_ id: UUID) {
        guard isSignedIn, id != activeProfileId, let target = linkedAccounts.first(where: { $0.id == id }) else { return }
        quickSignIn(profile: target)
    }
}

// MARK: - Connected accounts screen

struct ConnectedAccountsView: View {
    @EnvironmentObject var store: AppDataStore
    @StateObject private var gate = IdentityGate()
    @State private var connecting: UserAccountProfile?
    @State private var password = ""
    @State private var problem: String?

    var body: some View {
        Form {
            Section(store.l("Connected")) {
                ForEach(store.linkedAccounts) { account in
                    row(account)
                        .swipeActions {
                            if account.id != store.activeProfileId {
                                Button(store.l("Disconnect"), role: .destructive) { disconnect(account) }
                            }
                        }
                        .contextMenu {
                            if account.id != store.activeProfileId {
                                Button(store.l("Disconnect"), role: .destructive) { disconnect(account) }
                            }
                        }
                }
            }
            .listRowBackground(H2Theme.obsidianSurface)

            Section {
                if store.connectableAccounts.isEmpty {
                    Text(store.l("There are no other accounts on this device to connect."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(store.connectableAccounts) { account in
                    Button { connect(account) } label: {
                        HStack {
                            row(account)
                            Spacer()
                            Text(store.l("Connect")).font(.subheadline.bold()).foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }
                }
            } header: {
                Text(store.l("Other Accounts"))
            } footer: {
                Text(store.l("Enter the other account's password once to connect it. You can then switch without signing in. Each account keeps its own username, password and budget."))
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
        .h2HideScrollBackground()
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .navigationTitle(store.l("Connected Accounts"))
        .h2InlineNavigationTitle()
        .identityGate(gate)
        .alert(store.l("Enter this account's password"), isPresented: Binding(get: { connecting != nil }, set: { if !$0 { connecting = nil } })) {
            SecureField(store.l("Account password"), text: $password)
            Button(store.l("Connect")) { confirm() }
            Button(store.l("Cancel"), role: .cancel) { password = "" }
        } message: {
            Text(connecting.map { "@\($0.username)" } ?? "")
        }
        .alert(store.l("Not Connected"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(store.l("OK"), role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func row(_ account: UserAccountProfile) -> some View {
        HStack(spacing: 10) {
            Text(account.avatarEmoji).font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text("@\(account.username)").fontWeight(.semibold).foregroundStyle(H2Theme.primaryText)
                Text(store.l(account.workspaceMode.rawValue)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func connect(_ account: UserAccountProfile) {
        password = ""
        if account.passwordHash.isEmpty {
            // Nothing to type for this account, so check the owner of the device instead.
            gate.run(store.l("Connect this account"), store: store) { link(account) }
        } else {
            connecting = account
        }
    }

    private func confirm() {
        guard let account = connecting else { return }
        let entered = password
        password = ""
        switch store.confirmPassword(entered, for: account) {
        case .success: link(account)
        case .failure(let error): problem = error.localizedDescription
        }
    }

    private func link(_ account: UserAccountProfile) {
        if let active = store.activeProfileId { store.connectAccounts(active, account.id) }
    }

    private func disconnect(_ account: UserAccountProfile) {
        gate.run(store.l("Disconnect this account"), store: store) { store.disconnectAccount(account.id) }
    }
}

// MARK: - Change password

struct ChangePasswordView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State private var current = ""
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var error: String?
    @State private var isDone = false
    @State private var forgot: ForgotPasswordTarget?

    private var hasPassword: Bool { store.activeProfile?.passwordHash.isEmpty == false }
    private var personal: PersonalInfo { store.activeProfile.map(store.personalInfo(for:)) ?? PersonalInfo() }

    var body: some View {
        Form {
            if hasPassword && !isDone {
                Section {
                    SecureField(store.l("Current password"), text: $current)
                        .textContentType(.password)
                    Button(store.l("Forgot password?")) {
                        forgot = store.activeProfile.map { ForgotPasswordTarget(username: $0.username) }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            Section {
                if isDone {
                    Label(store.l("Your password was changed."), systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    SecureField(store.l("New password"), text: $newPassword)
                        .textContentType(.newPassword)
                    SecureField(store.l("Confirm new password"), text: $confirm)
                        .textContentType(.newPassword)
                    PasswordRulesView(password: newPassword, personal: personal)
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.red)
                    }
                    Button(store.l("Save")) { save() }
                        .fontWeight(.bold)
                        .disabled((hasPassword && current.isEmpty) || !PasswordRule.unmet(by: newPassword, personal: personal).isEmpty || confirm.isEmpty)
                }
            } footer: {
                Text(store.l("Only a scrambled, one-way copy is stored on this device. Nobody can read your password, not even BUDget."))
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
        .h2HideScrollBackground()
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .navigationTitle(store.l(hasPassword ? "Change Password" : "Set a Password"))
        .h2InlineNavigationTitle()
        .sheet(item: $forgot) { ForgotPasswordSheet(initialUsername: $0.username).environmentObject(store) }
    }

    private func save() {
        switch store.changeActivePassword(current: current, new: newPassword, confirm: confirm) {
        case .success:
            current = ""; newPassword = ""; confirm = ""; error = nil
            isDone = true
        case .failure(let problem):
            error = problem.localizedDescription
        }
    }
}

/// Phone & birthday in Settings.
struct ContactDetailsView: View {
    @EnvironmentObject var store: AppDataStore
    @State private var contact = ContactDetails()
    @State private var hasLoaded = false

    var body: some View {
        Form {
            Section {
                ContactFields(contact: $contact)
            } footer: {
                Text(store.l("Optional. Kept only in this iPhone's Keychain. It's never synced, backed up or sent to anyone, including BUDget."))
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
        .h2HideScrollBackground()
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .navigationTitle(store.l("Private Details"))
        .h2InlineNavigationTitle()
        .onAppear {
            guard !hasLoaded, let id = store.activeProfileId else { return }
            contact = ContactDetails.load(for: id)
            hasLoaded = true
        }
        .onDisappear {
            guard hasLoaded, let id = store.activeProfileId else { return }
            contact.save(for: id)
            Task { await FriendlyReminders.refresh(for: store) }
        }
    }
}

struct ContactFields: View {
    @EnvironmentObject var store: AppDataStore
    @Binding var contact: ContactDetails

    var body: some View {
        TextField(store.l("Phone number (optional)"), text: $contact.phone)
            #if os(iOS) || os(visionOS)
            .keyboardType(.phonePad)
            .textContentType(.telephoneNumber)
            #endif
        if let birthDate = contact.birthDate {
            DatePicker(
                store.l("Birthday"),
                selection: Binding(get: { birthDate }, set: { contact.birthDate = $0 }),
                in: ...Date(),
                displayedComponents: .date
            )
            Button(store.l("Remove Birthday"), role: .destructive) { contact.birthDate = nil }
        } else {
            Button(store.l("Add Birthday (optional)")) {
                contact.birthDate = Calendar.current.date(byAdding: .year, value: -20, to: Date())
            }
        }
    }
}
