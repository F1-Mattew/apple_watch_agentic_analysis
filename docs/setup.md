# Install on your iPhone and Apple Watch

You need a Mac with Xcode 26 or later. **A free Apple Account is enough**,
no paid Apple Developer Program needed.

## Free vs paid account

Everything the app uses works with a free account (Xcode "Personal Team"):
HealthKit, workout sessions, background modes, motion sensors at 800 / 200 Hz,
GPS, barometer and Watch ↔ iPhone transfer. See Apple's
[watchOS capabilities table](https://developer.apple.com/help/account/reference/supported-capabilities-watchos/),
column "Apple Developer".

Limits of the free account:

| Limit | What it means here |
| --- | --- |
| Apps expire after 7 days | Plug in and press Run again once a week. Recorded sessions are kept as long as you don't delete the app. |
| 3 apps per device | The iPhone app with its watch app counts as one. |
| 10 App IDs per 7 days | This project uses 2. Don't change `BUNDLE_ID_PREFIX` too often. |
| 3 devices | iPhone + watch = 2. |
| No TestFlight, push, iCloud, Siri entitlement | Not needed before the public beta (M6). |

The paid program ($99/year) is only needed later, for TestFlight.

## 1. Add your Apple Account to Xcode

1. Xcode > Settings > Accounts > **+** > Apple Account, and sign in.
2. Select your account, then **Manage Certificates** > **+** > **Apple Development**.

Find your Personal Team ID:

```sh
security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject
```

The team ID is the 10-character value after `OU=`.

## 2. Set your team

```sh
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Edit `Config/Local.xcconfig`:

- `DEVELOPMENT_TEAM`: your team ID from step 1.
- `BUNDLE_ID_PREFIX`: something unique to you, e.g. `com.yourname`.
  Bundle IDs are global, so two people can't use the same one.

## 3. Generate and open the project

```sh
brew install xcodegen
xcodegen generate
open AgenticWatch.xcodeproj
```

Run `xcodegen generate` again after pulling changes to `project.yml`.
Don't set the team in Xcode's UI: it is lost on the next generate. Use `Local.xcconfig`.

## 4. Prepare the devices

- iPhone: plug it into the Mac, tap **Trust**. Then Settings > Privacy & Security > Developer Mode > On (restart).
- Watch (watchOS 26): it pairs with the Mac through the iPhone.
  1. Keep the watch on your wrist. Unlock the watch **and** the iPhone.
  2. Plug in the iPhone. Tap **Trust** on the watch when it asks.
  3. Check that `xcrun devicectl list devices` lists the watch.
  4. On the watch: Settings > Privacy & Security > Developer Mode > On (restart).
     This option only appears once the Mac has found the watch.

## 5. Run

1. Select the `PhoneApp` scheme and your iPhone, then Run. The watch app is embedded.
2. Select the `WatchApp` scheme and your watch, then Run.
3. First launch only: on the iPhone, Settings > General > VPN & Device Management >
   your Apple Account > **Trust**.
4. On each device tap **Allow access** and accept Health, Motion and Location.

M0 is done when both apps open and show all three permissions as granted.
On a Series 8 the watch screen should show **Accelerometer 800 Hz** and
**Device motion 200 Hz**.

## Without any device

Both apps run in the Simulator with no account at all: pick an iPhone
simulator paired with a watch simulator and press Run. Useful for the screens,
but the simulator has no real sensors, so recordings stay empty.

## Troubleshooting

- **"The maximum number of apps for free development profiles has been reached"**:
  delete another app you installed from Xcode, then Run again.
- **App won't open after a week**: the free profile expired. Plug in and Run again.
- **Watch not listed, or no Developer Mode on it**: unlock both devices, unplug the
  iPhone for 10 seconds and plug it back in. If you just tapped **Trust** on the watch,
  do it once more: the Mac seems to ask the watch only once per connection.
  Seen with Xcode 27.3 and a Series 8 on watchOS 26.6.
- **Watch app stuck on "Installing"**: restart the watch and the iPhone, then Run the `WatchApp` scheme directly.

## 6. Record a session (M1)

1. On the watch, pick an activity, tap the mode to change it, then **Start**.
2. Swipe left for **Mark** and **Annotate** (dictate or type a note), right for **End**.
3. After the session, open **Sessions** to see size, MB per hour,
   battery % per hour and gaps for each stream.

M1 is done when 1 h of football records with 0 gaps, with battery and
volume noted for each capture mode.

## 7. Get sessions on the iPhone (M2)

1. Keep the iPhone app installed. Sessions arrive by themselves after **End**
   (faster when the watch is on its charger).
2. In the iPhone app, a check mark means the session is complete.
3. Open it and tap **Export CSV + Parquet**, then **Share** (AirDrop to your Mac)
   or find the files in the Files app.

M2 is done when 10 sessions arrive without loss and open in a notebook.

## 8. Session report (M3)

- Football: on the watch, **Set field** and tap the 4 corners in order around
  the pitch (the watch remembers the last field). Optional; without it the heat
  map uses the area you covered.
- Add a mark with the note "half" at half time to split the halves exactly.
- On the iPhone, open a session > **Report**.

## 9. Ask the agent (M4)

1. Create an API key at [console.anthropic.com](https://console.anthropic.com/settings/keys)
   (usage is billed to your account, a few cents per question).
2. On the iPhone: **Settings** (gear) > **Agent**, paste the key. It stays in the Keychain.
3. Open a session > **Ask the agent**, type or dictate a question, then
   **Keep this card** to add the answer to the report.

See [agent.md](agent.md) for how it works and the M4 test questions.

## 10. Live values, complication and Siri (M5)

- **Live values**: on the watch, open an activity > **Live values**. Pick up to 4
  values (time, heart rate, distance, speed, sprints, jumps...), a heart rate alert
  and whether to tap on each sprint or jump. They show on the middle page while recording.
- **Start complication**: long press the watch face > **Edit** > Complications, pick
  **Agentic** (one per activity). It also works in the Smart Stack. One tap starts the
  session with the last mode used for that activity.
- **Siri**: "Start football with Agentic", "Mark with Agentic", "End session with Agentic".
  The phrases are in English for now.

The widget is a third App ID for the free account (limit 10 new App IDs per week).

M5 is done when a session is started, followed and ended in 3 gestures:
tap the complication, swipe to **End**, tap.

## 11. Sensor charts

On the iPhone, open a session > **Sensor charts**: heart rate, speed, acceleration,
movement intensity, wrist rotation, altitude, compass and battery over time, for every
sensor that was recorded. Marks show as orange dashed lines. Motion charts show the
peaks of each time slice, so short efforts stay visible.

## 12. Snowboard

On the watch, pick **Snowboard** > **Start** once, and leave it on all day.

- **Lifts pause by themselves**: after a 20 m climb, motion and GPS stop. They start
  again after 8 m of descent. The watch taps each time.
- **Pause / Resume**: swipe right, for lunch or a break. If you forget to resume,
  the next descent does it.
- On the lift, the middle page shows the last run: descent, top speed, time, air.
- **End** asks to confirm. If the app stops before that, the session is saved
  and sent the next time it opens.
- Report: runs, descent, speed and time per run, time on lifts, jumps (approximate).
