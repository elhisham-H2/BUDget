# H² Finance — Obsidian Royal Edition 👑💜

**H² Finance** is an Obsidian Black & Royal Purple multi-platform personal wealth, family budgeting, and financial intelligence suite built with **SwiftUI**, **Liquid Glass**, **SwiftData SQLite**, **WidgetKit**, **MapKit**, **CoreLocation**, **WatchConnectivity**, **Network (Bonjour P2P)**, and **Apple Intelligence / VisionKit**.

---

## Multi-Platform Apple Ecosystem

| Platform | Target / Extension | Highlights |
| :--- | :--- | :--- |
| **iPhone (`iOS`)** | `BudgetApp` + `BudgetWidgetsExtension` | Full Dashboard, Wallet & Cards, Spending Map, Calendar, Family Splits, Receipt Scanner, AI Coach, Dynamic Island Live Activity & Control Center Controls |
| **iPad (`iPadOS`)** | `BudgetApp` | Adaptive `.sidebarAdaptable` multi-column Liquid Glass interface, full-screen charts & interactive widgets |
| **Mac (`macOS`)** | `BudgetApp` + `BudgetWidgetsExtension` | Desktop sidebar navigation, Clipboard copy helpers, desktop widgets, Wi-Fi Bonjour LAN sync & full SQLite vault |
| **Apple Watch (`watchOS`)** | `BudgetWatch Watch App` | Safe-to-Spend Gauge, account switcher, 1-tap Apple Pay quick expense tiles, Digital Crown custom logger, Wallet card viewer & WatchConnectivity sync |
| **Apple TV (`tvOS`)** | `BudgetTV` | Siri Remote focus-navigable Living Room Wealth Board, 7-day Charts velocity, interactive bill toggles, Family splits & Bonjour LAN sync |
| **Apple Vision Pro (`visionOS`)** | `BudgetApp` | Spatial dark Obsidian Royal Glass experience (`xros` / `xrsimulator`) |

---

## Key Features

### 1. Multi-Account Auth & Isolated SwiftData SQLite Vaults
- **Owner Account (`@hisham`)**: Automatically preserves and migrates the complete Excel Blueprint (income, Shelter, Subscriptions, Debts, Savings Goals, and Starter Wallet Cards).
- **Fresh Accounts**: Anyone can register an isolated account with a hashed password (`CryptoKit` SHA-256 + per-user salt), independent `USD`/`CAD`/`EUR`/`GBP` currency, custom accent preset (`Royal Purple`, `Amethyst Glow`, `Midnight Violet`, `Obsidian Emerald`), billing cycle start day, and isolated SQLite vault (`BudgetDatabase`).

### 2. Family Sharing, Kid Mode & Bill Splitting
- Add **Spouse / Partner**, **Kid / Teen** (with PIN lock & monthly allowance cap that hides household debt/income), or **Roommate** profiles in **Plan & Family → Family & Splits**.
- Split bills equally or custom across household members, track **"Owed to You"** balances live, mark shares settled in 1 tap (auto-logging e-Transfer income), and send invites via `ShareLink`.

### 3. Apple Pay Automation, Wallet Cards & PassKit
- Manage Visa, Mastercard, Amex, Interac Debit, Apple Cash, and Cash Wallet cards in **Wallet & Budgets**.
- Track credit limits, utilization meters, APR, cashback percentages, and automatic balance deltas on every transaction add/edit/delete.
- **Shortcuts Apple Pay Auto-Tap Webhook**:
  ```text
  budgetapp://add?amount=14.50&title=Tim%20Hortons&card=1234&autolocate=1
  ```
  Automatically opens the pre-filled confirmation sheet, matches the card by last-4 digits, and captures GPS coordinates.

### 4. Location Services, GPS Spending Map & Financial Calendar
- Uses `CoreLocation` and `MKReverseGeocodingRequest` to auto-tag transactions with merchant neighborhood/city names and map coordinates.
- **Ledger & Map** visualizes geotagged transactions on an interactive dark Royal Map alongside a monthly **Financial Calendar** highlighting No-Spend Day streaks and bill due dots.

### 5. Net Worth, H² AI Coach & Receipt Scanner
- Tracks **Assets vs. Liabilities** Net Worth history snapshots inside **Wealth**.
- Includes deterministic + on-device natural-language parsing (`FinanceIntelligenceService`), Debt Payoff Simulator (**Avalanche** vs. **Snowball**), and camera/photo Receipt Scanning (`ReceiptScannerService`).

