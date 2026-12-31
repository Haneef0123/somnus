# Somnus

An MVP iOS sleep, recovery and activity tracker. It reads sleep, heart rate, HRV, resting heart
rate, steps, active energy and exercise minutes from Apple Health and turns each night into one
score. Read-only, on-device, no accounts, no backend, no third-party dependencies.

- iOS 18.0+, Swift 6, SwiftUI, Swift Charts, Observation, Swift Testing
- Bundle ID: `com.haneef.Somnus`

## Screens

1. **Onboarding** – explainer and a "Connect Health" button.
2. **Last Night** – score ring, total sleep, bedtime to wake, stage bar (core, deep, REM, awake),
   a recovery score, resting heart rate and HRV.
3. **Activity** – today's steps as a ring towards a 10,000-step goal, active energy, exercise
   minutes, average heart rate, and today's strain next to the previous 7 days' average.
4. **Trends** – 7 / 30 day switch; sleep duration, steps and strain (bars), HRV and resting
   heart rate (lines), each with an average rule.

All tabs share the same loading, error and empty states. HealthKit never tells an app that
*reading* was denied, so "denied" and "no data yet" are the same empty state, with an
"Open Settings" button. Empty is decided per screen: an iPhone without a Watch has steps but no
sleep, so Activity shows data while Last Night shows "No sleep data".

## Run it in the Simulator (mock data)

The Simulator has no Health data, so the app uses `MockProvider` there: seeded, deterministic
fake nights.

1. You need an iOS Simulator runtime. If Xcode shows no simulators:
   `sudo xcodebuild -runFirstLaunch`, then `xcodebuild -downloadPlatform iOS`
   (or Xcode ▸ Settings ▸ Components).
2. Open `Somnus.xcodeproj`, pick an iPhone simulator, Run.

Launch arguments (Scheme ▸ Run ▸ Arguments) to jump to a state:

| Arguments | State |
|---|---|
| `-hasConnected NO` | Onboarding |
| `-hasConnected YES` | Last Night and Trends with mock data |
| `-hasConnected YES -mockEmpty` | Empty / denied state |

## Run it on a real iPhone (real Health data)

No team is set in the project, so it will not sign for a device until you add one.

1. **Team.** Target *Somnus* ▸ Signing & Capabilities ▸ tick "Automatically manage signing"
   and choose your team. Do the same for *SomnusTests* and *SomnusUITests* if you want to run
   tests on the device. (This sets `DEVELOPMENT_TEAM` to your 10-character Team ID.)
2. **Bundle ID.** `com.haneef.Somnus` must be unique to your team; change it if Xcode says it
   is taken.
3. **HealthKit.** Already set up: `Somnus/Somnus.entitlements` has
   `com.apple.developer.healthkit`, and the `NSHealthShareUsageDescription` string is in the
   build settings. Check that "HealthKit" is listed under Signing & Capabilities; if it is
   not, add it with "+ Capability". Xcode then registers the capability with your App ID.
   If Xcode reports that your team cannot use HealthKit, you need a paid Apple Developer
   membership.
4. **Device.** Turn on Developer Mode on the iPhone (Settings ▸ Privacy & Security), plug it
   in, select it as the destination, Run. On first install, trust the developer under
   Settings ▸ General ▸ VPN & Device Management.
5. Tap **Connect Health** and allow all eight items (seven data types and date of birth). Date of birth is used only to
   estimate maximum heart rate for strain; without it everything else still works. To change this later:
   Settings ▸ Health ▸ Data Access & Devices ▸ Somnus.

### Without a cable: TestFlight

Use this when the Mac cannot pair with the phone over USB (for example, a managed Mac whose
security software blocks it). It needs a paid Apple Developer membership.

1. Add your Apple ID in Xcode ▸ Settings ▸ Accounts and pick your team for the Somnus target.
2. In App Store Connect, create an app for the bundle ID. The store name must be unique, so
   "Somnus" alone may be taken; the name on the phone stays "Somnus".
3. In Xcode choose "Any iOS Device (arm64)", then Product ▸ Archive ▸ Distribute App ▸
   TestFlight Internal Only ▸ Upload.
4. When the build finishes processing, add it to an internal testing group that includes you.
5. On the iPhone, install the TestFlight app, sign in with the same Apple ID and install Somnus.

The project is ready for this: it has an app icon, declares that it uses no non-exempt
encryption, and a Release archive builds with no warnings. Raise the build number
(`CURRENT_PROJECT_VERSION`) for every new upload.

Sleep stages come from an Apple Watch (or another tracker that writes stages to Health).
With an iPhone alone you get either one undifferentiated "Asleep" block or no sleep data.

## How it is built

Flat, one type per file, in `Somnus/`:

