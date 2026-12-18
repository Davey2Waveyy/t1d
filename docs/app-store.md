# BetaTrace — TestFlight and App Store

Everything in the repo is ready. The only missing piece is a paid Apple Developer Program membership and the steps below that need it.

## What's already set up

| Item | Where |
|---|---|
| Version 1.0, build number per upload (app and widget always match) | `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` build settings; `scripts/testflight.sh` sets the build number to a UTC timestamp |
| Privacy manifests (no tracking, no collected data, UserDefaults reason CA92.1) | `ios/App/App/PrivacyInfo.xcprivacy`, `ios/App/BetaTraceWidgets/PrivacyInfo.xcprivacy` |
| `ITSAppUsesNonExemptEncryption = NO` (HTTPS only, so no export documents) | `ios/App/App/Info.plist` |
| Camera and photo library usage strings | `ios/App/App/Info.plist` |
| App icon: one 1024×1024 universal PNG with no alpha (widgets use the app's icon) | `ios/App/App/Assets.xcassets/AppIcon.appiconset` |
| iPhone only (`TARGETED_DEVICE_FAMILY = 1`), so no iPad screenshots are needed. iPads still run it in compatibility mode | `scripts/ios-native-app.rb` |
| Fixtures (`-BTFixtures`, `PreviewData`) are compiled only in DEBUG and are absent from Release | `#if DEBUG` in `BetaTraceApp.swift`, `PreviewData.swift`, `AppStore.preview` |
| Archive and upload | `scripts/testflight.sh` + `ios/ExportOptions-AppStore.plist` |
| 6.9" screenshots (1320×2868) | `docs/app-store-screens/`, regenerate with `sh scripts/app-store-screens.sh` |

The Release build for `generic/platform=iOS` compiles cleanly with no warnings.

## What you need to do (one time)

1. **Enroll** in the Apple Developer Program ($99/yr) at developer.apple.com/programs. Note your **Team ID** (Account > Membership).
2. **Bundle IDs.** Automatic signing registers these on the first archive. You can also add them under Certificates, IDs & Profiles > Identifiers:
   - `com.davidcilliers.betatrace` (the app). Turn on the **Keychain Sharing** capability.
   - `com.davidcilliers.betatrace.widgets` (the widget extension). Turn on the same capability.
   - The keychain group `com.davidcilliers.betatrace.shared` comes from the entitlements files and needs no setup.
3. **Create the app record.** In App Store Connect go to Apps > + > New App. Choose platform iOS, name **BetaTrace**, language English (U.S.), bundle ID `com.davidcilliers.betatrace`, and SKU `betatrace-ios`. If the name is already taken, use "BetaTrace: T1D Log".
4. **Create an API key.** Go to App Store Connect > Users and Access > Integrations > App Store Connect API > Team Keys, then click +. Use the role **App Manager**. Download `AuthKey_<KEYID>.p8` (it can only be downloaded once) and keep it outside the repo, for example in `~/.appstoreconnect/`. Note the **Key ID** and the **Issuer ID**.
5. **Upload a build:**
   ```sh
   TEAM_ID=XXXXXXXXXX ASC_KEY_ID=XXXXXXXXXX ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx \
   ASC_KEY_PATH=~/.appstoreconnect/AuthKey_XXXXXXXXXX.p8 sh scripts/testflight.sh
   ```
   The script archives a Release build, signs it automatically under your team, and uploads it. If the team ID differs from the free team `APMKF2YJ55` in the project, it is overridden on the command line. The build appears under TestFlight after processing, usually within 10–30 minutes.
6. **TestFlight.** Internal testers (up to 100 App Store Connect users) can test right away. External testers need the Beta App Review notes below and a first review, which usually takes about a day.
7. **Submit to the App Store.** Fill in the listing text, privacy, age rating, screenshots and review notes below, choose the build, and click Submit for Review.

## App Store listing text

- **Name** (30 max): `BetaTrace`
- **Subtitle** (30 max): `Type 1 meal & glucose log`
- **Promotional text** (170 max):
  `Log a meal in seconds, see how it moved your glucose, and ask Trace what patterns it spots. Private by design: everything stays on your iPhone.`
- **Description:**
  ```
  BetaTrace is a fast, private log for people living with type 1 diabetes.

  LOG IN SECONDS
  • Meals with carbs, protein and fat. Pick foods from the built-in database and BetaTrace adds up the breakdown, or type your own numbers.
  • Snap or attach a meal photo.
  • Insulin doses and finger-stick glucose readings.
  • "Log again" repeats a favourite meal in one tap.

  SEE WHAT YOUR MEALS DID
  • Optional Dexcom Share connection shows your CGM readings next to your logs.
  • Each meal shows how much glucose rose afterwards and when it peaked.
  • Time in range, average, GMI and variability for 24 hours up to 90 days.

  TRACE, YOUR PATTERN COACH
  • Ask about your week in plain language. Trace answers from your own logs.
  • Runs on device with Apple Intelligence. Your data never goes to a server.

  WIDGETS
  • Home Screen and Lock Screen widgets for quick logging and your latest glucose.

  PRIVATE BY DESIGN
  • No account, no ads, no tracking. Your data stays on your iPhone. Export a backup whenever you like.

  BetaTrace is a logging and review tool. It does not give medical advice or insulin dosing recommendations, and it is not a replacement for your CGM app's alerts. Always confirm with a meter before you treat, and talk to your care team about any change to your therapy.

  Dexcom is a registered trademark of Dexcom, Inc. BetaTrace is not affiliated with or endorsed by Dexcom.
  ```
- **Keywords** (100 max, comma-separated, without words already in the name or subtitle):
  `diabetes,t1d,carbs,insulin,cgm,dexcom,blood sugar,carb counter,food diary,bolus,time in range`
- **Category:** **Health & Fitness** as primary and **Medical** as secondary (recommended).
  Why: BetaTrace logs data and helps you review it. It doesn't diagnose or dose. Apple reviews the Medical category more strictly for regulatory claims (guidelines 1.4.1 and 5.1.1(ix)), and Health & Fitness is where people browse for diabetes loggers. Listing Medical as secondary keeps it findable there.
- **Support URL:** `https://betatrace.vercel.app/contact` (the route exists in `src/App.jsx`)
- **Privacy Policy URL:** `https://betatrace.vercel.app/privacy-policy` (the route exists in `src/App.jsx`). This branch adds a "BetaTrace for iPhone" section to the policy in `src/pages/PublicPage.jsx`. **Deploy the web app before you submit** so the policy covers the iOS app.
- **Copyright:** `2026 David Cilliers`

## App Privacy questionnaire

Answer **"No, we do not collect data from this app."** That gives the label **Data Not Collected**.

Why this is accurate under Apple's definition (data sent off the device that the developer or its partners can access):
- Logs, photos, settings and coach chats are stored only on the device. There is no backend, analytics, crash SDK or ads.
- Trace uses the on-device Foundation Models framework, so nothing goes over the network.
- Dexcom Share: the user's Dexcom credentials and readings travel only between the device and Dexcom's servers, which belong to the user's own Dexcom account. The developer never receives them. This works the same way as a mail client signing in to the user's mail provider.
- Tracking: **No.** The `PrivacyInfo.xcprivacy` files declare `NSPrivacyTracking = false` and no tracking domains.

If Review ever disagrees about Dexcom, the conservative fallback is to declare **Health & Fitness > Health** as collected, "App Functionality", **linked to the user**, **not used for tracking**.

## Age rating answers

Answer **None / No** to everything except:
- **Medical or Treatment Information:** **Frequent**, because it shows glucose and insulin logs.
- **Unrestricted web access:** No. The only link opens the developer's LinkedIn page in Safari.
- **User-generated content shared with others / messaging / gambling / contests:** No.

Accept whatever rating App Store Connect calculates. Expect 13+ under the 2025 ratings. A higher rating is fine.

## Export compliance

`ITSAppUsesNonExemptEncryption = NO` is already in Info.plist, so App Store Connect won't ask about encryption. The app uses only Apple's HTTPS (URLSession) and CryptoKit SHA-256 hashing, which is exempt.

## Beta App Review / App Review notes

```
BetaTrace is a personal logging and review app for people with type 1 diabetes. It does not give medical advice, does not recommend insulin doses, and says so on first launch (safety notice) and in the coach. Trace (the coach) refuses dosing questions.

No account or sign-in is needed. Everything is stored on the device.

How to test without Dexcom:
1. Launch the app and accept the safety notice.
2. Tap + (or Log) > Meal. Type "toast", pick White bread and Peanut butter from the food list, then Save.
3. Log > Insulin: enter units and Save. Log > Glucose: enter a reading (for example 6.4 mmol/L) and Save.
4. Home and the Glucose tab now show the manual readings, Meals shows the meal, and More > Trace answers questions about the logged data.

Dexcom Share is optional (More > Settings > Dexcom). It needs a real Dexcom account with Share enabled, so we can't provide demo credentials. Every feature except the CGM line works with manual logs.

Trace uses Apple Intelligence (Foundation Models), so it needs an Apple Intelligence-capable iPhone with Apple Intelligence turned on. On other devices the app explains that the coach is unavailable, and the rest of the app works normally.

Widgets: add "BetaTrace" from the Home Screen or Lock Screen widget gallery (Quick Log, Glucose).
```

Contact for review: your name, phone and email. No demo account is needed.

## TestFlight "What to Test"

```
Thanks for testing BetaTrace!
• Log a meal from the food list and check the carb total and breakdown.
• Attach a meal photo (camera or library).
• Log insulin and a glucose reading, then edit and delete one.
• Optional: connect Dexcom Share (More > Settings) and check that readings sync, and that the Glucose widget updates.
• Ask Trace (More > Trace) about your week. Answers should be short and based on your own data. Tell us if anything sounds like dosing advice.
• Add the Quick Log and Glucose widgets to your Home and Lock Screens.
• Try larger text sizes (Settings > Accessibility > Display & Text Size) and VoiceOver.
Report problems with the screenshot share sheet ("Send Beta Feedback").
```

## Screenshots

- Upload under **iPhone 6.9" Display** (1320×2868). App Store Connect scales them down for smaller iPhones.
- `docs/app-store-screens/1-home.png`, `2-log-meal.png`, `3-glucose.png`, `4-coach.png`, `5-meals.png`.
- To regenerate: `sh scripts/app-store-screens.sh`. It builds Debug, uses its own "BetaTrace Screens 6.9" simulator (iPhone 17 Pro Max), and launches with `-BTFixtures -BTTab home|log|glucose|coach|meals`.
- **Regenerate after the current UI work lands.** The current shots predate the Home "+" button, the carbs value block and the coach changes. The fixture also shows a "Dexcom session expired" banner on Home, and the coach shot is the empty-chat state.

## Known review risks

- **Dexcom Share** is not a public Dexcom API. Apps like Sugarmate and Nightscout clients have used it on the App Store, but Review could ask about permission (guideline 5.2). Keep the "not affiliated" line in the description, and treat Dexcom as optional in the review notes as above.
- **Guideline 1.4.1 (medical apps).** Keep the disclaimers. The widget description already says "For awareness only; confirm with a meter before treating."
