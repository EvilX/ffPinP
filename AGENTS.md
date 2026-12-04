# AGENTS.md

Guidance for AI coding agents working on this repository.

## Project

FFPiP (`local.ffpip`) is a macOS 13+ menu bar app (no Dock icon, `LSUIElement`) that makes
Firefox's Picture-in-Picture window behave like the system PiP: snap to screen corners with a
margin, throw towards a corner, stash behind the left/right screen edge with a pull tab. It does
not replace Firefox's window; it only moves it through the Accessibility API. Plain Swift and
AppKit, built with `swiftc` from the Command Line Tools: no Xcode project, no SwiftPM, no
dependencies, no browser extension.

## Layout

- `Sources/main.swift` — `AppDelegate`: status item, menu (rebuilt in `menuNeedsUpdate`),
  Accessibility prompt, launch at login via `SMAppService`, standard About panel.
- `Sources/PiPController.swift` — `Settings` (UserDefaults: `enabled`, `margin`, `strip`),
  `log()` (only with `--verbose`), `Tracked` (one PiP window: AX element, stash side, animation
  timer, rest frame, pull tab) and `PiPController` (discovery, `settle()`, `animate()`).
- `Sources/Geometry.swift` — pure calculations: screens, nearest corner, stash position,
  whether an edge can be stashed behind.
- `Sources/StashTab.swift` — borderless non-activating panel drawn over the visible strip of a
  stashed window.
- `tools/make-icon.swift`, `tools/make-icon.sh` — draw the app icon and regenerate
  `Resources/AppIcon.icns` and `Resources/AppIcon-preview.png` (both generated, both kept in
  the repository).
- `Resources/en.lproj`, `Resources/ru.lproj` — `Localizable.strings` with the menu strings;
  the languages are also listed in `CFBundleLocalizations` in `build.sh`.
- `build.sh` — compiles `Sources/*.swift`, writes `Info.plist` inline, copies the icon and `.lproj`
  folders, signs ad hoc, produces
  `build/FFPiP.app`. `ARCHS="arm64 x86_64"` makes it universal.
- `package.sh` — universal build packed into `dist/FFPiP.zip` (the release asset; keep the name,
  the README download link depends on it).
- `.github/workflows/ci.yml` — build and bundle checks on macOS, translation key check, GitHub
  release on `vX.Y` tags. `.github/FUNDING.yml` — sponsor button.

## Commands

```bash
./build.sh                                        # must compile without errors
./build/FFPiP.app/Contents/MacOS/FFPiP --verbose  # run with logging; Ctrl+C to stop
./tools/make-icon.sh                              # only after editing tools/make-icon.swift
./package.sh                                      # what CI runs: universal app + dist/FFPiP.zip
```

There are no automated tests and no linter. Window behaviour can only be checked with a real
Firefox PiP window on screen, which an agent usually cannot open or see: say explicitly what was
and was not verified instead of claiming it works. Running the binary from a terminal uses the
terminal's Accessibility permission; a rebuilt `.app` launched with `open` needs the permission
granted again, because the ad hoc signature changes.

## How it works

- Discovery is polling, not AX notifications: every 0.5 s `scan()` lists on-screen windows with
  `CGWindowListCopyWindowInfo` and keeps those owned by a target browser at the floating window
  level (Firefox's only "always on top" window), at least 100×56 pt. This is language
  independent; do not match on the window title, it is localised.
- The CG window is mapped to its AX element with the private `_AXUIElementGetWindow`.
- A window is settled on global `leftMouseUp` (with the pointer velocity from recent
  `leftMouseDragged` samples) and on each scan while no mouse button is down. `leftMouseDown`
  cancels running animations: never fight the user for the window.
- `restFrame` is the frame the window actually had after the last settle. `settle()` does nothing
  until the frame differs from it. This is what prevents an endless retry loop if the browser
  refuses a position; keep it when changing `settle()` or `finish()`.
- Stashing is allowed only behind an edge with no adjacent display (`Geometry.canStash`),
  otherwise the hidden part would show up on the neighbouring display.
- A window found already hanging over a screen edge is treated as stashed (other Space, app
  restart).

## Conventions

- All geometry is in CG global coordinates: origin at the top-left of the primary display, y
  down. This is what the Accessibility API and CGWindowList use. AppKit rects (bottom-left
  origin) are converted with `Geometry.flip`, only at the AppKit boundary (`NSScreen`,
  `NSEvent.mouseLocation`, panel frames).
- Keep calculations in `Geometry.swift` free of AX and window state, so they stay easy to reason
  about and to test later.
- Anything that moves a window off screen must be undone by `restoreAll()`, which runs on
  disable and on quit.
- Timers go on the main run loop in `.common` mode so they keep firing while a menu is open.
- User-visible strings go through `tr("key")` and must be present in every
  `Resources/*.lproj/Localizable.strings` (currently `en`, `ru`); macOS picks the language.
  Code, comments and log messages are in English.
- 4-space indentation; compiled with `-swift-version 5`.
- New setting: add it to `Settings`, to the menu in `main.swift` if it is user-facing, and to
  the table in both READMEs.
- New target browser: add its bundle identifier to `extraBundleIDs` in `PiPController.swift`
  and to the list in both READMEs.
- Documentation exists in English (`README.md`) and Russian (`README.ru.md`); keep them in sync,
  including the project structure tree.

## Releases

The version is `VERSION` (and `BUILD`) at the top of `build.sh`; it ends up in `Info.plist` and
in the About window. To release: bump `VERSION`, commit, push tag `v<VERSION>`; CI checks that the
tag matches and attaches `FFPiP.zip` to a GitHub release. Do not tag or push without being asked.

## Git

Remote: `git@github.com:EvilX/ffPinP.git`, branch `main`. Do not commit or push without being
asked. `build/` and `dist/` are build output and are ignored.
