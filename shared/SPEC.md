# BUDget shared spec

Version 1 (`schemaVersion: 1`). Status: **draft, waiting for approval**.

The web, Android and iPhone apps must all follow this document. If an app needs something different, change the spec first.

## 1. Scope

**In version 1:** profile, categories, transactions, bills, income sources, debts, savings goals, cards, jobs, pay, tax costs, free trials, receipt details, gas fill-ups and car services.

Everything from jobs onwards was added later. Older apps ignore them, so the version is still 1.

**Not in version 1:** family and business workspaces, bill splits, friends, outings, bank feeds, AI features, receipt photos and location.

**Never synced, in any version:** app passwords and PINs, password hashes and salts, 2FA secrets, recovery codes, full card numbers, anything from the iPhone app's card and ID vault, faith settings (including whether a donation was zakat), prayer or qibla locations, and receipt photos.

## 2. Accounts

- Firebase Auth with email and password. The Firebase `uid` owns the data.
- A new account has a profile and nothing else. Apps may offer starter categories, with limits of 0.
- Deleting an account deletes every document under `users/{uid}`, then the Auth user. That includes collections the app itself doesn't show. No app may sync a new collection until every app deletes it. The app must ask for the password again first.

## 3. Shared types

| Type | Rule |
|---|---|
| ID | Lowercase UUID, used as the document ID and created by the app |
| Money | Integer in minor units, field name ending in `Minor`. Never a decimal. Absolute value up to 9,000,000,000,000 |
| Percentage | Integer basis points, field name ending in `Bps`. 20.99% is `2099` |
| Date | `YYYY-MM-DD` string, with no time |
| Timestamp | Firestore timestamp (UTC) |
| Colour | Six uppercase hex digits, with no `#` |

All money is in the profile's currency. `currencyExponent` gives the number of decimals: CAD and USD use 2, OMR uses 3. The currency can't change after the profile is created, because converting old records needs its own design.

Every record except the profile also has:

| Field | Rule |
|---|---|
| `schemaVersion` | `1` |
| `createdAt` | Server time. Never changes |
| `updatedAt` | Server time of the latest write |
| `deletedAt` | `null`, or the server time it was deleted |

## 4. Documents

### `users/{uid}`

| Field | Type | Rule |
|---|---|---|
| `schemaVersion` | int | `1` |
| `displayName` | string | 1 to 80 characters |
| `currency` | string | ISO 4217 code. Can't change |
| `currencyExponent` | int | 0, 2 or 3. Can't change |
| `cycleStartDay` | int | 1 to 28 |
| `timeZone` | string | IANA name, such as `America/Toronto` |
| `language` | string | `en` or `ar` |
| `manualAssetsMinor` | money | 0 or more |
| `createdAt`, `updatedAt` | timestamp | Server time |

### `users/{uid}/categories/{id}`

| Field | Type | Rule |
|---|---|---|
| `name` | string | 1 to 80 characters |
| `limitMinor` | money | 0 or more, per budget cycle |
| `color` | colour | |
| `icon` | string | Shared icon name, up to 40 characters |
| `isEssential` | bool | |

### `users/{uid}/transactions/{id}`

| Field | Type | Rule |
|---|---|---|
| `title` | string | 1 to 120 characters |
| `amountMinor` | money | More than 0 |
| `type` | string | `expense`, `income` or `transfer` |
| `localDate` | date | The user's local date. Decides the budget cycle |
| `occurredAt` | timestamp | Decides whether it affects a card balance |
| `categoryId` | ID or null | `null` means uncategorized |
| `cardId` | ID or null | The card used. For a transfer, the card the money leaves |
| `toCardId` | ID or null | Transfers only: the card the money goes to. Otherwise `null` |
| `paymentMethod` | string | `applePay`, `googlePay`, `card`, `debit`, `cash` or `eTransfer` |
| `source` | string | `manual`, `applePay`, `import` or `migration` |
| `importRef` | string or null | Up to 200 characters. See section 7 |
| `notes` | string or null | Up to 1000 characters |

