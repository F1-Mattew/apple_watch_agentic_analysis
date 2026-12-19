# Install on your iPhone and Apple Watch

You need a Mac with Xcode 26 or later, and an Apple Developer account
(the paid one is needed for HealthKit and for builds that last more than 7 days).

## 1. Set your team

```sh
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Edit `Config/Local.xcconfig`:

- `DEVELOPMENT_TEAM`: your Team ID (developer.apple.com > Account > Membership details).
- `BUNDLE_ID_PREFIX`: a reverse domain you own, e.g. `com.yourname`.

## 2. Generate and open the project

```sh
brew install xcodegen
xcodegen generate
open AgenticWatch.xcodeproj
```

Run `xcodegen generate` again after pulling changes to `project.yml`.

## 3. Prepare the devices

- iPhone: Settings > Privacy & Security > Developer Mode > On.
- Watch: Settings > Privacy & Security > Developer Mode > On
  (the watch must be paired with the iPhone and connected to the Mac's Wi-Fi).

## 4. Run

1. Select the `PhoneApp` scheme and your iPhone, then Run. The watch app is embedded.
2. Select the `WatchApp` scheme and your watch, then Run.
3. On each device tap **Allow access** and accept Health, Motion and Location.

M0 is done when both apps open and show all three permissions as granted.
On a Series 8 the watch screen should show **Accelerometer 800 Hz** and
**Device motion 200 Hz**.

## 5. Record a session (M1)

1. On the watch, pick an activity, tap the mode to change it, then **Start**.
2. Swipe left for **Mark**, right for **End**.
3. After the session, open **Sessions** to see size, MB per hour,
   battery % per hour and gaps for each stream.

M1 is done when 1 h of football records with 0 gaps, with battery and
volume noted for each capture mode.
