# BUDget — with Financial Buddy H² 👑💜

**BUDget** is an Obsidian Black & Royal Purple multi-platform personal wealth, family budgeting, and financial companion suite starring **H² — Your Financial Buddy**, built with **SwiftUI**, **Liquid Glass**, **SwiftData SQLite**, **WidgetKit**, **MapKit**, **CoreLocation**, **WatchConnectivity**, **Cloud Sync**, and **Apple Intelligence / VisionKit**.

---

## Multi-Platform Apple Ecosystem

| Platform | Target / Extension | Highlights |
| :--- | :--- | :--- |
| **iPhone (`iOS`)** | `BudgetApp` + `BudgetWidgetsExtension` | Labeled 5-tab Liquid Glass navigation (**Home, Plan, Activity, Wallet, Wealth**), streamlined Home dashboard with workspace switcher & expandable insights, Live Dynamic Island Pulse HUD, Wallet cards & Direct Bank/Statement imports, Live GPS Spending Map, Calendar, Family Splits, Business Ops, Receipt Scanner, Buddy H² AI Coach & Control Center Controls |
| **iPad (`iPadOS`)** | `BudgetApp` | Adaptive `.sidebarAdaptable` multi-column Liquid Glass interface, full-screen charts & interactive widgets |
| **Mac (`macOS`)** | `BudgetApp` + `BudgetWidgetsExtension` | Desktop sidebar navigation, Clipboard copy helpers, desktop widgets, iCloud sync & full SQLite vault |
| **Apple Watch (`watchOS`)** | `BudgetWatch Watch App` | Safe-to-Spend Gauge, account switcher, 1-tap Apple Pay quick expense tiles, Digital Crown custom logger, Wallet card viewer & WatchConnectivity sync (including OMR `﷼` 3-decimal support) |
| **Apple TV (`tvOS`)** | `BudgetTV` | Siri Remote focus-navigable Living Room Wealth Board (Buddy H²), 7-day Charts velocity, interactive bill toggles, Family splits & iCloud KVS sync |
| **Apple Vision Pro (`visionOS`)** | `BudgetApp` | Spatial Obsidian Royal Glass experience (`xros` / `xrsimulator`) |

---

## Key Features

### 1. Multi-Account Auth, Workspaces & Dynamic Theme / Languages
- **First-Run Onboarding & Isolated Vaults**: Fresh installs open directly to the **Create Account** welcome experience with zero pre-loaded personal data. Every new account starts with a clean ledger and `$0`-limit optional starter categories, `CryptoKit` SHA-256 salted password hashes, custom accents (`Royal Purple`, `Amethyst Glow`, `Midnight Violet`, `Obsidian Emerald`), billing cycle start day, and per-account SwiftData SQLite storage (`BudgetDatabase`).
- **3 Workspace Modes (`Personal`, `Family`, `Business`)**: Switch seamlessly from the Home header pill or **Settings → Quick Preferences**, and Plan automatically aligns to your active workspace.
- **Dynamic Appearance (`Auto (System)`, `Light`, `Dark`)**: Automatically follows your iPhone's iOS Light/Dark setting by default or lets you pin Light/Dark mode across all views and modal sheets (`Theme.swift`).
- **Bilingual English & Arabic (`العربية` + Live RTL)**: Switch live between English (`en`, LTR) and Arabic (`ar`, full Right-to-Left layout) in **Settings → Quick Preferences** (`LocalizationService.swift`).
- **Pinned & Complete ISO-4127 World Currencies with Live CAD FX Conversion**: Instant 1-tap bar for **`🇺🇸 USD`**, **`🇨🇦 CAD`**, and **`🇴🇲 OMR` (`﷼` with 3 decimal places)** plus searchable support for every world ISO-4217 currency. Anchored to live **CAD** exchange rates (`open.er-api.com/v6/latest/CAD` + CDN fallback) with a live CAD comparison strip (`1 CAD ↔ USD`, `1 CAD ↔ OMR`, and per-currency CAD comparison in the world picker), switching currency automatically converts all budgets, transactions, bills, income, debts, goals, wallet cards, bank balances, family splits, claims, and invoices across app, widgets, Watch, and TV.

