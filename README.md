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

### 3. Meet H² — Your Financial Buddy (now an agent that *does* things)
- Powered by deterministic analytics + on-device Apple Intelligence (`FinanceIntelligenceService`), **Buddy H²** checks affordability in real time, runs Debt Payoff simulations (**Avalanche** vs. **Snowball**), answers money questions using your live numbers, and pulses your daily Safe-to-Spend pace directly to Dynamic Island & Lock Screen.
- **One-tap actions (`CoachActionEngine.swift`)**: H² understands requests with a `@Generable` FoundationModels plan (with a deterministic parser fallback when the on-device model is unavailable) and answers with buttons you can tap to execute:
  - *"Move $100 from Lifestyle to Housing"* → moves budget between categories
  - *"Log $18 Chipotle lunch"* → logs the expense (merchant rules applied)
  - *"Build a 50/30/20 budget from $4,000"* → previews and applies Needs / Wants / Savings
  - *"What if I cancel Netflix?"* / *"What if my income drops to $3,000?"* → what-if simulations
  - *"Show my subscriptions"*, *"Plan a $80 night out"*, mark bills paid, boost goals
- Actions are disabled in Kid / Employee preview modes.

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
     Opens a pre-filled sheet matching your card by last-4 digits and capturing GPS coordinates. Amounts like `$12.50`, `CA$1,234.50`, `12,50` and `1.234,50` are understood; a missing or zero amount is never saved — you get a clear message instead.
  3. **Per-card Shortcuts recipe (`ApplePayShortcutRecipeView`)**: pick a card, copy its base link, and follow the in-app steps. Shortcuts does not fill in text placeholders, so the recipe shows exactly how to insert **Magic Variables**: **Get Numbers from Input** (Shortcut Input → Amount) for `amount=` and **URL Encode** (Shortcut Input → Merchant) for `title=`.
- **Direct Bank Connections & Statement Parser (`BankFeedService.swift`)**:
  - Connect bank accounts (Open Banking / Plaid / Teller / FDX / Manual Balance API endpoints) with running balance reconciliation and automatic deduplication (`bankReferenceId`). Presets include **KOHO, Scotiabank, RBC, TD, BMO, CIBC, Tangerine, Simplii, National Bank, Desjardins, EQ Bank, Neo Financial, Wealthsimple**.
  - **Real data only**: if a bank has no feed URL, an invalid URL, or the request fails, *nothing* is added and the reason is shown. The Connect sheet starts blank, and "Pull Enriched Bank Feed Immediately" is off by default and only enabled once a valid feed URL is entered.
  - Import real **CSV**, **OFX**, and **QFX** bank statements directly from Files with a **preview before import**: every row is shown with duplicates flagged and unticked, and merchant rules applied.
  - **Bank account detail page**: balance, recent transactions, sync status, and step-by-step "how to export a statement" guides for KOHO, Scotiabank, RBC, TD, BMO, CIBC, Tangerine and Wealthsimple.
- **Merchant Auto-Rules (`MerchantRulesView`)**: "When the merchant contains `UBER` → rename to *Uber*, category *Transport*, split 50/50 with Sam". Rules run on manual entries, Apple Pay links, widgets, bank feeds and statement imports. Suggested rules are generated from your history.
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

The **Live Activity is interactive** (`LiveActivityIntents.swift`): tap **☕ Coffee** to log $5 or **Hide / Show** to toggle privacy straight from the Dynamic Island or Lock Screen, and it is tinted with your chosen accent colour.

### 8. Cross-Device Real-Time Sync
Uses LZFSE-compressed `H2CrossDeviceSyncPacket` sync over three channels (`updatedAt` newer-wins conflict resolution):
1. **Shared App Group Container** (`group.ca.sheridancollege.BudgetApp`)
2. **iCloud Key-Value Store** (`NSUbiquitousKeyValueStore`) — requires the `com.apple.developer.ubiquity-kvstore-identifier` entitlement on each target
3. **Apple Watch** (`WatchConnectivity` `WCSession`) — requires the Watch app to be paired as a companion of the iPhone app (`WKCompanionAppBundleIdentifier`)

