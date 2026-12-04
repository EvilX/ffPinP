<img src="Resources/AppIcon-preview.png" alt="" width="96" height="96">

# FFPiP

**macOS menu bar utility** that makes Firefox's Picture-in-Picture window behave like the system (Safari) one.

[![Sponsor](https://img.shields.io/github/sponsors/EvilX?label=Sponsor&logo=GitHub&color=ea4aaa)](https://github.com/sponsors/EvilX)

[Latest release](https://github.com/EvilX/ffPinP/releases/latest) · [Русская версия](README.ru.md)

Firefox on macOS draws its own PiP window instead of using the system one, so it does not snap to screen corners and cannot be tucked behind the screen edge. FFPiP leaves the window itself to Firefox and only moves it, through the Accessibility API. No browser extension is needed.

## Features

- **Snaps** the PiP window to the nearest screen corner when you release it, with a short animation
- **Throwing**: a window released while moving continues in that direction and lands in the corner it was thrown towards
- Keeps the window in its corner when it is resized, by you or by Firefox (e.g. a video with a different aspect ratio)
- Adjustable **margin** from the screen edges; the Dock and the menu bar are respected
- **Stashing**: drag the window past the left or right screen edge and it hides there, leaving a blurred pull tab with a chevron; click the tab to bring the window back
- Works across displays: the window snaps on the display it is released on, and can only be stashed behind an edge that has no other display next to it
- Leaves a full-screen PiP window alone
- Brings stashed windows back when you disable FFPiP or quit it
- Menu in English and Russian

The PiP window is recognised as the browser's "always on top" window, so detection does not depend on the interface language.

Tested with Firefox. Firefox Developer Edition and Nightly, Zen, LibreWolf, Waterfox and Tor Browser are also watched, but have not been tested.

## Limitations

- This is not the system PiP: the look of the window and its controls remain Firefox's. Only the behaviour is matched.
- The default margin (20 pt) was chosen by eye, not measured against Safari.
- A stashed window keeps a narrow strip on screen, covered by the pull tab. The tab cannot be dragged up or down.

## Requirements

- macOS 13 or later
- Apple silicon or Intel Mac (release builds are universal)
- To build from source: Xcode Command Line Tools (`xcode-select --install`); full Xcode is not needed

## Installation

Download `FFPiP.zip` from the [latest release](https://github.com/EvilX/ffPinP/releases/latest), unpack it and move `FFPiP.app` to Applications:

```bash
curl -LO https://github.com/EvilX/ffPinP/releases/latest/download/FFPiP.zip
ditto -x -k FFPiP.zip /Applications/
xattr -dr com.apple.quarantine /Applications/FFPiP.app
open /Applications/FFPiP.app
```

The app is not notarized by Apple, so macOS refuses to open a downloaded copy until the quarantine mark is removed; that is what the `xattr` line does. Without it, try to open the app once, then allow it in System Settings → Privacy & Security → Open Anyway.

Or build from source:

```bash
git clone https://github.com/EvilX/ffPinP.git
cd ffPinP
./build.sh
cp -R build/FFPiP.app /Applications/
open /Applications/FFPiP.app
```

On first launch macOS asks for **Accessibility** access (System Settings → Privacy & Security → Accessibility). FFPiP starts working as soon as access is granted; no restart is needed.

The app is signed ad hoc, so macOS treats every build as a different app: after updating or rebuilding, remove the old FFPiP entry from the Accessibility list and grant access again.

## Usage

FFPiP has no Dock icon and no window; it lives in the menu bar. Hold Cmd and drag the icon to move it; the position is remembered.

| Menu item | Description | Default |
|-----------|-------------|---------|
| Enabled | Turn snapping and stashing on or off; turning it off brings stashed windows back | On |
| Margin from Edges | Distance from the screen edges: 8, 12, 16, 20, 24 or 32 pt | 20 pt |
| Launch at Login | Start FFPiP when you log in | Off |
| About FFPiP | Show the version and a link to the project page | |
| Quit FFPiP | Quit FFPiP | |

The menu is available in English and Russian and follows the system language. If Accessibility access is missing, the menu also shows an item that opens the right pane of System Settings.

The width of the strip a stashed window leaves on screen has no menu item:

```bash
defaults write local.ffpip strip -float 28
```

## Development

```bash
./build.sh                                        # builds build/FFPiP.app
./build/FFPiP.app/Contents/MacOS/FFPiP --verbose  # run with logging to the terminal
```

Started from a terminal like this, FFPiP uses the terminal's Accessibility permission, so nothing has to be granted again after each rebuild. `--verbose` logs which windows are tracked and where each one is moved.

There are no automated tests. Behaviour has to be checked by hand with a real PiP window: release in each quadrant, throw, resize, stash on both sides, restore, and repeat on a second display.

The icon is drawn in code. To change it, edit `tools/make-icon.swift` and run:

```bash
./tools/make-icon.sh   # rewrites Resources/AppIcon.icns and AppIcon-preview.png
./build.sh
```

GitHub Actions builds the universal app on every push and pull request, checks the bundle and the translations, and keeps `FFPiP.zip` as a workflow artifact. The same archive can be built locally:

```bash
./package.sh   # universal build/FFPiP.app and dist/FFPiP.zip
```

To publish a release, set `VERSION` in `build.sh`, commit, and push a matching tag:

```bash
git tag v1.1 && git push origin v1.1
```

The workflow checks that the tag matches `build.sh` and creates a GitHub release with `FFPiP.zip` attached.

## Adding a new translation

1. Copy `Resources/en.lproj` to `Resources/<lang>.lproj` (e.g. `de.lproj`)
2. Translate the values in `Localizable.strings`
3. Add the language code to `CFBundleLocalizations` in `build.sh` and run `./build.sh`

## Project structure

```
├── Sources/
│   ├── main.swift           App entry point, menu bar item and menu
│   ├── PiPController.swift  Window discovery, snapping, stashing, animation, settings
│   ├── Geometry.swift       Screens, corners and stash positions (pure calculations)
│   └── StashTab.swift       Pull tab shown over a stashed window
├── Resources/
│   ├── en.lproj/, ru.lproj/ Menu strings (Localizable.strings)
│   ├── AppIcon.icns         App icon (generated)
│   └── AppIcon-preview.png  512×512 preview of the icon (generated)
├── tools/
│   ├── make-icon.swift      Draws the icon
│   └── make-icon.sh         Regenerates the files in Resources/
├── build.sh                 Builds and signs build/FFPiP.app; holds the version
├── package.sh               Universal build packed into dist/FFPiP.zip
├── .github/workflows/       CI: build, checks, releases
└── AGENTS.md                Notes for AI coding agents
```