A transfer moves the user's own money, such as paying a credit card or withdrawing cash. It needs `cardId`, `toCardId` or both, and they can't be the same. Its `categoryId` is `null`. If one side isn't a card in the app, leave that side `null`.

### `users/{uid}/bills/{id}`

| Field | Type | Rule |
|---|---|---|
| `name` | string | 1 to 80 characters |
| `amountMinor` | money | 0 or more |
| `reimbursementMinor` | money | 0 up to `amountMinor` |
| `dueDay` | int | 1 to 31 |
| `group` | string | `shelter`, `utility`, `subscription` or `other` |
| `lastPaidCycle` | date or null | Start date of the last cycle it was paid in |

### `users/{uid}/incomeSources/{id}`

`name` (1 to 80 characters), `amountMinor` (0 or more, per cycle) and `notes` (string or null, up to 1000 characters). This is planned income. It isn't counted as received.

### `users/{uid}/debts/{id}`

`name` (1 to 80 characters), `balanceMinor` (0 or more), `paymentMinor` (0 or more), `aprBps` (0 to 100000) and `lastPaidCycle` (date or null).

### `users/{uid}/savingsGoals/{id}`

`name` (1 to 80 characters), `targetMinor` (0 or more), `currentMinor` (0 or more), `color`, `icon`, `deadline` (date or null) and `notes` (string or null, up to 1000 characters).

### `users/{uid}/cards/{id}`

| Field | Type | Rule |
|---|---|---|
| `nickname`, `issuer` | string | 1 to 80 characters |
| `network` | string | `visa`, `mastercard`, `amex`, `interac`, `cash` or `other` |
| `last4` | string or null | Exactly 4 digits. Never more |
| `isCredit` | bool | |
| `anchorBalanceMinor` | money | Can be negative. See section 5.4 |
| `anchorAt` | timestamp | When that balance was correct |
| `limitMinor` | money | 0 or more |
| `aprBps` | int | 0 to 100000 |
| `cashbackBps` | int | 0 to 10000 |
| `dueDay` | int or null | 1 to 31 |

### `users/{uid}/jobs/{id}`

`name` (1 to 80 characters), `isSelfEmployed` (bool) and `hourlyRateMinor` (0 or more).

### `users/{uid}/payEntries/{id}`

| Field | Type | Rule |
|---|---|---|
| `jobId` | ID | The job it was for |
| `localDate` | date | |
| `minutes` | int | 0 to 60000 |
| `earnedMinor` | money | Before tax, tips included. 0 or more |
| `takenOffMinor` | money | Tax, CPP and EI on the pay stub. 0 up to `earnedMinor` |
| `metres` | int | Work driving. 0 to 100000000 |
| `notes` | string or null | Up to 1000 characters |

### `users/{uid}/taxCosts/{id}`

| Field | Type | Rule |
|---|---|---|
| `kind` | string | `gas`, `maintenance`, `carInsurance`, `registration`, `parking`, `phone`, `supplies`, `otherWork`, `medicine`, `medical`, `tuition`, `studentLoanInterest` or `donation` |
| `localDate` | date | |
| `amountMinor` | money | 0 or more |
| `workBps` | int | The share used for work. 0 to 10000 |
| `paidBackMinor` | money | What insurance paid back. 0 up to `amountMinor` |
| `isOfficial` | bool | A donation with an official receipt from a registered charity |
| `notes` | string or null | Up to 1000 characters |

### `users/{uid}/freeTrials/{id}`

`name` (1 to 80 characters), `endsOn` (date) and `priceMinor` (0 or more).

### `users/{uid}/receipts/{id}`

`store` (1 to 80 characters), `item` (string or null, up to 200 characters), `localDate` (date), `amountMinor` (0 or more), `returnBy` and `warrantyUntil` (date or null), and `taxKind` (a `taxCosts` kind, or null). When `taxKind` is set, the matching tax cost has the same ID. The photo stays on the device.

### `users/{uid}/fillUps/{id}`