### 2. Business Edition — Roles, Approvals & Client Invoicing
- **Role-Based Access Control**: Supports **`Boss / Executive`**, **`Finance Manager`**, and **`Employee`** roles alongside personal & family roles (`BusinessWorkspaceView.swift`).
- **Team Members & PIN Role Preview**: Add employees and managers with departments and monthly spending caps, and preview any team member's restricted permissions via PIN.
- **Expense Claims & Approval Queue**: Employees submit claims; bosses/managers approve or reject in 1 tap (auto-posting approved expenses to the ledger and updating team monthly spend).
- **Restricted Employee View**: Hides company net profit, bank balances, and approval controls when viewing as an Employee.
- **Client Invoices & VAT Reserve**: Track `Draft`, `Sent`, `Paid`, and `Overdue` invoices with automatic VAT/Tax reserve calculation and revenue auto-posting when settled.

### 3. Meet H² — Your Financial Buddy
- Powered by deterministic analytics + on-device Apple Intelligence (`FinanceIntelligenceService`), **Buddy H²** checks affordability in real time, runs Debt Payoff simulations (**Avalanche** vs. **Snowball**), answers money questions using your live numbers, and pulses your daily Safe-to-Spend pace directly to Dynamic Island & Lock Screen.

### 4. Family Sharing, Kid Mode & Bill Splitting
- Add **Spouse / Partner**, **Kid / Teen** (with PIN lock & monthly allowance cap that hides household debt/income), or **Roommate** profiles in **Plan → Family**.
- Split bills equally or custom across household members, track **"Owed to You"** balances live, mark shares settled in 1 tap (auto-logging e-Transfer income), and send invites via `ShareLink`.

### 5. Dual Apple Pay Automation, Direct Bank Connections & Statement Importer
- **Dual Apple Pay Tap Sync** (no Apple Developer entitlement needed to start):
  1. **Silent Auto-Log (`Shortcuts` Intent)**: Automatically logs every Apple Pay tap in the background with optional GPS tagging (`LogApplePayTransactionIntent`).
  2. **Deep-Link Confirmation Sheet**:
     ```text
     budgetapp://add?amount=14.50&title=Coffee%20Shop&card=1234&autolocate=1
     ```
     Opens a pre-filled sheet matching your card by last-4 digits and capturing GPS coordinates.
- **Direct Bank Connections & Statement Parser (`BankFeedService.swift`)**:
  - Connect bank accounts (Open Banking / Plaid / Teller / FDX / Manual Balance API endpoints) with running balance reconciliation and automatic deduplication (`bankReferenceId`).
  - Import real **CSV**, **OFX**, and **QFX** bank statements directly from Files.
- **Wallet Cards & PassKit**: Manage Visa, Mastercard, Amex, Interac Debit, Apple Cash, and Cash Wallet cards with utilization meters, APR, cashback percentages, and automatic balance deltas.

### 6. Location Services, Live GPS Spending Map & Financial Calendar
- Uses `CoreLocation` live tracking and `MKReverseGeocodingRequest` to center **Activity → Map** on your current neighborhood (`UserAnnotation`, `MapUserLocationButton`, compass, scale, and quick **Locate** / `+` buttons) and auto-tag purchases with merchant/city names.
- **Activity** visualizes geotagged transactions on an interactive map alongside a monthly **Financial Calendar** highlighting No-Spend Day streaks and bill due dots.

### 7. Home Screen, Lock Screen Widgets, Dynamic Island & Control Center
All 4 Royal Obsidian widgets sync bidirectionally via App Group (`group.ca.sheridancollege.BudgetApp`):

| Widget | Home Screen | Lock Screen / StandBy | Interactive Capabilities |
| :--- | :--- | :--- | :--- |
| **BUDget • H² Pulse** | Small, Medium, Large | Circular, Rectangular, Inline | Quick-log Coffee (`-$5`), Privacy Mode toggle |
| **Category Budget Tracker** | Small, Medium | Circular Gauge, Rectangular, Inline | Configurable category + 1-tap quick spend (`budgetapp://tab/budgets`) |
| **Upcoming Bills** | Small, Medium | Circular Due Day, Rectangular, Inline | 1-tap **Mark Paid** from Home Screen (`budgetapp://tab/plan`) |
| **Savings Goals** | Small, Medium | Circular Progress, Rectangular, Inline | 1-tap **`+CA$25` Boost** to Savings Goals (`budgetapp://tab/insights`) |

