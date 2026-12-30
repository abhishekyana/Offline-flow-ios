# Offline Flow

A personal, Wispr Flow-style dictation app for iPhone that runs **entirely
on-device**: no account, no cloud transcription, no analytics, no network
call in the dictation path. Hold to talk in the app, or dictate from the
keyboard in any app; cleaned-up English text is inserted where you were
typing.

> Status: first scaffold, written on Linux. **It has not been compiled.**
> The first GitHub Actions run is the first compile; expect a round of
> Swift/API fixes, especially around the iOS 26/27 Speech and Foundation
> Models APIs, which are marked `VERIFY IN XCODE` in the code.

## Assumptions (confirm or correct)

- **Personal use first**, not an App Store product yet. Developer controls
  (engine picker, cleanup level, raw-vs-cleaned comparison, latency,
  WER self-test) are exposed in the UI on purpose.
- **AY's phone: iPhone 18 Pro Max, iOS 27.3.1.** Deployment target is
  iOS 27.0; Apple Intelligence cleanup will be available. For App Store
  reach later, lower to iOS 26.0 (the SpeechAnalyzer + Foundation Models
  floor) and re-test. Below 26, the Apple engine disappears.
- **English only for v1** (`en-US`). Locale is stored in settings so other
  languages are a later change, not a refactor. Telugu/Hindi
  code-switching is a roadmap evaluation only.
- **AY has no Mac.** Delivery is cloud macOS CI (GitHub Actions) →
  TestFlight or sideloading. See "No-Mac delivery" below.
- Fully offline after a one-time, user-triggered model download.
  No audio is ever persisted.

## Architecture

```
┌──────────────────────────── iPhone ─────────────────────────────┐
│                                                                  │
│  Keyboard extension          App Group container     Host app    │
│  ┌────────────────┐  request  ┌──────────────────┐   ┌─────────┐ │
│  │ mic button     │ ────────► │ pending-request  │   │ record  │ │
│  │ snippets       │  open URL │ pending-result   │   │ ASR     │ │
│  │ insert text    │ ◄──────── │ dictionary       │   │ cleanup │ │
│  └────────────────┘  result   │ snippets/history │   │ history │ │
│                              └──────────────────┘   └─────────┘ │
│  Action Button / Shortcuts ──► App Intent ──► host app           │
└──────────────────────────────────────────────────────────────────┘
        No server. No account. Network only for optional
        one-time model downloads the user explicitly starts.
```

Pipeline for one dictation:

1. **Capture** — `AVAudioEngine` tap → 16 kHz mono Float32, level meter,
   energy-based endpointing, interruption handling. In-memory only.
2. **ASR** — behind the `ASREngine` protocol (see model table).
   Volatile partials stream to the UI; only final text is inserted.
3. **Deterministic cleanup** — pure Swift, unit-tested: filler removal,
   spoken punctuation, "scratch that" corrections, spoken numbers,
   dictionary + snippet expansion (snippet text is placeholder-protected
   so emails/sign-offs are never mangled), capitalisation.
4. **Optional AI polish** — Apple Foundation Models (~3B, on-device)
   rewrites for Light/Medium with a strict preserve-meaning/names/numbers
   prompt, plus code-level guardrails (number multiset must match, length
   band). Any doubt → rules-only output. Rules-only is also the fallback
   on devices without Apple Intelligence.
5. **Deliver** — copy/share in-app, history (local, capped, deletable),
   or App Group handoff for the keyboard to insert on return.

### Why the keyboard opens the app

iOS keyboard extensions **cannot access the microphone**. Every
dictation keyboard works around this the same way: the keyboard opens
its host app, the app records (background-audio mode lets it continue
briefly after you swipe back), and the keyboard inserts the finished
text from the shared container. That is the flow implemented here.

An experimental alternative — running a `WKWebView` inside the keyboard
and using web `getUserMedia` — is **not enabled** and is not planned:
it is fragile, likely to break across iOS versions, and App Store-risky
(guideline 4.4.1 / keyboard-extension rules). It is mentioned here only
so nobody re-discovers it as a "clever" idea later.

## Speech models

| | Apple SpeechAnalyzer | Parakeet TDT 0.6B v3 (FluidAudio) | Whisper large-v3-turbo (WhisperKit) |
|---|---|---|---|
| Role in v1 | **Default** | Primary download (fast English) | Optional multilingual download |
| Download | None (system asset, per-locale) | One-time, Core ML (verify size at integration; 0.6B params) | One-time; compressed turbo ≈626 MB, full ≈1.6 GB |
| Languages | ~30+ locales incl. en-US; no Telugu/Hindi | 25 European languages; no Telugu/Hindi | ~99 languages incl. Hindi/Telugu in principle |
| Latency | Streaming partials, fast | Very fast batch on Neural Engine | Slower; batch or streaming transcriber |
| Licence | Apple framework | SDK MIT/Apache-2.0; weights CC-BY-4.0 (attribution) — verify | WhisperKit MIT; Whisper weights MIT — verify |
| Status here | Implemented; verify API names in Xcode 27 SDK | Stub + exact SPM/API notes | Stub + exact SPM/API notes |

English-only v1 is why Parakeet + Apple Speech are primary and Whisper
is the escape hatch, not the default. Compare engines on your own voice
with Settings → Developer → WER self-test instead of trusting benchmarks.

## No-Mac delivery

AY has no Mac, so the Xcode project is **generated** (`project.yml` via
XcodeGen) and built on GitHub's macOS runners. Three paths:

### 1. Paid Apple Developer ($99/yr) + TestFlight — recommended

