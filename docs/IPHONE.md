# iPhone app: architecture & tests

```text
┌──────────────────────────── SwiftUI (Liquid Glass) ────────────────────────────┐
│  Home · Plan · Activity · Wallet · Wealth · Tools · Security Center            │
└──────────────────────────────────────┬─────────────────────────────────────────┘
                                       │ @EnvironmentObject
                         ┌─────────────▼──────────────┐
                         │  AppDataStore (MainActor)  │  ← single source of truth
                         └──┬──────────┬──────────┬───┘
        ┌───────────────────┘          │          └──────────────────────┐
┌───────▼────────┐   ┌─────────────────▼───────────────┐   ┌─────────────▼──────────────┐
│ BudgetDatabase │   │ Services                        │   │ Extensions & companions    │
│ SwiftData/SQL  │   │ BankFeed · SubscriptionRadar    │   │ Widgets · Live Activity    │
│ per-account    │   │ CoachActionEngine (Foundation-  │   │ App Intents / Siri         │
│ ledger bundles │   │   Models) · AccountSecurity     │   │ Apple Watch · Apple TV     │
└────────────────┘   │ SecureVault · NearbyCard · Sync │   │ (App Group + WCSession)    │
                     └─────────────────────────────────┘   └────────────────────────────┘
```

## Project structure
| Path | Contents |
| :--- | :--- |
| `BudgetApp/` | iOS / iPadOS / macOS / visionOS app: views, `AppDataStore`, models and services |
| `BudgetWidgets/` | WidgetKit widgets, Live Activity, Control Center controls |
| `BudgetWatch Watch App/` | watchOS companion |
| `BudgetTV/` | tvOS living-room dashboard |
| `BudgetAppTests/` | Swift Testing suites |

Key files: `AppDataStore.swift` (state and business logic), `AccountSecurityService.swift` (hashing, TOTP, lockout, encrypted backups), `SecureVaultStore.swift` (encrypted vault), `CoachActionEngine.swift` (H² agent), `BankFeedService.swift`, `SubscriptionRadarService.swift`, `NearbyCardService.swift`.

## Optional setup
| Feature | What's needed |
| :--- | :--- |
| iCloud sync | Add the *iCloud Key-Value Storage* capability to every target with a shared identifier |
| Apple Watch sync | Embed the Watch app as a companion (`WKCompanionAppBundleIdentifier`) |
| Nearby cards | Allow location **Always** and notifications |
| Apple Pay auto-log | Wallet → Apple Pay Shortcut, then follow the in-app recipe |

## Testing

The project uses the **Swift Testing** framework: most tests run anywhere, and the cloud tests that need a server run only against the local Firebase emulator (never the live project).

```bash
xcodebuild test -project BudgetApp.xcodeproj -scheme BudgetApp \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

To include the cloud tests, start the emulator from the repository root (`firebase emulators:start --only auth,firestore --project demo-budget`), then run the tests with `TEST_RUNNER_BUDGET_CLOUD_EMULATOR=1` (or add `BUDGET_CLOUD_EMULATOR=1` to the scheme's Test environment).

| Suite | Covers |
| :--- | :--- |
| `BudgetAppCoreTests` | Onboarding, multi-account isolation, migrations, currency conversion, CSV/JSON backups, widget queue, family & business workflows, sync merge |
| `BankFeedAndDeepLinkFixTests` | No fake bank data on failures, Connect Bank defaults, Apple Pay amount parsing and rejection |
| `PowerToolsTests` | Subscription detection, merchant rules, bill-split math, outings, coach commands, password change, Watch-merge safety |
| `InvestingReleaseTests` | Investing data across relaunch and backups, gold price after currency change / restore / profile switch, empty start for new users, Arabic text |
| `AccountAndAutomationTests` | Password & PIN rules, unique usernames, connected accounts, erasing an account, e-Transfer messages, reminders, quick-log buttons |
| `HomeScreenQuickActionTests` | Home Screen shortcuts |
| `WorkTaxesTests` · `AssistantTests` | Yearly tax math, safe exports, older saves, multi-entry logging, payday, alerts, prayer times & plans |
| `CloudAccountDeletionTests` | Deletion progress survives relaunch, keeps the budget, translated messages; emulator suite deletes every record, the root and the user, handles a wrong password and retry |
| `Cloud*Tests` | Sign-in, upload, two-way sync and the real security rules (emulator suites) |
| `SecurityTests` | PBKDF2 and legacy upgrade, lockout timing, RFC 6238 vectors, 2FA flow and expiry, recovery codes, password reset, encrypted backups, restore without a password |
