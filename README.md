# Agentic Watch

A free, open-source Apple Watch + iPhone app. The watch records every sensor
it can during a session. On the iPhone, you ask an AI agent the question you
care about, and it builds the analysis for you. One app instead of one app
per sport.

**Status:** milestone M1 (raw recorder on the watch). Data stays on the watch for now; transfer comes in M2.

## Targets

| | |
| --- | --- |
| Watch | Apple Watch Series 8, watchOS 26 |
| Phone | iOS 26 |
| Tools | Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) |

## Layout

```
Apps/Phone      iPhone app (SwiftUI)
Apps/Watch      Watch app (SwiftUI, single target)
Apps/Shared     Code used by both apps (permissions, device checks)
Packages/Core   Pure Swift logic, testable on any platform
Config          Build settings, signing, generated Info.plists
project.yml     XcodeGen spec (the .xcodeproj is generated, not committed)
```

## Build

```sh
brew install xcodegen
xcodegen generate
open AgenticWatch.xcodeproj
```

Run the Core tests without Xcode:

```sh
swift test --package-path Packages/Core
```

To install on your own iPhone and watch (a free Apple Account is enough), see [docs/setup.md](docs/setup.md).

## Roadmap

| Milestone | Goal |
| --- | --- |
| M0 | Project skeleton, permissions, CI |
| M1 | Raw recorder: 800 Hz accel, 200 Hz motion, heart rate, GPS, barometer |
| M2 | Transfer to iPhone, export CSV/Parquet, Apple Health |
| M3 | Metric catalog and default analyses (football, basketball, free session) |
| M4 | Agent that turns a question into an analysis |
| M5 | Live values, complications, widgets, Siri |
| M6 | Public TestFlight beta |

## License

[MIT](LICENSE)