- Workflow: `.github/workflows/testflight.yml` (manual trigger) →
  XcodeGen → fastlane `match` signing → archive → TestFlight upload.
  Install via the TestFlight app; builds last 90 days, no 7-day expiry,
  keyboard extension + App Group work properly.
- The Developer Program includes 25 Xcode Cloud compute hours/month,
  but Xcode Cloud workflow setup assumes Xcode on a Mac, so
  **GitHub Actions is the primary CI** here.
- One-time setup, browser only: enrol at developer.apple.com; register
  App IDs `…offlineflow` and `…offlineflow.keyboard`; create the App
  Group and enable the App Groups capability on both App IDs; create
  the App Store Connect app record; create an App Store Connect API
  key; create a private repo for `match` certificates; add the GitHub
  secrets named in the workflow file (names only in this repo, values
  only in GitHub Settings).
- Replace every `com.ay` (project.yml, entitlements,
  `OfflineFlowCore` config, fastlane files) with your prefix first.

### 2. Free Apple ID sideloading (AltStore / SideStore)

- Workflow: `.github/workflows/unsigned-ipa.yml` (manual) produces an
  unsigned `.ipa` artifact; AltStore/SideStore re-signs it with a free
  Apple ID. $0, but:
  - Signature **expires after 7 days**; AltStore/SideStore refresh over
    Wi-Fi if their helper is reachable.
  - Max **3 sideloaded apps** at once, max **10 App IDs per 7 days**.
  - This app burns **two App IDs** (host + keyboard extension), and
    App Groups are restricted on free accounts — the keyboard handoff
    may not work sideloaded. The in-app dictation should; test on device.
- Good for a first look; annoying as a daily driver.

### 3. Rent a cloud Mac (~$1/hr) — only if needed

For interactive debugging (breakpoints, Instruments, simulator UI work)
a rented cloud Mac (e.g. MacinCloud / Scaleway / AWS EC2 Mac) by the
hour beats fighting CI logs. Not needed for routine builds.

CI on every push/PR (`.github/workflows/ci.yml`, no secrets): `swift test`
for the core, XcodeGen, unsigned simulator build of app + keyboard.
Note macOS runner minutes bill at a multiplier on private GitHub repos.

## Build / run

With a Mac (or cloud Mac): `brew install xcodegen && xcodegen generate`,
open `OfflineFlow.xcodeproj`, set your team, run on device. Core tests
anywhere with Swift: `swift test`.

Without a Mac: push to GitHub, let CI compile, then run the TestFlight
or unsigned-IPA workflow from the Actions tab.

## Verify on a real device (first build checklist)

- [ ] SpeechAnalyzer API names compile against the iOS 27 SDK
      (`VERIFY IN XCODE` comments in `AppleSpeechEngine.swift`); check
      whether iOS 27 capture/converter helpers simplify the buffer code.
- [ ] Foundation Models availability + `respond(to:)` on the 18 Pro Max;
      cleanup latency and whether Medium ever rewrites names/numbers.
- [ ] Keyboard: Full Access prompt, `extensionContext.open` actually
      opens the host app on iOS 27, insert-on-return works, globe key.
- [ ] Background recording after swiping back from the host app;
      interruption by a phone call; Bluetooth headset routing.
- [ ] Airplane-mode dictation end to end (the whole point).
- [ ] WER self-test per engine; latency numbers in the Dictate tab.
- [ ] Action Button assignment to the "Start dictation" shortcut.

## Known iOS limitations

- Keyboard extensions have no microphone access (see above) and tight
  memory limits; all heavy work stays in the host app.
- The host app cannot programmatically return you to the previous app;
  you swipe back and the keyboard inserts. This is true for Wispr Flow too.
- Foundation Models context is small; long dictations are chunked by
  paragraph, and rules-only cleanup is the safety net.
- Apple Speech locale assets are system-managed; first use of a locale
  may download the asset (by iOS, not by this app).

## Privacy / App Store notes (for later productisation)

- No account, analytics, ads, or third-party SDKs in v1. Data stays in
  the App Group container; delete-history / delete-everything in Settings.
- Full Access justification: shared-container handoff + opening the host
  app to record; not used for networking (there is no server). Relevant
  guideline: 4.4.1 (keyboard extensions). Background-audio mode is
  justified by user-initiated dictation only; remove it if the flow changes.
- If distributed: Parakeet weights are CC-BY-4.0 (attribution), Whisper
  and WhisperKit are MIT; re-verify licences at integration time.

## Roadmap

1. Integrate FluidAudio/Parakeet; WER/latency bake-off vs Apple Speech.
2. Streaming partials in the keyboard return flow; Live Activity while
   recording in background; Action Button polish.
3. WhisperKit integration; evaluate Hindi/Telugu and English code-switching
   honestly (WER on AY's own speech) before promising it.
4. Personalisation: learn dictionary entries from corrections.
5. Only then: App Store polish, lower deployment target to iOS 26,
   privacy labels, review notes.

## Layout

```
Package.swift                  OfflineFlowCore (pure Foundation) + tests
Sources/OfflineFlowCore/       models, cleanup rules, WER, shared store, ASR protocol
Tests/OfflineFlowCoreTests/    cleanup + WER unit tests
App/                           SwiftUI host app, audio, engines, cleanup polish, intent
Keyboard/                      keyboard extension (mic, snippets, insert-on-return)
project.yml                    XcodeGen spec (project is generated, not committed)
.github/workflows/             ci.yml, testflight.yml, unsigned-ipa.yml
fastlane/                      match + TestFlight lane (secrets via env only)
docs/XCODE_SETUP.md            step-by-step first-build checklist
```
