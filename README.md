<div align="center">

<img src="docs/images/banner.jpg" alt="BUDget on a computer & a phone, showing what's safe to spend today" width="100%">

<br><br>

**A private money assistant that tells you what's safe to spend, not just where your money went.**

[![Android](https://github.com/elhisham-H2/BUDget/actions/workflows/android.yml/badge.svg)](https://github.com/elhisham-H2/BUDget/actions/workflows/android.yml)
[![Shared rules](https://github.com/elhisham-H2/BUDget/actions/workflows/shared.yml/badge.svg)](https://github.com/elhisham-H2/BUDget/actions/workflows/shared.yml)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Kotlin](https://img.shields.io/badge/Kotlin-Jetpack_Compose-7F52FF?logo=kotlin&logoColor=white)
![TypeScript](https://img.shields.io/badge/TypeScript-React-3178C6?logo=typescript&logoColor=white)

[**Try the web app**](https://budget-connected.web.app) · [Features](docs/FEATURES.md) · [Platforms](#platforms) · [Security](#security--privacy) · [Testing](docs/TESTING.md) · [Run it](#run-it)

</div>

---

## Why BUDget

Most budget apps show you what you already spent. BUDget answers the question you actually have: **"Can I afford this right now?"**

- **Safe to spend today.** One number, after bills, debts & savings.
- **Private first.** It works with no account, no ads & no tracking. Syncing is optional.
- **Made for how people really earn.** Paycheques, shifts, tips & delivery apps, with kilometres & receipts ready for tax time.
- **For everyone.** English & Arabic, Simple View with big text, & Kids View for under 13.

<table>
<tr>
<td width="50%"><img src="docs/images/web-home.png" alt="Home screen with safe to spend, income, bills & recent purchases"></td>
<td width="50%"><img src="docs/images/web-tools.png" alt="My Car with fuel use, cost for each km & service reminders"></td>
</tr>
<tr>
<td align="center"><sub>Safe to spend, bills & recent activity</sub></td>
<td align="center"><sub>My Car: fuel use, cost for each km & services</sub></td>
</tr>
</table>

<p align="center">
<img src="docs/images/phone-home.png" alt="Home screen on a phone" width="250">&nbsp;&nbsp;&nbsp;
<img src="docs/images/phone-plan.png" alt="Plan screen on a phone, with a limit for each category" width="250">
</p>

<sub>Screenshots are from the web app. Every name & amount is made up.</sub>

## Make it yours

12 colours, including **Plain Black** & **Plain White**, with the same look on every platform.

<p align="center"><img src="docs/images/themes.jpg" alt="The Home screen in Plain Black, Plain White, Obsidian Emerald & Rose Pink" width="100%"></p>

28 app icons: one for each colour, & one for Ramadan, Eid, Christmas, Easter, Hanukkah, Rosh Hashanah, Diwali, Holi, Vaisakhi, Vesak, Mahavir Jayanti, Nowruz, Lunar New Year, Winter Solstice, Kwanzaa & New Year.

<p align="center"><img src="docs/images/app-icons.png" alt="All 28 app icons" width="720"></p>

## Highlights

| | |
| :--- | :--- |
| 🤖 **Buddy H²** | Type *"Gas 40, lunch 12, got paid 500"* & confirm it all at once. Runs on the iPhone. |
| 💼 **Work & Taxes** | Pay, trips, kilometres & receipts, plus what you really made per hour after costs. |
| 🚗 **My Car** | Real fuel use, cost for each km & service reminders by date or distance. |
| 💪 **Health** | Food photo estimates, meal prep, gym, sleep, cycle & medicine reminders. Private & on the iPhone only. |
| 📅 **Payday Mode** | Splits your pay into bills, savings & spending until the next one. |
| 🧾 **Receipts & trials** | Return dates, warranties & free trials, before they cost you. |
| 🔐 **Card & ID Vault** | Encrypted & never synced. Passes & your health card open right away. IDs & payment cards need Face ID. |
| ☁️ **Your own backup** | Locked with your password, then saved to iCloud Drive, Google Drive or a file. The website & Android open each other's backups. |
| 📲 **Everywhere on iPhone** | Widgets, Dynamic Island, Siri, Control Center & Apple Watch. |

**[See every feature →](docs/FEATURES.md)**

## Platforms

| | iPhone, iPad & Mac | Web | Android |
| :--- | :---: | :---: | :---: |
| Budget, bills, cards, goals & debts | ✅ | ✅ | ✅ |
| Works offline, no account needed | ✅ | ✅ | ✅ |
| Encrypted backup | ✅ | ✅ | ✅ |
| Payday, recap, trials & receipts | ✅ | ✅ | ✅ |
| Work & Taxes, My Car | ✅ | ✅ | ✅ |
| Plan a hangout with the weather | ✅ | ✅ | ✅ |
| Live gold prices | ✅ | ✅ | ✅ |
| 12 colours & 28 icons | ✅ | ✅ | ✅ |
| Places, faith sections, Simple & Kids View | ✅ | ✅ | ✅ |
| **Status** | Preparing for TestFlight | [Online](https://budget-connected.web.app) | In testing |

One BUDget Cloud login covers all three: budgets, bills, cards, goals, debts & transactions, plus work & taxes, free trials, receipts, your car & hangouts.

## How it fits together

```mermaid
flowchart LR
    subgraph Apps
        A["iPhone, iPad, Mac<br/>SwiftUI + SwiftData"]
        B["Web<br/>React + TypeScript"]
        C["Android<br/>Kotlin + Compose"]
    end
    S["shared/<br/>spec, test cases & security rules"]
    F[("BUDget Cloud<br/>Firebase Auth + Firestore")]
    A & B & C -. "follow the same spec" .-> S
    A & B & C <-->|"optional sync"| F
    S -->|"rules check every write"| F
```

| Folder | What's inside |
| :--- | :--- |
| [`BudgetApp/`](BudgetApp) | iPhone, iPad, Mac & Vision Pro app. [Architecture & tests](docs/IPHONE.md) |
| [`BudgetWidgets/`](BudgetWidgets), [`BudgetWatch Watch App/`](BudgetWatch%20Watch%20App), [`BudgetTV/`](BudgetTV) | Widgets, Live Activity, Apple Watch & Apple TV |
| [`android/`](android) | Android app |
| [`web/`](web) | Web app |
| [`shared/`](shared) | The [data spec](shared/SPEC.md), calculation cases & Firestore security rules every app follows |

## Security & Privacy

| Layer | Protection |
| :--- | :--- |
| **Passwords** | PBKDF2-HMAC-SHA512, 210,000 rounds, per-account salt, constant-time comparison. Older hashes upgrade automatically at sign-in. New passwords need 10+ characters with an uppercase & lowercase letter, a number & a symbol, & no personal details. |
| **Daily unlock** | Face ID, Touch ID or a 6-digit PIN. Changing the lock, resetting or deleting an account asks for Face ID, the passcode or the account password first. |
| **Private details** | Optional email, phone & birthday stay in the Keychain on this device & never sync. |
| **Brute force** | After 5 failed attempts, sign-in locks for 30 s, doubling up to 15 min. |
| **Two-factor** | TOTP (RFC 6238) for any authenticator app: iOS Passwords, Google/Microsoft Authenticator, Authy, 1Password. Works offline. |
| **Recovery** | 10 single-use recovery codes, stored only as hashes. Forgot-password reset with an authenticator code, a recovery code or Face ID. |
| **Card & ID Vault** | AES-256-GCM, key in the Keychain (this device only), complete file protection, excluded from backups. IDs and payment cards need Face ID and auto-lock; the passport, licence and ID also need their own PIN. Passes and the health card open without either. |
| **Database** | On-device SwiftData SQLite protected by iOS Data Protection. |
| **Backups** | Optional password-encrypted backups (AES-256-GCM with a PBKDF2-derived key). Restoring a backup never signs in without the account password. |
| **BUDget Cloud** | Optional Firebase Auth + Firestore with per-user security rules. Account deletion needs your password and removes all cloud data. Declared in `PrivacyInfo.xcprivacy` (email, user ID, name, financial info, notes; app functionality only, no tracking). |
| **On screen** | Face ID app lock with a re-lock delay, Hide in App Switcher, Privacy Mode, and a clipboard that clears itself. |
| **Audit** | Security activity log: sign-ins, failed attempts, lockouts, 2FA changes, recovery-code use. |

[Privacy Policy](PRIVACY.md) · [Terms](TERMS.md) · [Report a vulnerability](SECURITY.md)

## Tested

| | Latest full pass, December 28, 2026 |
| :--- | :--- |
| 📱 **iPhone** | 212 tests, 0 failed, including two phones syncing one account |
| 🌐 **Web** | 63 tests passed |
| 🤖 **Android** | 20 unit tests & 2 walkthroughs on an emulated phone passed |
| 🔐 **Shared math & security rules** | 8 & 51 tests passed |
| ⌚ **Real devices** | Tried on an iPhone Air & Apple Watch Series 10 |

**[What testing caught, how BUDget handles problems & what isn't tested yet →](docs/TESTING.md)**

## Run it

<details>
<summary><b>iPhone, iPad & Mac</b></summary>

Needs Xcode 27 or later.

```bash
git clone https://github.com/elhisham-H2/BUDget.git
cd BUDget
open BudgetApp.xcodeproj
```

Pick the **BudgetApp** scheme, choose your team in **Signing & Capabilities**, then press **⌘R**. More in [docs/IPHONE.md](docs/IPHONE.md).
</details>

<details>
<summary><b>Web</b></summary>

Needs Node 22 or later. No account or keys are needed for "this device only" mode.

```bash
cd web
npm install
npm run dev
```
</details>

<details>
<summary><b>Android</b></summary>

Needs JDK 21 & the Android SDK. More in [android/README.md](android/README.md).

```bash
cd android
./gradlew installDebug
```
</details>

<details>
<summary><b>Shared calculations & security rules</b></summary>

```bash
npm install
npm test
```
</details>

## What's next

- [ ] TestFlight for iPhone
- [ ] Places & faith sections on every platform
- [x] Tools that sync between the iPhone & the other apps
- [ ] End-to-end encrypted sync
- [ ] Hash family & team PINs
- [ ] More languages

---

<div align="center">

Made in the GTA 🇨🇦 by **[Hisham El-Shiraida (H²)](https://github.com/elhisham-H2)**, mobile developer & Computer Science student at Sheridan College

[linktr.ee/elhisham](https://linktr.ee/elhisham)

</div>