| Field | Type | Rule |
|---|---|---|
| `localDate` | date | |
| `millilitres` | int | 1 to 1000000 |
| `totalMinor` | money | More than 0 |
| `odometerMetres` | int | The dashboard reading. 1 to 5000000000 |
| `isFull` | bool | Fuel use is only worked out between two full tanks |
| `missedOne` | bool | The fill-up before this one was never logged, so counting starts again here |

Each fill-up also has a `gas` tax cost with the same ID, date and amount. Deleting one deletes the other.

### `users/{uid}/carServices/{id}`

`name` (1 to 80 characters), `lastDate` (date), `lastOdometerMetres` (int or null), `everyMonths` (1 to 120, or null), `everyMetres` (int or null) and `costMinor` (0 or more). It needs `everyMonths`, or both `everyMetres` and `lastOdometerMetres`. Marking a service done updates `lastDate`, `lastOdometerMetres` and `costMinor`, and adds a tax cost with its own ID.

### `users/{uid}/hangouts/{id}`

`title` (1 to 120 characters), `emoji`, `localDate` (date), `localTime` (`HH:MM`, 24 hours), `place` (up to 120 characters, or null), `latE2` and `lonE2` (hundredths of a degree as ints, both or neither), `budgetMinor` (0 or more) and `notes` (or null). The spot is rounded before it's saved, so only an area about 1 km wide is kept. `budgetMinor` is never in the invitation people send. Weather comes from MET Norway and is never saved.

## 5. Calculations

Ignore every record whose `deletedAt` isn't `null`. "Today" is the current date in the profile's `timeZone`. Round halves up. `shared/calc/calc.mjs` is the reference, and every app must pass `shared/test-cases.json`.

### 5.1 Budget cycle

A cycle starts on `cycleStartDay` and ends the day before the next one starts. With a start day of 25, March 10 is in the cycle from February 25 to March 24. `daysLeft` includes today.

### 5.2 Budget

| Result | Formula |
|---|---|
| `income` | Income transactions with `localDate` in the cycle |
| `expense` | Expense transactions with `localDate` in the cycle |
| `net` | `income - expense` |
| `budget` | Sum of category limits |
| `remaining` | `budget - expense`. Can be negative |
| `safeToSpendToday` | `max(0, remaining) / daysLeft`, rounded **down** |
| `savingsRateBps` | `net / income`. 0 if `income` or `net` isn't above 0 |
| Category `spent` | Expenses in the cycle with that `categoryId` |
| `cashback` | For each expense in the cycle: amount x the card's `cashbackBps`, rounded, then added up. 0 without a card |

If a category is missing or deleted, its transactions count as uncategorized.

Transfers never count as income, expense or cashback. They only change card balances.

### 5.3 Bills and debts

- The due date is `dueDay` within the cycle. In a shorter month, use the last day of that month.
- Something is paid when `lastPaidCycle` equals the current cycle's start date. It becomes unpaid by itself when a new cycle starts.
- Marking a bill paid adds one expense for `amountMinor`, dated today. Its ID is a UUIDv5 with the namespace in section 7 and name `paid:billId:cycleStart`, so two devices can't add it twice. If that record was deleted, restore it. An amount of 0 adds nothing.
- Its category is the first one whose name contains a word for the bill's `group`, otherwise `null`.
- Marking a debt paid does the same for `paymentMinor`, up to `balanceMinor`, and takes that amount off `balanceMinor`.
- Marking either one unpaid deletes that expense. For a debt, add the expense's amount back to `balanceMinor`. A new cycle never deletes past expenses.
- `unpaidBills` is the sum of `amountMinor - reimbursementMinor` for unpaid bills.

### 5.4 Card balances

**Balances are calculated, never stored.** A card stores one known balance (`anchorBalanceMinor`) and the time it was correct (`anchorAt`). The current balance is that amount plus every transaction on the card with `occurredAt` after `anchorAt`.

| Card | Expense, or transfer out | Income, or transfer in |
|---|---|---|
| Debit or cash | Subtract | Add |
| Credit (balance is money owed) | Add | Subtract |

Balances can go below zero. A negative credit balance means the card is overpaid.

This means a retry, an offline edit or two devices can't count a purchase twice. When a user corrects a balance, set both anchor fields in one write.

