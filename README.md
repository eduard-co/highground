# Highground

A native iOS app that tracks Dota 2 performance and gives AI coaching on your
matches. See [PLAN.md](PLAN.md) for the plan and [docs/](docs) for specs.

Not affiliated with or endorsed by Valve Corporation.

## Requirements

- Xcode 27, iOS 27 SDK

## Layout

- `Highground/`: the SwiftUI app target
- `HighgroundTests/`: app tests
- `HighgroundCore/`: pure-Swift package with the models, OpenDota client,
  stats engine, trends and the `Coach` protocol
- `docs/`: architecture and coach spec

## Build configurations

| | Debug | Release |
|---|---|---|
| Used by | Run, Test, Analyze | Archive, Profile |
| Bundle ID | `com.eduardco.Highground.debug` | `com.eduardco.Highground` |
| Home screen name | Highground Dev | Highground |
| Optimization | none (`-Onone`), `DEBUG` flag set | optimized, whole module |
| Debug symbols | dwarf | dSYM |

The two bundle IDs let the dev build and the TestFlight/App Store build sit on
the same phone side by side. Use `#if DEBUG` for debug-only code.

## Build and test

Open `Highground.xcodeproj` and run the `Highground` scheme, or:

```bash
xcodebuild test -project Highground.xcodeproj -scheme Highground -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

Core package tests run on the Mac, no simulator needed:

```bash
swift test --package-path HighgroundCore
```
