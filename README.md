<div align="center">

# 💜 BUDget — with Financial Buddy H²

**A private, multi-platform money app for personal, family and business budgets — built entirely with Apple frameworks.**

![Platforms](https://img.shields.io/badge/platforms-iOS%20%7C%20iPadOS%20%7C%20macOS%20%7C%20watchOS%20%7C%20tvOS%20%7C%20visionOS-7C3AED)
![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI%20%2B%20Liquid%20Glass-0A84FF)
![Xcode](https://img.shields.io/badge/Xcode-27-147EFB?logo=xcode&logoColor=white)
![Warnings](https://img.shields.io/badge/build%20warnings-0-34C759)

[Overview](#overview) •
[Features](#features) •
[Security](#security--privacy) •
[Architecture](#architecture) •
[Getting Started](#getting-started) •
[Testing](#testing) •
[Roadmap](#roadmap)

</div>

---

## Overview

**BUDget** helps you plan, track and protect your money across every Apple device. It pairs a full budgeting suite with **H²**, an on-device financial buddy that can actually *do* things — move budget, log expenses, build a 50/30/20 plan or run what-if simulations — in one tap.

Everything is stored **on your device** in SwiftData (SQLite), with no analytics. **BUDget Cloud** is optional: sign in to sync a personal budget with the web app and your other devices, or delete the cloud account at any time and keep the budget on your phone. Sensitive items like IDs and cards are encrypted separately and never leave the device, and accounts support **two-factor authentication**.

| | |
| :--- | :--- |
| 🔐 **Private by design** | Local SQLite storage, PBKDF2 passwords, 2FA, encrypted vault and backups |
| 🤖 **Actionable AI** | On-device Apple Intelligence with a deterministic fallback |
| 🇨🇦 **Made for Canada** | KOHO, Scotiabank, RBC, TD, BMO, CIBC and more; Interac e-Transfer, Scene+ |
| 📱 **Everywhere** | iPhone, iPad, Mac, Apple Watch, Apple TV and Vision Pro, plus widgets, Live Activity and Siri |

---

## Features

### 💰 Budgeting & Planning
- **Budget Blueprint** — income, fixed bills, debts, reimbursements and savings goals with a live **Safe-to-Spend** pace.
- **Debt payoff simulator** — compare **Avalanche** vs **Snowball**, including extra payments.
- **Activity** — searchable ledger, **GPS spending map**, financial calendar and no-spend streaks.
- **Receipt scanner** and natural-language entry (*"Spent $18.40 at Chipotle"*).
- **Monthly PDF report** — a branded summary you can share.
- **World currencies** with live CAD exchange rates (USD, CAD and OMR pinned); switching currency converts every amount.

### 🤖 Buddy H² — the Actionable Coach
Ask in plain English and get buttons you can tap to carry out the request:

| You say | H² does |
| :--- | :--- |
| *"Move $100 from Lifestyle to Housing"* | Moves budget between categories |
| *"Log $18 Chipotle lunch"* | Logs it, applying your merchant rules |
| *"Build a 50/30/20 budget from $4,000"* | Previews and applies Needs / Wants / Savings |
| *"What if I cancel Netflix?"* | Shows the monthly and yearly impact |
| *"Plan a $80 night out"* | Starts a live outing budget |

### 🧰 H² Power Tools
| Tool | What it does |
| :--- | :--- |
| **Card & ID Vault** | Store membership cards (Scene+, PC Optimum, Costco…), debit/credit cards, driver's licence, health card, passport, insurance, gift cards and tickets, with photos, **barcodes and QR codes** (live scan or detected from a photo). Encrypted and unlocked with Face ID. |
| **Nearby Cards** | Geofences suggest the right card when you arrive, e.g. Scene+ at Cineplex or Rec Room. |
| **Friends & Going Out** | Split bills with tax and tip, track who owes you, send **Interac e-Transfer** requests and open your bank's app, and run a live night-out budget. |
| **Subscription Radar** | Finds recurring charges, **price hikes** and overlapping services, then tracks them as bills in one tap. |
| **Merchant Rules** | `AMZN MKTP CA*2K…` → *Amazon*, right category, optional auto-split. |
| **Credit Health** | Card utilization, interest estimates and a credit-score log. |
| **Security Center** | Security score, 2FA, recovery codes, encrypted backups and an activity log. |

### 🏦 Banks, Cards & Apple Pay
- **Bank connections** with presets for KOHO, Scotiabank, RBC, TD, BMO, CIBC, Tangerine, Simplii, National Bank, Desjardins, EQ Bank, Neo Financial and Wealthsimple. **Real data only**: if a feed fails, nothing is added and the app explains why.
- **CSV / OFX / QFX statement import** with a preview that flags duplicates before anything is saved.
- **Bank detail pages** with step-by-step statement-export guides for each bank.
- **Wallet cards** with utilization, APR, cashback and automatic balance updates.
- **Apple Pay auto-logging** — a Shortcuts automation with BUDget's *Log Apple Pay Purchase* action logs each tap in the background. Never saves a missing or zero amount.
- **Interac e-Transfer logging** — paste a bank message or automate it, & BUDget logs the money & settles what a friend owed.
- **Quick-log buttons** made from what you actually buy, or chosen by you.

### 👨‍👩‍👧 Family & 💼 Business
- **Family workspace** — partner, kid (PIN + allowance cap, hides household debt) and roommate profiles, with bill splits and settlements.
- **Business workspace** — Boss / Finance Manager / Employee roles, expense-claim approvals, client invoices with a VAT reserve, and a restricted employee view.

### 📲 Widgets, Live Activity, Siri & Sync
- **4 interactive widgets** (H² Pulse, Category Tracker, Upcoming Bills, Savings Goals) for the Home Screen, Lock Screen and StandBy, up to a **full-page size**.
- **Home Screen shortcuts** — long-press the icon to add an expense or income, or open your cards or Buddy H².
- **Separate Dynamic Island & Lock Screen** buttons, each with its own settings.
- **Interactive Live Activity / Dynamic Island** — log one of your usual purchases or toggle privacy without opening the app.
- **Control Center & Action Button** controls, and **Siri phrases** such as *"Open my vault in BUDget"* and *"Start a night out in BUDget"*.
- **Cross-device sync** over App Group, iCloud key-value storage and WatchConnectivity. Watch and TV updates can only add data, never wipe it.
- **Apple Watch** quick logging and Safe-to-Spend gauge; **Apple TV** living-room wealth board.

### 🧭 Your Personal Assistant
- **Do it for me** — tell Buddy H² "Gas 40, lunch 12, got paid 500" & confirm everything at once, or ask "How do I…?".
- **Work & Taxes** — pay from every job, delivery trips & kilometres, receipts, donations & a yearly summary to share with an accountant.
- **Receipts** — photos with return, warranty & tax dates, & reminders before they run out.
- **Places** — directions back to places you've been, or gas, food, groceries & fun nearby.
- **Payday Mode, Can I Afford It?, Weekly Recap, Save for a Date & free trial alerts.**
- **Calendar** — bills, trials, returns & goals in a separate BUDget calendar.

### 🤲 For Everyone
- **Simple View** — big text, a few big buttons & numbers read aloud.
- **Kids View** — for children under 13: an allowance & a savings jar, with no AI, maps, links, purchases or location.
- **Optional faith sections**, off until someone turns one on: **Christian** (tithes, a church reminder, holidays), **Islamic** (zakat, halal investing, prayer times, qibla, Hajj & Umrah plan) & **Jewish** (tzedakah & maaser, Shabbat times, holidays). Times are worked out on the device.
- **A guided tour** that points at each button, plus Tips & How-To in Settings.

### ☁️ BUDget Cloud (optional)
- **iCloud Backup** — an automatic copy in a folder you pick, encrypted on the device with your own password. It needs no BUDget Cloud account.
- **Sign in per profile** with email and password. Each local profile has its own cloud session.
- **One-time upload, then live two-way sync** with the BUDget web app and other phones, including edits made offline.
- **Delete BUDget Cloud account** from the BUDget Cloud screen. It checks your password, stops syncing, deletes every cloud record (including deleted ones) and the account, then removes the cloud copy from the phone. The budget on the device is kept, and if a step fails you can try again.
- Deleting a linked profile explains that the cloud account stays, and offers to delete it too.
- The card & ID vault, passwords, PINs and locations never sync.

### 🌙 Halal Investing, Gold & Interest-Free
- Registered accounts (TFSA, FHSA, RRSP, IRA…) with contribution limits, gold by weight and karat, zakat with the gold nisab, Sharia-screened funds and stock screening, and an interest-free coach.
- The gold price follows currency changes, restored backups and profile switches. Everything is included in backups.

### 🎨 Personalisation
Personal / Family / Business workspaces, multiple local accounts, accent themes, Light / Dark / Auto, and **English + Arabic** with full right-to-left layout.

---

## Security & Privacy

| Layer | Protection |
| :--- | :--- |
| **Passwords** | PBKDF2-HMAC-SHA512, 210,000 rounds, per-account salt, constant-time comparison. Older hashes upgrade automatically at sign-in. New passwords need 10+ characters with an uppercase & lowercase letter, a number & a symbol, & no personal details. |
| **Daily unlock** | Face ID, Touch ID or a 6-digit PIN. Changing the lock, resetting or deleting an account asks for Face ID, the passcode or the account password first. |
| **Private details** | Optional email, phone & birthday stay in the Keychain on this device & never sync. |
| **Brute force** | After 5 failed attempts, sign-in locks for 30 s, doubling up to 15 min. |
| **Two-factor** | TOTP (RFC 6238) for any authenticator app: iOS Passwords, Google/Microsoft Authenticator, Authy, 1Password. Works offline. |
| **Recovery** | 10 single-use recovery codes, stored only as hashes. Forgot-password reset with an authenticator code, a recovery code or Face ID. |
| **Card & ID Vault** | AES-256-GCM, key in the Keychain (this device only), complete file protection, excluded from backups, Face ID unlock and auto-lock. |
| **Database** | On-device SwiftData SQLite protected by iOS Data Protection. |
| **Backups** | Optional password-encrypted backups (AES-256-GCM with a PBKDF2-derived key). Restoring a backup never signs in without the account password. |
| **BUDget Cloud** | Optional Firebase Auth + Firestore with per-user security rules. Account deletion needs your password and removes all cloud data. Declared in `PrivacyInfo.xcprivacy` (email, user ID, name, financial info, notes; app functionality only, no tracking). |
| **On screen** | Face ID app lock with a re-lock delay, Hide in App Switcher, Privacy Mode, and a clipboard that clears itself. |
| **Audit** | Security activity log: sign-ins, failed attempts, lockouts, 2FA changes, recovery-code use. |

See the **[Privacy Policy](PRIVACY.md)**, the **[Terms](TERMS.md)** & **[SECURITY.md](SECURITY.md)** for how to report a vulnerability.

---

## Architecture

```text
┌──────────────────────────── SwiftUI (Liquid Glass) ────────────────────────────┐
│  Home · Plan · Activity · Wallet · Wealth · Power Tools · Security Center      │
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

### Project structure
| Path | Contents |
| :--- | :--- |
| `BudgetApp/` | iOS / iPadOS / macOS / visionOS app: views, `AppDataStore`, models and services |
| `BudgetWidgets/` | WidgetKit widgets, Live Activity, Control Center controls |
| `BudgetWatch Watch App/` | watchOS companion |
| `BudgetTV/` | tvOS living-room dashboard |
| `BudgetAppTests/` | Swift Testing suites |

Key files: `AppDataStore.swift` (state and business logic), `AccountSecurityService.swift` (hashing, TOTP, lockout, encrypted backups), `SecureVaultStore.swift` (encrypted vault), `CoachActionEngine.swift` (H² agent), `BankFeedService.swift`, `SubscriptionRadarService.swift`, `NearbyCardService.swift`.

---

## Getting Started

### Requirements
- **Xcode 27** or later
- iOS / iPadOS / macOS / visionOS **27**, watchOS **27.3**, tvOS **27**
- An Apple Developer team for running on a device (App Groups, Live Activities)

### Build & run
```bash
git clone https://github.com/elhisham-H2/BUDget.git
cd BUDget
open BudgetApp.xcodeproj
```
1. Select the **BudgetApp** scheme and your iPhone or a simulator.
2. In **Signing & Capabilities**, choose your team for each target (App Group `group.ca.sheridancollege.BudgetApp`).
3. Press **⌘R**.

### Optional setup
| Feature | What's needed |
| :--- | :--- |
| iCloud sync | Add the *iCloud Key-Value Storage* capability to every target with a shared identifier |
| Apple Watch sync | Embed the Watch app as a companion (`WKCompanionAppBundleIdentifier`) |
| Nearby cards | Allow location **Always** and notifications |
| Apple Pay auto-log | Wallet → Apple Pay Shortcut, then follow the in-app recipe |

---

## Testing

The project uses the **Swift Testing** framework: most tests run anywhere, and the cloud tests that need a server run only against the local Firebase emulator (never the live project).

```bash
xcodebuild test -project BudgetApp.xcodeproj -scheme BudgetApp \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

To include the cloud tests, start the emulator from the web project (`firebase emulators:start --only auth,firestore --project demo-budget`), then run the tests with `TEST_RUNNER_BUDGET_CLOUD_EMULATOR=1` (or add `BUDGET_CLOUD_EMULATOR=1` to the scheme's Test environment).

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

---

## Roadmap
- [ ] Encrypt sync payloads before enabling iCloud key-value sync
- [ ] Hash family and team member PINs
- [ ] Remove default owner-account seeding before public release
- [ ] Open-banking aggregator integration (FDX)
- [ ] More languages beyond English and Arabic

---

## Developer

**Hisham (`@4isham`)** — Multi-Platform Apple Ecosystem & Mobile Systems Developer
🔗 **[linktr.ee/elhisham](https://linktr.ee/elhisham)**

<div align="center"><sub>Built with SwiftUI · SwiftData · WidgetKit · ActivityKit · App Intents · FoundationModels · VisionKit · CoreLocation · MapKit · CryptoKit</sub></div>