Safety rules: only the owner profiles are synced (old test profiles are never resurrected), and packets from Apple Watch / Apple TV are **merged additively** — they can add new transactions and bill-paid toggles but can never wipe business data, vault data or items you deleted on the iPhone.
*(Local Wi-Fi Bonjour Peer-to-Peer discovery is currently disabled until authenticated device pairing is added.)*

### 9. H² Power Tools Hub
A swipeable **Power Tools** strip on **Home** and **Plan** (and **Settings → H² Power Tools**) opens every new tool below. Siri / Shortcuts / Action Button can open them directly too ("Open my vault in BUDget", "Start a night out in BUDget").

### 10. Card & ID Vault 🔐 (`SecureVaultStore.swift`, `CardVaultView.swift`)
- Store **membership & loyalty cards** (Scene+, PC Optimum, Costco, gym…), **debit & credit cards**, **driver's licence**, **health card**, **passport**, ID, insurance, gift cards and tickets.
- Add **front/back photos**, **barcodes and QR codes** (QR, Code 128, PDF417, Aztec) — scan live with the camera (VisionKit), or auto-detect the barcode from a photo (Vision).
- Card view boosts screen brightness for scanning at the till; copying a number clears the clipboard after 60 seconds.
- **Encrypted with AES-GCM** (CryptoKit), key in the Keychain (this device only, never backed up), file protected with complete data protection and excluded from backups. Unlocks with **Face ID / passcode** and auto-locks after 5 minutes or when the app leaves the screen. Payment cards store only the last 4 digits.
- **Credit health panel**: utilization per card and overall, interest estimate, and a credit-score log.

### 11. Nearby Card Suggestions 📍 (`NearbyCardService.swift`)
Link a vault card to places (Scene+ → Cineplex, Rec Room, Sobeys…). Using `CLMonitor` geofences around the nearest locations, BUDget shows a banner on Home and sends a notification when you arrive — tap it to open the card with its barcode ready.

### 12. Friends, Split the Bill & Night-Out Budget 🍻 (`FriendsAndOutingsView.swift`)
- Add friends with their Interac e-Transfer email/phone.
- **Split the bill** with tax and tip, rounded to the cent; the full payment is logged and each friend's share is tracked as "owed to you".
- **Easy e-Transfer connector**: send a ready-to-go request by SMS, email, share sheet or clipboard, and jump straight into your bank's app (KOHO, Scotiabank, RBC, TD, BMO, CIBC, Tangerine, Simplii, National Bank, Desjardins, EQ Bank, Neo). *BUDget never moves money itself — it prepares the request and opens your bank.*
- **Going-out budget**: start a night out with a budget; every expense during it counts toward a live progress pill on Home.

### 13. Subscription Radar 📡 (`SubscriptionRadarService.swift`)
Detects recurring charges (Netflix, Spotify, Crave, Disney+, Canadian telecoms, gyms, and any merchant that repeats monthly/weekly/yearly), flags **price hikes** and **overlapping services**, shows the yearly cost, and converts any subscription into a tracked monthly bill in one tap (or **Track All**).

### 14. Monthly PDF Report
- **Branded monthly PDF report** (`ImageRenderer`) with income, spending, top categories, budgets, bills and goals — preview it and share via `ShareLink`.

### 15. Account Security 🛡️ (`AccountSecurityService.swift`, Security Center)
- **Password hashing**: PBKDF2-HMAC-SHA512 with 210,000 rounds and a per-account salt, compared in constant time. Older SHA-256 hashes upgrade automatically at the next sign-in.
- **Brute-force lockout**: after 5 wrong passwords or codes, sign-in locks for 30 s, doubling up to 15 minutes.
- **Two-factor authentication (2FA)**: standard authenticator-app codes (TOTP, RFC 6238) that work with iOS Passwords, Google/Microsoft Authenticator, Authy and 1Password. Set up by QR code, "Open in Authenticator" or a manual key, and fully offline.
- **Recovery codes**: 10 single-use codes (only their hashes are stored) to get past 2FA or reset a forgotten password.
- **Forgot password**: reset with a recovery code, or with Face ID / passcode on this iPhone (can be turned off; 2FA accounts also need an authenticator code).
- **Security checkup score** and a **security activity log** (wrong passwords, lockouts, 2FA changes, recovery-code use, backups).
- **App lock**: Face ID to open, with a choice of re-lock delay (immediately, 1, 5 or 15 min). **Hide in App Switcher** covers balances, cards and IDs, even inside open sheets.
- **Encrypted backups**: AES-256-GCM with a key derived from your backup password; importers ask for the password. Restoring a backup never signs in without the account password.
- **Data at rest**: the SQLite database is protected by iOS Data Protection, and the card vault is separately AES-GCM encrypted with a Keychain key.
- In-app password change with a strength meter, plus family/team PIN reset.

