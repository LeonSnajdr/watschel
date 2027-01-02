# Watschel 1.0: plan

Native macOS desktop pet: a pixel duck family that lives on window edges. A gift, due 2027-01-10. Cute, never annoying. Design spec: `docs/mockups.html`, clothes and menus: `docs/clothes-mockup.html`, touching and sleeping: `docs/touch-mockup.html`, snow: `docs/snow-mockup.html`.

## Constraints

- macOS 15+ (`defaultLaunchBehavior`), Swift 6 toolchain, SwiftUI + AppKit. No Apple Developer account, so the app is ad-hoc signed.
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
  Sprites.swift          pixel grids, poses, colours
  Clothes.swift          pieces, seasons, outfits
  HSV.swift              colour mixing
  DayPhase.swift         which day or night it is, how sleepy the ducks are
  Occasion.swift         special days of the user, New Year's Eve
  Snow.swift             snow on windows, in columns, flake by flake
  SnowHeap.swift         rises below a slow mouse, what can be grabbed
  Platforms.swift        visible top edges from the window list
  Foresight.swift        where a moving window will be in the next picture, and which ones are warped
  Body.swift             position on a platform, falling, riding along
  World.swift            ducks, bread, tick(dt)
  Duck.swift             what a duck does, its pose
  Feel.swift             how it looks meanwhile: springs for squashing, leaning, swinging, hopping
  Touch.swift            stroking, clicking, waking by tapping
  Tipping.swift          on the back for joy, drawn with all clothes
  Sleeping.swift         who wants to sleep, falling asleep, waking up
  Cuddling.swift         chicks close to mama in the evening
  Playing.swift          cake, ducks that build a snowman and throw snowballs
  Snowballs.swift        balls of snow for the mouse: rolling, throwing, stacking, bursting, hitting ducks
  Acting.swift           things to try out in the developer window
Sources/Watschel/
  WatschelApp.swift      @main, windows, opening shared clothes
  Menus.swift            status and context menu with round buttons
  Draft.swift            piece being painted, survives quitting
  SharedPiece.swift      .watschel file for sharing a piece
  Weather.swift          snow, petals, leaves, butterflies, confetti, fireworks
  SnowLayer.swift        shows the snow on windows, lets the mouse grab it
  Ticker.swift           the timer, in step with the display when it is fast
  BurstPanel.swift       snow and confetti that fly up once, hearts that rise
  Clock.swift            the time, `-now 2026-12-31T23:50` starts the app at another one
  AppModel.swift         settings (UserDefaults), timer, connects world and panels
  WindowList.swift       CGWindowListCopyWindowInfo -> windows, full-screen apps
  SpritePanel.swift      small transparent NSPanel per duck/bread, mouse and right-click
  SpriteImages.swift     pixel grids -> CGImage
  Sounds.swift
  Updater.swift          Sparkle with our own window
  Views/                 Wardrobe with paint mode, colour field, Settings, Welcome, Update, Developer, glass controls