| File | What it is |
|---|---|
| `HealthDataProviding.swift` | Protocol: `requestAuthorization()`, `sleepNights(days:)`, `dailyMetrics(days:)` |
| `HealthKitProvider.swift` | Real data. The only file that imports HealthKit |
| `MockProvider.swift` | Seeded fake data for Previews, the Simulator and tests |
| `NightBuilder.swift` | Pure helper: night windowing and source de-duplication |
| `SleepScore.swift` | Pure `SleepScore.compute(night:history:) -> Int` |
| `RecoveryScore.swift` | Pure `RecoveryScore.compute(today:baseline:sleepScore:) -> Int?` |
| `Strain.swift` | Pure heart-rate-zone load: `Strain.points(heartRates:maxHeartRate:)` |
| `HealthViewModel.swift` | `@Observable` model; loads 30 days once for all tabs |
| `OnboardingView`, `LastNightView`, `ActivityView`, `TrendsView`, `RootView` | One screen per file |
| `Components.swift` | Shared load-state view, progress ring, metric row, button style, colours |

**Nights.** A night belongs to the day it ends on: 6pm the previous day to noon. Sleep outside
that window (afternoon naps) is ignored.

**Overlapping sources.** When an iPhone and a Watch both record the same night, the source with
stage data wins wherever they overlap; the other source only fills time the first did not
cover. No minute is counted twice.

**Sleep score (0–100).** Original to this app; documented in `SleepScore.swift`.

- Duration, 50 pts: linear up to 8 hours, capped.
- Restorative share, 30 pts: (deep + REM) ÷ time asleep, full marks at 35% or more.
- Consistency, 20 pts: standard deviation of bedtime over the last 7 nights; full marks at
  30 min or less, zero at 120 min or more. Fewer than 7 nights: a neutral 10.

**Recovery score (0–100).** Original to this app; documented in `RecoveryScore.swift`. It is
not an Apple number: Apple publishes no recovery formula. It follows the approach used in HRV
research, which judges each reading against the person's own rolling baseline.

- HRV, 50%: today's ln(HRV) against the mean and standard deviation of your earlier days.
- Resting heart rate, 25%: the same, where lower is better.
- Sleep, 25%: last night's sleep score.
- Each heart reading is placed on a 0–1 scale: 0 at two standard deviations worse than your
  mean, ⅔ at your mean, 1 at one standard deviation better. A normal day after a perfect night
  scores 75.
- A part is neutral (⅔) when today's value is missing or there are fewer than 7 baseline days.
  With neither HRV nor resting heart rate there is no score.

**Strain (points, no upper limit).** Documented in `Strain.swift`. This is Edwards' summated
heart-rate-zone method (1993), a published training-load measure: each minute scores 0 to 5
points by its share of maximum heart rate (below 50%: 0; then one more point per 10%). Maximum
heart rate is estimated from age with Tanaka et al. (2001): 208 − 0.7 × age.

- Heart rate is averaged over 5-minute buckets before scoring, so short spikes are smoothed.
- The age-based maximum can be off by 10 beats or more for an individual, so read strain
  against your own average, not as an absolute.
- No date of birth in Health means no strain.

Neither score is medical advice.

**Accessibility.** Dynamic Type throughout (rows stack when text no longer fits, the ring and
charts scale). The ring, the stage bar and every chart are single VoiceOver elements that
summarise the data in words. All text uses the primary label colour, and the accent colour has
light and dark variants chosen for at least 4.5:1. Dark mode follows the system.

## Tests

`SomnusTests` (Swift Testing): sleep score (perfect night, short night, no REM or deep, fewer
than 7 nights, inconsistent bedtimes, the linear middle), night windowing, source
de-duplication, mock determinism, display rounding, recovery score (normal day, best, worst,
short baseline, missing readings, steady baseline), strain (zones, points, age formula), and
the view model (activity without
sleep, no data, authorisation failure). `SomnusUITests` has three launch smoke tests, one per
state; the connected test walks all three tabs and attaches Trends and Activity screenshots to
the test report. Run with ⌘U on an iPhone simulator, or from the command line:

```bash
xcodebuild test -project Somnus.xcodeproj -scheme Somnus -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Screenshots

In `Screenshots/`, taken on iPhone simulators with mock data: `onboarding.png`,
`last-night.png`, `last-night-dark.png`, `activity.png`, `trends-7-days.png`,
`trends-30-days.png`, `trends-steps.png`, `trends-strain.png`, `recovery.png`,
`empty-state.png`.

## Not built

- Accounts, cloud sync, any backend
- AI insights or coaching
- Import from third-party devices (only what they write to Apple Health)
- Apple Watch app, widgets, notifications, subscriptions
- Night-by-night history or a detail view for past nights
- Background refresh: data loads when the tabs first appear; there is no pull to refresh
- A step goal you can change: it is fixed at 10,000
- A measured maximum heart rate or your own heart-rate zones: strain uses the age estimate
- Recovery history or a recovery trend chart: only the latest score is shown
- Workouts, distance, floors, stand hours, or activity for any day but today (Trends shows
  only the daily step totals)
- Localisation beyond English, and dark or tinted app icon variants
- A privacy policy, which App Review needs before external TestFlight testers or the App Store

## Known limits

- The unselected tab bar item and the segmented control use system colours, which are not
  guaranteed to reach 4.5:1.
- Bedtime consistency compares clock offsets from midnight; a daylight-saving change shifts one
  night by an hour.
