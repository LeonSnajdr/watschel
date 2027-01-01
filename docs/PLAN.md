# Watschel 1.0: plan

Native macOS desktop pet: a pixel duck family that lives on window edges. A gift, due 2027-01-10. Cute, never annoying. Design spec: `docs/mockups.html`.

## Constraints

- macOS 14+, Swift 6 toolchain, SwiftUI + AppKit. No Apple Developer account, so the app is ad-hoc signed.
- No Screen Recording or Accessibility permission.
- No private data in the repo. Duck names stay in UserDefaults.
- Development currently happens on Windows. Core logic is tested in Docker (`swift:latest`); the app target can only be compiled on a Mac or macOS CI.

## Structure

SwiftPM package, no `.xcodeproj` (Xcode opens `Package.swift` directly). `build.sh` assembles and ad-hoc signs `Watschel.app`.

```
Package.swift            app target and Sparkle only declared on macOS
build.sh
Resources/               Info.plist, sounds, icon
Sources/WatschelCore/    pure Swift, no AppKit, unit tested
  Sprites.swift          pixel grids and poses
  Platforms.swift        visible top edges from the window list
  Duck.swift             one duck: state and motion
  World.swift            flock, bread, sleep, tick(dt)
Sources/Watschel/
  WatschelApp.swift      @main, MenuBarExtra, Settings
  AppModel.swift         settings (UserDefaults), timer, connects world and panels
  WindowTracker.swift    CGWindowListCopyWindowInfo -> [WindowInfo]
  SpritePanel.swift      small transparent NSPanel per duck/bread, mouse and right-click
  Sounds.swift
  Views/                 Header scene, PillBar, MainMenu, Settings, Welcome
Tests/WatschelCoreTests/
```

## Key decisions

1. **One small panel per duck instead of a full-screen overlay.** Clicks outside ducks need no handling, multi-display works for free, no SpriteKit.
2. **Platforms = visible parts of window top edges plus the bottom of each screen's visible frame (Dock top).** Windows come front to back, parts covered by a window in front are removed.
3. **A standing duck stores window id + x offset.** Window moves: duck moves along. Window gone or edge covered: duck falls and flutters to the next platform below.
4. **Duck states:** walk, sit, sleep, happy, fall, held. Random choice with a seeded generator, so tests are deterministic.
5. **Chicks** follow mama with a gap if on the same platform. Otherwise they wander on their own, and hop to mama when called or after a while.
6. **Bread** falls to a platform, ducks on that platform run to it, the first one eats it. Nothing to eat after 30 s: it disappears.
7. **One timer.** 30 Hz while something moves, 5 Hz when all ducks rest. Window list is read on each tick.
8. **Full screen:** panels join all spaces, without `.fullScreenAuxiliary` unless the user turns hiding off.
9. **Updates:** Sparkle 2, EdDSA signed, GitHub Releases + appcast. Standard window first, the custom window from the mockup once updating is proven to work with ad-hoc signing.

## Milestones

1. Core + tests, mama walks on windows, rides along, falls.
2. Chicks, petting, dragging, bread, sounds.
3. Main menu, settings, welcome window, context menu, night sleep, login item.
4. Sparkle, CI, release workflow, DMG, icon. Needs the GitHub repo and a Mac.

## Not in 1.0

Pond, notes, hats, seasonal events, localisation (German only), analytics, plugin systems, protocols with a single implementation.

## Risks

- Ad-hoc signed Sparkle updates on macOS 27: test early in milestone 4. Fallback: link to the release page.
- Stage Manager, Mission Control and multi-display coordinates: manual test list on the Mac.
