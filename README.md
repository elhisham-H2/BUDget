<div align="center">

# 💜 BUDget — with Financial Buddy H²

**A private, multi-platform money app for personal, family and business budgets — built entirely with Apple frameworks.**

![Platforms](https://img.shields.io/badge/platforms-iOS%20%7C%20iPadOS%20%7C%20macOS%20%7C%20watchOS%20%7C%20tvOS%20%7C%20visionOS-7C3AED)
![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI%20%2B%20Liquid%20Glass-0A84FF)
![Xcode](https://img.shields.io/badge/Xcode-27-147EFB?logo=xcode&logoColor=white)
![Tests](https://img.shields.io/badge/tests-80%20passing-34C759)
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

Everything is stored **on your device** in SwiftData (SQLite). There is no BUDget server and no analytics; sensitive items like IDs and cards are encrypted separately, and accounts support **two-factor authentication**.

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
- **Apple Pay auto-logging** via a per-card Shortcuts recipe (Get Numbers from Input + URL Encode). Understands `$12.50`, `CA$1,234.50` and `1.234,50`; never saves a missing or zero amount.

### 👨‍👩‍👧 Family & 💼 Business
- **Family workspace** — partner, kid (PIN + allowance cap, hides household debt) and roommate profiles, with bill splits and settlements.
- **Business workspace** — Boss / Finance Manager / Employee roles, expense-claim approvals, client invoices with a VAT reserve, and a restricted employee view.

### 📲 Widgets, Live Activity, Siri & Sync
- **4 interactive widgets** (H² Pulse, Category Tracker, Upcoming Bills, Savings Goals) for the Home Screen, Lock Screen and StandBy.
- **Interactive Live Activity / Dynamic Island** — log a $5 coffee or toggle privacy without opening the app.
- **Control Center & Action Button** controls, and **Siri phrases** such as *"Open my vault in BUDget"* and *"Start a night out in BUDget"*.
- **Cross-device sync** over App Group, iCloud key-value storage and WatchConnectivity. Watch and TV updates can only add data, never wipe it.
- **Apple Watch** quick logging and Safe-to-Spend gauge; **Apple TV** living-room wealth board.

### 🎨 Personalisation
Personal / Family / Business workspaces, multiple local accounts, accent themes, Light / Dark / Auto, and **English + Arabic** with full right-to-left layout.

---

## Security & Privacy

| Layer | Protection |
| :--- | :--- |
| **Passwords** | PBKDF2-HMAC-SHA512, 210,000 rounds, per-account salt, constant-time comparison. Older hashes upgrade automatically at sign-in. |
| **Brute force** | After 5 failed attempts, sign-in locks for 30 s, doubling up to 15 min. |
| **Two-factor** | TOTP (RFC 6238) for any authenticator app: iOS Passwords, Google/Microsoft Authenticator, Authy, 1Password. Works offline. |
| **Recovery** | 10 single-use recovery codes, stored only as hashes. Forgot-password reset with a recovery code or Face ID. |
| **Card & ID Vault** | AES-256-GCM, key in the Keychain (this device only), complete file protection, excluded from backups, Face ID unlock and auto-lock. |
| **Database** | On-device SwiftData SQLite protected by iOS Data Protection. |
| **Backups** | Optional password-encrypted backups (AES-256-GCM with a PBKDF2-derived key). Restoring a backup never signs in without the account password. |
| **On screen** | Face ID app lock with a re-lock delay, Hide in App Switcher, Privacy Mode, and a clipboard that clears itself. |
| **Audit** | Security activity log: sign-ins, failed attempts, lockouts, 2FA changes, recovery-code use. |

See **[SECURITY.md](SECURITY.md)** for how to report a vulnerability.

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

The project uses the **Swift Testing** framework: **80 tests, all passing**, with **zero build warnings** across the iOS, widget, watchOS and tvOS targets.

```bash
xcodebuild test -project BudgetApp.xcodeproj -scheme BudgetApp \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

| Suite | Covers |
| :--- | :--- |
| `BudgetAppCoreTests` | Onboarding, multi-account isolation, migrations, currency conversion, CSV/JSON backups, widget queue, family & business workflows, sync merge |
| `BankFeedAndDeepLinkFixTests` | No fake bank data on failures, Connect Bank defaults, Apple Pay amount parsing and rejection |
| `PowerToolsTests` | Subscription detection, merchant rules, bill-split math, outings, coach commands, password change, Watch-merge safety |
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
