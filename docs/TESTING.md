# Testing

How BUDget is checked, what testing caught & what still hasn't been tested. Last full pass on every platform: **December 28, 2026**, before the 3.0 redesign.

> **Version 3.0:** the web app passed all 65 tests, the type check & a production build on December 29, 2026. The iPhone, Apple Watch, Apple TV & Android tests still need a full run on 3.0.

## Results

| Where | What ran | Result |
| :--- | :--- | :--- |
| **iPhone** | 212 tests on an iPhone 18 Pro Max simulator, iOS 27.3, with a local test server for cloud sync | ✅ 0 failed. 1 is skipped when cloud sync is set up |
| **Web** | 65 tests, a full type check & a production build, on 3.0 | ✅ All passed |
| **Android** | 20 unit tests, lint, a build & 2 full walkthroughs on an emulated phone | ✅ All passed ([every run](https://github.com/elhisham-H2/BUDget/actions/workflows/android.yml)) |
| **Shared calculations** | 8 tests of the money math all three apps follow | ✅ All passed |
| **Security rules** | 51 tests of every kind of record against the real Firestore rules: owner only, exact fields & sensible values | ✅ All passed ([every run](https://github.com/elhisham-H2/BUDget/actions/workflows/shared.yml)) |

Android & the shared rules are tested again on GitHub whenever their code changes. The iPhone & web tests are run by hand.

## Two phones, one account

The cloud tests set up two made-up phones & a made-up web app on one account, then check that:

- A purchase, an edit, a deletion & a corrected card balance reach every device, & each purchase counts once.
- Jobs, pay, tax costs, trials, receipts, fill-ups, car services & hangouts arrive on the other phone, & changes come back.
- Receipt photos stay on the phone that took them, & a hangout's place is rounded before it's sent.
- Edits made offline, or just before the app closed, are sent later & nothing is lost.
- Deleting the cloud account erases every record in it, & the phone keeps its budget.

## Same faith dates & times everywhere

Android & the website worked out holidays, prayer times (5 methods), qibla & Shabbat for 1,500 days in 4 cities, from Oman to Scotland. All 1,500 days matched exactly. The iPhone, web & Android tests also share the same known answers, such as Easter, Passover & a day of Toronto prayer times.

## Encrypted backups

A backup locked by the Android code opened on the website & one locked on the website opened with the Android code. In a browser, a budget lost its purchases & a bill, a wrong password was refused, & the right one brought back every record. The locked file held none of the budget in readable form.

## After the Arabic update

The full iPhone run was repeated on December 28, 2026 with the cloud sync tests, after sign-in changed. None failed.

## Checked by hand on real devices

| Device | What was checked |
| :--- | :--- |
| **iPhone Air, iOS 27.4** | Installing, signing in, switching the theme colour, the live forecast in a hangout plan, & all five tabs in Arabic |
| **Apple Watch Series 10, watchOS 27.4** | Installing, opening & syncing. A theme picked on the iPhone showed up on the watch |
| **Live website** | Finding a place, its forecast & saving a plan. Also laid out for a computer, a phone & Arabic |

## What testing caught

Each of these was found by a test or on a real device, then fixed.

| What went wrong | Why | Fix |
| :--- | :--- | :--- |
| The watch kept showing old data after an update | It asked the iPhone for data before the connection was ready | It now asks once connected, when the iPhone comes back in range & each time the app opens |
| The watch only worked for some accounts | An old filter let only the first few accounts through | The iPhone now sends the open account & the ones connected to it, without passwords or PINs |
| A GitHub test run failed before it started | A download the build needed couldn't be reached | The next run passed, & downloads are now saved between runs |
| About 1,000 iPhone labels stayed in English when the app was set to Arabic | The first check only covered text sent through the app's translator | Both kinds of text now read the same Arabic file, & a test checks it |
| Settings on the website scrolled sideways on wide screens | Hidden icon buttons escaped their row | The row now holds them |
| Android lists didn't update after an edit | The screen only refreshed when a total changed | It now refreshes whenever the data does |
| All 8 kinds of pass codes failed to scan in the simulator | Apple's newest code reader didn't work there | BUDget now tries the older readers too, which also gives real photos more than one chance |
| The sync button on the watch covered the page dots | It sat too close to the edge | It was moved & made easier to tap |
| The watch & widgets kept purple boxes under every theme | Their box colour was fixed | They now use the colour picked on the iPhone. Checked on the watch by switching to green & back to Plain Black |
| A tampered backup file could crash or freeze the iPhone app | It trusted the file's own setting for how much work to do | It now has the same limits as the web & Android versions, & a test covers it |
| Nobody could sign in to the iPhone app on a second device | Accounts were only saved on the device they were made on, & the message didn't explain it | A BUDget Cloud email & password now bring the budget to a new device. A test signs in on a device that has never seen the account |
| A test for older saves failed | The test's own sample was wrong, not the app | The sample was corrected & the test passes |

## When things go wrong

Tests also cover the bad days, not just the good ones.

| Situation | What BUDget does |
| :--- | :--- |
| No internet | Keeps working, saves on the device & sends changes later |
| The same purchase arrives twice | Counts it once |
| Two devices edit the same record | Keeps both edits when they touched different details |
| A big part of the budget is suddenly deleted | Stops syncing & asks first |
| More tax than pay, or a missing amount | Fits it to the limit or skips it, & says so before uploading |
| Too many wrong passwords | Locks sign-in, for longer each time |
| A bank link fails | Shows an error, never made-up transactions |
| Someone else tries to open your data | The security rules refuse it |
| A barcode with a wrong check digit | Isn't drawn, so a till never gets a bad code |

## Not tested yet

- The new iPhone tool sync with a real BUDget Cloud login on real devices. It passed on the test server.
- Health with real Apple Health data.
- Logging a purchase from the watch on a real account.
- The watch updating while BUDget is fully closed on the iPhone.
- Android on a physical phone, including finding the area for prayer times & reading Simple View aloud.
- Every iPhone screen in Arabic. A few long messages may still show in English.
- iPad, Mac, Vision Pro & Apple TV.

## Run the tests

| Part | Command |
| :--- | :--- |
| iPhone | See [docs/IPHONE.md](IPHONE.md#testing) |
| Web | `cd web && npm install && npx vitest run` |
| Android | `cd android && ./gradlew testDebugUnitTest lintDebug` |
| Shared math & security rules | `npm install && npm test` (needs Java 25) |

Every name & amount in the tests is made up. Nothing is tested against real people's data.