### 5.5 Net worth

`assets` = savings goals + debit and cash balances + `manualAssetsMinor`

`liabilities` = debt balances + credit balances

`netWorth` = `assets - liabilities`

## 5A. Navigation

Every app uses the same five tabs, in this order: **Home, Plan, Activity, Wallet, Invest**. Tools are tiles on Home, with the same names, icons and order. An app may leave out a tool it doesn't have yet, but never renames or reorders one.

Places, Receipts, Work & Taxes, My Car, Payday Mode, Can I Afford It?, Weekly Recap, Save for a Date, Free Trials, Faith, Friends & Going Out.

Faith shows only after someone turns on a section in Settings. That choice, the prayer area, giving goals & Kids View belong to one device, never sync, & are erased from a browser or Android phone at sign-out. Simple View & Kids View replace the tabs with a few big buttons.

## 5B. Look

Every app uses the colours and app icons in `themes.json`, in that order, with the same names. The colour, light or dark mode and icon belong to one device & never sync.

Backgrounds are mixed from the picked colour: light mode mixes `primary` into white (page 7%, raised 14%, cards stay white) and dark mode mixes `deep` into black (page 6%, cards 20%, raised 32%). Buttons are `primary` with white words. Links are `highlight` in dark mode and `deep` in light mode. The main card on Home fades from `deep` to 42% and 11% of `deep`. An accent with `only` always uses that mode and plain grey backgrounds.

Home has the greeting and logo (which opens Settings), the net balance card, **Log Entry**, the tools and then this budget.

## 6. Sync and conflicts

- Turn on Firestore offline persistence in every app.
- When editing, send **only the fields that changed**, plus `updatedAt`. Two devices can then edit different fields of one record safely.
- If two devices change the same field, the last write to reach the server wins.
- To delete, set `deletedAt`. A late edit from another device doesn't bring the record back.
- To undo, set `deletedAt` to `null`.
- While a write is waiting, Firestore reads server times as `null`. Read them as estimates, or a record deleted offline will reappear.
- Show when changes are waiting to sync. Never report an offline change as synced.
- If an app reads a `schemaVersion` higher than it supports, it must not write to that record. Ask the user to update.

## 7. Imports

- Show a preview before saving.
- Set `importRef` to the bank's own transaction ID when there is one. Otherwise use the lowercase SHA-256 hex of `cardId|date|amount|description|n`. `cardId` is empty without a card, `amount` is signed minor units (negative for expenses), `description` is trimmed, and `n` counts identical rows from 0.
- Build the document ID as a UUIDv5 with namespace `6f1d3c52-8a57-4c0e-9b1e-2d7f4a90c3b8` and name `uid:importRef`, so importing a file twice can't create duplicates. Skip IDs that already exist, including deleted ones.
- Never create sample or placeholder transactions.

## 8. Moving iPhone data to the cloud

- Keep the existing UUIDs, in lowercase. A repeated upload then writes the same documents.
- Convert money by multiplying by 10 to the power of `currencyExponent` and rounding.
- For cards, set `anchorBalanceMinor` to the balance shown now and `anchorAt` to the upload time. Older transactions won't change the balance.
- Set `lastPaidCycle` to the current cycle start if `isPaidThisMonth` is true, otherwise `null`.
- Map bank feed and statement transactions to `import`, and other sources that aren't listed to `manual`.
- Transactions that already exist get `source: migration` only if their source is unknown.

## 9. Differences from the iPhone app today

These are deliberate. The iPhone app needs the same changes in step 4.

| iPhone app today | Shared spec |
|---|---|
| Compares all-time spending with a monthly budget | Uses the current cycle only |
| The Cycle Start Day setting has no effect | It sets the cycle |
| Paid status is a switch that must be reset | Resets each cycle |
| Card balances stop at 0, so deleting a purchase later can give a wrong balance | Balances can go below 0 |
| Assumes 2% cashback on Apple Pay without a card | 0 without a card |
| Has no transfers | Has a `transfer` type |

## 10. Known limits

- One currency per account.
- Imported files can't tell transfers apart from purchases. Users change the type themselves.
