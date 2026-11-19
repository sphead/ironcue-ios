# RepWise for iPhone (Swift / SwiftUI)

Native iOS version of RepWise. Same coach as the Android app, ported line by line to Swift, with the same
screens: 4-step onboarding, chat-style Coach, dark focus-mode Workout, History, Progress and Account.

## What's inside

```
Package.swift                 Swift package "RepWiseCore": the coach engine + data store (no UI)
Sources/RepWiseCore/          ProgressionEngine, SessionPlanner, PersonalModel, StartingWeights (+ ML weights),
                              StatsCalculator, Units, ExerciseCatalog, AppFlow, LegalText, Store
Tests/RepWiseCoreTests/       48 tests: the Android engine tests ported, plus a model check and 7 data-store tests
App/Sources/                  SwiftUI app (iOS 17+)
App/Resources/                Fonts, app icon, launch logo, entitlements, privacy manifest
project.yml                   XcodeGen spec → generates RepWise.xcodeproj
.github/workflows/ios.yml     GitHub Actions: tests + simulator build on a cloud Mac
codemagic.yaml                Codemagic: tests + simulator build, and a TestFlight workflow
legal/                        Terms, privacy, health & safety drafts (same as Android; need a lawyer)
```

## Status

- **Coach engine and data store:** compiled and tested (48/48 passing) with Swift 5.10. Ported line by line from the Android
  engine (same rules, numbers and coach messages), and the same test cases pass.
- **SwiftUI app:** written and syntax-checked, but **not yet compiled against the iOS SDK** (that needs a Mac).
  The first cloud build may report a few compile errors; send me the log and I'll fix them.

## Differences from Android

| | Android | iPhone |
|---|---|---|
| Sign-in | Google | Sign in with Apple (or continue without an account) |
| Storage | Room database | One JSON file in the app's private folder, encrypted while the phone is locked |
| Starting-weight model | TensorFlow Lite | Same network, run in plain Swift (identical results, no extra library) |
| Rest timer | On screen | On screen + a notification when rest ends |
| Charts | Custom | Swift Charts |

## Building without a Mac

### Option A: GitHub Actions (free for public repos; private repos get free monthly macOS minutes)
1. Create a GitHub repo and push this folder to it.
2. Open the **Actions** tab → the **iOS** workflow runs on every push.
3. It runs the 48 tests, then builds the app for the iOS Simulator and uploads `RepWise-simulator.zip`.

### Option B: Codemagic
1. Sign up at codemagic.io and add the repo.
2. Run **RepWise iOS – tests + simulator build**.

### On your iPhone (TestFlight)
Needs an **Apple Developer Program** membership (US$99/year). Then:
1. In App Store Connect, create the app with bundle ID `com.repwise.app` (change it in `project.yml` if taken)
   and enable **Sign in with Apple** for that identifier.
2. Create an App Store Connect API key and add it to Codemagic as `RepWise ASC Key`.
3. Run **RepWise iOS – TestFlight**. The build appears in the TestFlight app on your iPhone.

If you get a Mac later: `brew install xcodegen && xcodegen generate && open RepWise.xcodeproj`.

## Before the App Store

- Fill in the `[BRACKETS]` in `LegalText.swift` and `legal/*.md`, host the privacy policy at a public URL,
  and have a lawyer review it (same as Android).
- App Store privacy label: **Data Not Collected** matches the current app (everything stays on the phone;
  Apple sign-in data is only stored locally). Update it if you add cloud sync or analytics.
- `PrivacyInfo.xcprivacy` is included (required by Apple).
- French text for Québec is still to do (shared with the Android to-do list).