Tests/WatschelCoreTests/
```

## Key decisions

1. **One small panel per duck instead of a full-screen overlay.** Clicks outside ducks need no handling, multi-display works for free, no SpriteKit.
2. **Platforms = visible parts of window top edges plus the top of the Dock and the bottom of the screen beside it.** Windows come front to back, parts covered by a window in front are removed. macOS does not tell how wide the Dock is without permission, so it is estimated from its height and the number of tiles, rather too narrow than too wide.
3. **A standing duck stores window id + x offset.** Window moves: duck moves along. Window gone or edge covered: duck falls and flutters to the next platform below.
4. **Three separate things per duck:** what it does (`Duck.State`), how it looks (`Feel`, goes on in every state, so nothing jumps) and whether it wants to sleep (`Bed`, with deadlines in real time). Random choice with a seeded generator, so tests are deterministic.
5. **Chicks** follow mama with a gap if on the same platform. Otherwise they wander on their own, and hop to mama when called or after a while.
6. **Bread** falls to a platform, ducks on that platform run to it, the first one eats it. It lands near mama, at most 6 pieces, and wakes sleeping ducks. Uneaten after 30 s: it disappears.
7. **One timer.** 60 Hz while a duck or a ball is touched or still swings, 30 Hz while something moves, 10 Hz while all ducks rest, 1 Hz while they are covered, none while the display is off or another user is active. The window list is read at most 10 times a second, on every tick only while a window moves. Edges are only built again when windows change. Weather runs at about 15 frames a second and stops in Low Power Mode. While a window moves it runs as often as the display, reads the window list every time and looks one picture ahead, otherwise everything lags behind. That is wrong whenever the window turns, and nothing can change that: macOS shows a dragged window one picture earlier than what others put on it, however often they move. So the snow goes behind the window while it moves, reaches further down, sinks a bit when it goes up and down, and stays away from the ends. Mouse buttons are watched (no permission needed) to notice that in time. A window whose width is animated while it sinks, or right after it appeared, goes into the Dock or comes out: nobody stands on it, and its snow falls down, as if it was closed.
8. **Full screen:** panels join all spaces, so they would also show up there. The Dock puts a surface right above the desktop picture behind full-screen apps; on those screens ducks and weather are ordered out unless the user turns hiding off.
9. **Updates:** Sparkle 2, EdDSA signed, GitHub Releases + appcast. Own window instead of Sparkle's. A `v*` tag builds and publishes the release.
10. **Night sleep** comes from the clock. Woken ducks stay up for two minutes after the last touch, by day until told otherwise. Stroking never wakes, three taps do, and so does a fall of 250 pt.
11. **Clothes** are 14×16 cells placed relative to the head, so one drawing fits every pose, mama and chicks. Two slots, head and neck. Each duck wears the season's clothes unless something else is chosen. Shared files are validated before they are added.
12. **Seasons** follow the calendar month. Weather is one click-through panel per screen moved by Core Animation, off with Reduce Motion. `-month 4` as launch argument shows another month.
13. **Glass:** `glassEffect` on macOS 26 and newer, plain round shapes before. Controls keep their place, hovering and morphing only change the drawing.
14. **Special days** live only in the settings of the Mac. They replace the hat and the weather, and mama gets a cake or flowers. On New Year's Eve the night begins at 1:00.
15. **Snow on windows** needs no permission: the mouse position is read while the loop runs, windows can still be moved and resized because snow only takes clicks from 3 pt above the edge. A transparent panel only lets clicks through its gaps with one layer per piece. None beside the Dock, whose width is unknown, and none on the round corners of windows. It starts empty everywhere and is full after about 15 minutes. It rides along when a window moves, only a strong jerk shakes off up to a third, and the mouse never wipes it away. A slow mouse makes a heap rise, because the lowest points belong to the window. A double click is noticed by our own clock, so that a single one works at once. Ducks build a snowman every few hours or from the menu, if there is enough snow. A finished one becomes three ordinary balls. At most 12 balls, loose ones melt after 10 minutes, snowmen after 30.
16. **Never set `ignoresMouseEvents` to false** on a transparent panel: macOS then keeps clicks on transparent pixels, too.
17. **Developer window:** five clicks on the version in the settings. Overrides live in `Tryout` and `Clock`, never in the settings, and end with the app.

## Milestones

1. Core + tests. Done.
2. App layer, sounds, icon, build script, CI. Done; walking, riding, petting, dragging, feeding, menus checked with screenshots on a macOS 26 runner.
3. Manual test on a Mac, install rehearsal on the target macOS 27.
4. Sparkle, release workflow, DMG. Done, 1.0.0 released on 2027-01-01; update from 0.9.0 through GitHub checked on macOS 26, DMG also on 15.

## Not in 1.0

Pond, notes, rainy days, localisation (German only), analytics, plugin systems, protocols with a single implementation.

## Risks

- Ad-hoc signed Sparkle updates on macOS 27: test first in milestone 4. Fallback: link to the release page.
- Stage Manager, Mission Control and multi-display coordinates: check by hand on the Mac.
- Also unverified: login item with ad-hoc signing.
