# DisplaySedo

A free macOS menu bar app that unlocks HiDPI ("Retina") resolutions on external
displays and routes the keyboard brightness keys to whichever display the cursor
is on.

Built for macOS 26 (Tahoe) on Apple Silicon.

## Features

- **HiDPI on any external display** — creates a hidden virtual display, attaches
  it as a mirror slave to the physical display, which unlocks the full set of
  scaled HiDPI modes (including high refresh rates). Switching resolution
  afterwards is a plain mode change, so it is instant.
- **Per-display brightness** — hardware DDC/CI when the monitor accepts it,
  gamma-based software dimming otherwise. The built-in display keeps using the
  system brightness API.
- **Brightness keys that follow the cursor** — macOS 26 consumes the brightness
  keys before any event tap, so the app remaps them at the HID layer
  (`hidutil`) and handles them itself: external display under the cursor gets
  the app's brightness, the built-in display gets the system's.
- **Native-looking HUD** — drawn with `NSGlassEffectView` (the system Liquid
  Glass view) because the Tahoe on-screen display cannot be driven by
  third-party apps.
- Preferences persist per display and are re-applied on reconnect; everything is
  restored when the app quits.

## Requirements

- macOS 26 or later, Apple Silicon
- Accessibility permission (for the brightness keys)

## Build

The Xcode project is generated, not committed:

```sh
brew install xcodegen
xcodegen generate
xcodebuild build -project DisplaySedo.xcodeproj -scheme DisplaySedo -configuration Release
```

Run the tests with:

```sh
xcodebuild test -project DisplaySedo.xcodeproj -scheme DisplaySedo -destination 'platform=macOS'
```

## Architecture

```
UI (SwiftUI)          MenuBarView, BrightnessOSDView
Controllers           HiDPIController, BrightnessController
Services              DisplayService, VirtualDisplayService, BrightnessService,
                      SystemBrightness, MediaKeyMonitor, KeyRemapService, OSDService
Pure logic            ModeSelection, BrightnessMath, CursorRouting
Persistence           PreferenceStore (UserDefaults)
```

Controllers own the decisions and are fully unit-tested against fake services;
the services are thin wrappers over CoreGraphics, IOKit and a few private
frameworks. All private API use is confined to `Support/PrivateAPIs.h` and the
services that import it.

## Notes

- The app is unsigned by default; macOS invalidates the Accessibility grant on
  every reinstall, so the permission has to be re-granted after replacing the
  bundle.
- The brightness key remapping is removed when the app quits and can be turned
  off from the panel.
- The user-facing strings are Turkish.