---

## Tips & Tricks for New Users 💡

1. **Switch Workspaces in 1 Tap**: Tap the **Personal / Family / Business** pill right next to **BUDget** on Home (or open **Settings → Quick Preferences**) to switch views cleanly.
2. **Tap the `$` / `H²` Logo Anywhere**: Opens **Command Center** Settings (or long-press on Home for Account Switching and Live Pulse).
3. **Automate Apple Pay**: Open **Wallet → Apple Pay Shortcut**, pick your card, copy the link and follow the steps — in Shortcuts, add **Get Numbers from Input** (Amount) and **URL Encode** (Merchant), then insert those variables into the **Open URL** link as Magic Variables.
8. **Find Your Cards Fast**: Open **Home → Power Tools → Vault**, link Scene+ to Cineplex, and allow location "Always" — your card pops up when you arrive.
9. **Teach BUDget Your Merchants**: Add a merchant rule once and every future `AMZN MKTP CA*2K…` shows up as *Amazon* in the right category.
4. **Customize Your Lock Screen**: Long-press your iPhone Lock Screen, tap **Customize → Lock Screen**, and drop in **BUDget • H² Pulse**, **Upcoming Bills**, **Category Budget Tracker**, and **Savings Goals** widgets.
5. **Explore Cards, Goals & Breakdown on Demand**: Home keeps only the essentials visible by default — tap **Show Cards, Goals & Breakdown** at the bottom of Home whenever you want charts and card previews right there.
6. **Protect Team & Kids' Privacy**: Preview **Kid / Teen** or **Employee** roles in **Plan** with PIN verification so household debt or company net profit/approvals stay hidden.
7. **Switch Language & Light/Dark Theme**: Set **Theme Mode** (`Auto`, `Light`, `Dark`) and **App Language** (`English`, `العربية` with RTL) anytime in **Settings → Quick Preferences**.

---

## Testing

Unit tests are written with the modern Swift **Testing** framework (`import Testing`) — **80 tests, all passing** — in `BudgetAppTests.swift`, `BankFeedAndDeepLinkFixTests.swift`, `PowerToolsTests.swift` and `SecurityTests.swift`:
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
- Bank feeds add nothing (and explain why) with no URL, an invalid URL, HTTP errors, network failures or unreadable responses; real feeds import exactly what was returned
- Connect Bank form starts blank with immediate feed pull off and gated on a valid URL
- Deep-link amount parsing (`$12.50`, `CA$1,234.50`, `1.234,50`, …) and rejection of missing / zero / placeholder amounts
- Subscription detection, price hikes and one-time bill tracking
- Merchant rules (rename, category, auto-split) including Apple Pay links
- Bill-split tax/tip rounding, friend splits and night-out windows
- H² coach command parsing, budget moves and 50/30/20
- Password change validation and persistence across relaunch
- Watch/TV companion packets only add data and never resurrect deleted items
- PBKDF2 hashing and legacy-hash upgrade, lockout timing, RFC 6238 TOTP test vectors, the 2FA sign-in flow (including expiry and no password bypass), single-use recovery codes, password reset by recovery code and Face ID, encrypted backup round-trip, and restore never signing in without a password

---

## About the Developer

**Developed by Hisham (`@4isham`)**  
Multi-Platform Apple Ecosystem & Mobile Systems Developer  
🔗 Linktree: **[linktr.ee/elhisham](https://linktr.ee/elhisham)**