Plus **Dynamic Island / Lock Screen Live Activity** and **Control Center / Action Button** controls (`Log CA$5 Coffee`, `Add Transaction`, `H² Privacy Mode`).

### 8. Cross-Device Real-Time Sync
Uses LZFSE-compressed `H2CrossDeviceSyncPacket` sync over three active channels (`updatedAt` newer-wins conflict resolution):
1. **Shared App Group Container** (`group.ca.sheridancollege.BudgetApp`)
2. **iCloud Key-Value Store** (`NSUbiquitousKeyValueStore`)
3. **Apple Watch** (`WatchConnectivity` `WCSession`)
*(Local Wi-Fi Bonjour Peer-to-Peer discovery is currently disabled until authenticated device pairing is added.)*

---

## Tips & Tricks for New Users 💡

1. **Switch Workspaces in 1 Tap**: Tap the **Personal / Family / Business** pill right next to **BUDget** on Home (or open **Settings → Quick Preferences**) to switch views cleanly.
2. **Tap the `$` / `H²` Logo Anywhere**: Opens **Command Center** Settings (or long-press on Home for Account Switching and Live Pulse).
3. **Automate Apple Pay in 30 Seconds**: Open iPhone **Shortcuts → Automation → + → Transaction**, choose any card, and add the **Log Apple Pay Tap** action or **Open URL** (`budgetapp://add?amount=AMOUNT&title=MERCHANT&autolocate=1`).
4. **Customize Your Lock Screen**: Long-press your iPhone Lock Screen, tap **Customize → Lock Screen**, and drop in **BUDget • H² Pulse**, **Upcoming Bills**, **Category Budget Tracker**, and **Savings Goals** widgets.
5. **Explore Cards, Goals & Breakdown on Demand**: Home keeps only the essentials visible by default — tap **Show Cards, Goals & Breakdown** at the bottom of Home whenever you want charts and card previews right there.
6. **Protect Team & Kids' Privacy**: Preview **Kid / Teen** or **Employee** roles in **Plan** with PIN verification so household debt or company net profit/approvals stay hidden.
7. **Switch Language & Light/Dark Theme**: Set **Theme Mode** (`Auto`, `Light`, `Dark`) and **App Language** (`English`, `العربية` with RTL) anytime in **Settings → Quick Preferences**.

---

## Testing

Unit tests are written with the modern Swift **Testing** framework (`import Testing`) in `BudgetAppTests/BudgetAppTests.swift` (**25 tests**):
- Fresh install empty vault & Create Account onboarding state
- Blank new account verification & `$0`-limit generic starter categories
- Preserving existing saved SwiftData SQLite profiles & vaults unchanged
- Selective legacy `UserDefaults` migration into a neutral `Primary Profile` without inventing missing fields
- Deleting the last account clears `activeProfileId`, `isSignedIn`, and in-memory collections without resurrection
- Reset actions (`resetToFresh()`) reset cleanly to `$0` categories and empty ledgers
- Legacy JSON backward compatibility & Privacy Mode formatting
- Live cashflow & affordability calculations
- Debt Payoff Simulator (Avalanche vs. Snowball)
- CSV escaping (including `CardLast4`, `Latitude`, `Longitude`) & JSON backup round-trips
- Deep link routing & App Group bidirectional widget queue reconciliation
- Multi-account SHA-256 auth & fresh SQLite vault isolation
- Credit & debit `WalletCard` balance deltas
- Family member allowances & bill split auto-settlements
- `H2CrossDeviceSyncPacket` LZFSE compression & newer-wins merge logic
- Pinned (`USD`, `CAD`, `OMR` 3-decimal) & complete ISO-4217 world currency formatting
- Automatic FX conversion of all monetary amounts on currency switch (including double-conversion protection)
- Direct Bank connections, rich CSV & OFX/QFX statement parsing with deduplication
- Business workspace roles (`Boss`, `Manager`, `Employee`), restricted preview, expense claim approvals & VAT invoicing
- `AppAppearanceMode` (`Auto`, `Light`, `Dark`), `AppLanguage` English/Arabic RTL layout & safe `AccountRole` decoding

---

## About the Developer

**Developed by Hisham (`@4isham`)**  
Multi-Platform Apple Ecosystem & Mobile Systems Developer  
🔗 Linktree: **[linktr.ee/elhisham](https://linktr.ee/elhisham)**
