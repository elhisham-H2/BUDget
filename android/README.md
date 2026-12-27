# BUDget for Android

Kotlin & Jetpack Compose. It follows `shared/SPEC.md` & uses the same database as the web app.

- `core/`: calculations, money, bank imports & form rules. No Android code, so it's tested quickly.
- `store/`: storage on this phone, or in Firebase.
- `ui/`: the screens.

Settings can also save an encrypted copy of the budget to one file you pick, such as one in Google Drive. It uses the same locked format as the iPhone app, but the budgets inside aren't interchangeable.

## Settings

Copy `local.properties.example` to `local.properties` & fill it in. Git ignores that file. Without it, the app still builds & works in "this device only" mode.

## Build

Needs JDK 21 & the Android SDK (platform 37.2).

    ./gradlew testDebugUnitTest assembleDebug    # app/build/outputs/apk/debug/app-debug.apk
    ./gradlew installDebug                       # onto a connected phone or emulator

GitHub also builds & tests every push that changes Android. See `.github/workflows/android.yml`.
