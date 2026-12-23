# display-grail

Display Manager for Mac. Display Grail is a menu bar app that changes how a MacBook uses its displays.

## Modes

Click the display icon in the menu bar, then select a mode. While the menu is open, you can also press 1, 2 or 3.

| Key | Mode | Result |
| --- | --- | --- |
| 1 | Both Displays | Both displays are on, in your last arrangement. |
| 2 | External Display Only | The MacBook display is off. |
| 3 | Mirror MacBook to External Display | The MacBook display is the main display. The external display shows a copy. Use this mode to share your screen. |

If you unplug the external display, the MacBook display turns on again.
If you quit the app, the MacBook display also turns on again.

## Install

You need macOS 14 or later and Xcode.

```sh
xcodebuild -scheme DisplayGrail -configuration Release -derivedDataPath .build build
cp -R ".build/Build/Products/Release/Display Grail.app" /Applications/
open "/Applications/Display Grail.app"
```

To change the app, open `DisplayGrail.xcodeproj` in Xcode. Press Command-R to run it.

To start the app at login, add it in System Settings > General > Login Items.

## If the MacBook display stays off

The app must run to turn the display on again. If the app stopped unexpectedly, open it again.
If you cannot see a display, restart the Mac.

## Limits

- macOS has no public function to turn a display off. The app uses a private one, so a macOS update can break this mode.
- If you plug the external display in again, select the mode again.
- Do not use a second display manager at the same time. Both apps can change the same settings.

## Test

```sh
xcodebuild -scheme DisplayGrail -derivedDataPath .build test
```