### 6. Home Screen, Lock Screen Widgets, Dynamic Island & Control Center
All 4 Royal Obsidian widgets sync bidirectionally via App Group (`group.ca.sheridancollege.BudgetApp`):

| Widget | Home Screen | Lock Screen / StandBy | Interactive Capabilities |
| :--- | :--- | :--- | :--- |
| **H² Finance Pulse** | Small, Medium, Large | Circular, Rectangular, Inline | Quick-log Coffee (`-$5`), Privacy Mode toggle |
| **Category Budget Tracker** | Small, Medium | Circular Gauge, Rectangular, Inline | Configurable category + 1-tap quick spend (`budgetapp://tab/budgets`) |
| **Upcoming Bills** | Small, Medium | Circular Due Day, Rectangular, Inline | 1-tap **Mark Paid** from Home Screen (`budgetapp://tab/plan`) |
| **Savings Goals** | Small, Medium | Circular Progress, Rectangular, Inline | 1-tap **`+CA$25` Boost** to Emergency/Life Savings (`budgetapp://tab/insights`) |

Plus **Dynamic Island / Lock Screen Live Activity** and **Control Center / Action Button** controls (`Log CA$5 Coffee`, `Add Transaction`, `H² Privacy Mode`).

### 7. Cross-Device Real-Time Sync
Uses LZFSE-compressed `H2CrossDeviceSyncPacket` sync over four channels (`updatedAt` newer-wins conflict resolution):
1. **Shared App Group Container** (`group.ca.sheridancollege.BudgetApp`)
2. **iCloud Key-Value Store** (`NSUbiquitousKeyValueStore`)
3. **Apple Watch** (`WatchConnectivity` `WCSession`)
4. **Local Wi-Fi Bonjour Peer-to-Peer** (`Network` framework `_h2finance-sync._tcp` across iPhone, iPad, Mac & Apple TV)

---

## Tips & Tricks for New Users 💡

1. **Automate Apple Pay in 30 Seconds**: Open iPhone **Shortcuts → Automation → + → Transaction**, choose any card, and add **Open URL** pointing to `budgetapp://add?amount=AMOUNT&title=MERCHANT&autolocate=1`.
2. **Customize Your Lock Screen**: Long-press your iPhone Lock Screen, tap **Customize → Lock Screen**, and drop in **H² Finance Pulse**, **Upcoming Bills**, **Category Budget Tracker**, and **Savings Goals** circular/rectangular widgets.
3. **Use Safe-to-Spend Today**: Instead of guessing whether a purchase fits your budget, check the **Safe Today** pill or run the **Affordability Checker** inside **Wealth / Coach**.
4. **Protect Kids' Privacy with Kid Mode**: Create a **Kid / Teen** family member with a monthly allowance cap and switch views in one tap — household debt and personal income screens stay hidden.
5. **Scan Paper Receipts**: Inside **Add Transaction (`+`)**, tap the Camera / Scan Receipt button to pull merchant, category, and total directly from a photo.
6. **Turn On Local Wi-Fi Sync**: Toggle **Local Wi-Fi Sync** in **Settings** (`Command Center`) when you have iPad, Mac, or Apple TV open on the same Wi-Fi for instant live mirroring.

---

## Testing

Unit tests are written with the modern Swift **Testing** framework (`import Testing`) in `BudgetAppTests/BudgetAppTests.swift`:
- Legacy JSON backward compatibility & Privacy Mode formatting
- Live cashflow & affordability calculations
- Debt Payoff Simulator (Avalanche vs. Snowball)
- CSV escaping (including `CardLast4`, `Latitude`, `Longitude`) & JSON backup round-trips
- Deep link routing & App Group bidirectional widget queue reconciliation
- Multi-account SHA-256 auth & fresh SQLite vault isolation
- Credit & debit `WalletCard` balance deltas
- Family member allowances & bill split auto-settlements
- `H2CrossDeviceSyncPacket` LZFSE compression & newer-wins merge logic

---

## About the Developer

**Developed by Hisham (`@elhisham`)**  
Multi-Platform Apple Ecosystem & Mobile Systems Developer  
🔗 Linktree: **[linktr.ee/elhisham](https://linktr.ee/elhisham)**
