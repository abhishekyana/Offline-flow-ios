# First-build checklist (no Mac required)

AY has no Mac. The primary path is GitHub Actions; a rented cloud Mac
is the fallback for interactive debugging. Do these in order.

## 0. Personalise identifiers

Replace `com.ay` with your own reverse-DNS prefix in:

- `project.yml` (bundle IDs)
- `App/OfflineFlow.entitlements`, `Keyboard/OfflineFlowKeyboard.entitlements`
  (App Group: `group.<your-prefix>.offlineflow`)
- `Sources/OfflineFlowCore/Models.swift` (`OfflineFlowConfig.appGroupID`)
- `fastlane/Appfile`, `fastlane/Matchfile`
- `App/Info.plist` (`CFBundleURLName`)

## 1. Push to GitHub and let CI compile

1. Create a private GitHub repo, push this folder.
2. Watch the **CI** workflow. First run = first compile ever. Fix Swift
   errors iteratively; the likeliest spots are the `VERIFY IN XCODE`
   APIs in `App/Services/AppleSpeechEngine.swift` and
   `App/Services/FoundationModelsCleaner.swift` (iOS 26/27 SDK names).
3. Confirm `swift test` passes (cleanup rules + WER).

## 2a. Recommended: TestFlight (paid Developer Program, $99/yr)

Browser-only setup:

1. Enrol at developer.apple.com.
2. Certificates, Identifiers & Profiles → register App IDs for the app
   and the keyboard extension; create the App Group; enable the
   **App Groups** capability on both App IDs and assign the group.
3. App Store Connect → create the app record; Users and Access →
   Integrations → create an **App Store Connect API key** (download the
   `.p8` once, note Key ID + Issuer ID).
4. Create a second private GitHub repo for fastlane `match` certificates.
5. In the app repo: Settings → Secrets and variables → Actions, add
   `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` (base64 of the
   `.p8`), `APPLE_TEAM_ID`, `MATCH_GIT_URL`, `MATCH_PASSWORD`, and
   `MATCH_GIT_BASIC_AUTHORIZATION` if the match repo is HTTPS.
6. Actions tab → **TestFlight** workflow → Run. Install from the
   TestFlight app on the iPhone 18 Pro Max.
7. After the first green run, flip `readonly: true` in
   `fastlane/Fastfile` so CI stops regenerating certificates.

## 2b. Free alternative: sideload

Actions tab → **Unsigned IPA** workflow → Run → download the artifact →
install with AltStore/SideStore using a free Apple ID. Expect 7-day
expiry, 3-app / 10-App-ID limits, two App IDs burned (app + keyboard),
and possibly broken App Group handoff. Fine for a first look.

## 3. On-device verification

Work through the checklist in README ("Verify on a real device").
Highest risk first: keyboard opens host app, insert-on-return,
airplane-mode dictation, Foundation Models cleanup quality/latency,
WER self-test per engine.

## 4. If CI logs are not enough

Rent a cloud Mac by the hour, clone the repo, `brew install xcodegen`,
`xcodegen generate`, open the project, debug interactively, push fixes.
Do not commit the generated `.xcodeproj` (it is gitignored).
