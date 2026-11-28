# DOGPAU 🐩

A tiny apricot pixel-art poodle that floats above all your windows on macOS, holding a little slate with a 60-minute timer.

## Installation
1. Download **DOGPAU.app** (or the `.zip`, then double-click it to unzip).
2. Double-click **DOGPAU.app**. The poodle appears on the right edge of your screen.

> **First launch:** the app is not notarized by Apple, so macOS may block it.
> Go to **System Settings → Privacy & Security**, scroll down to DOGPAU and click **Open Anyway**.
> On some macOS versions you can also right-click the app → **Open** → **Open**. You only need to do this once.

## Usage
| Gesture | What happens |
|---|---|
| **Click** (slate shows 60:00) | Starts the 60-minute timer |
| **Click** while running | Pause (the digits blink) |
| **Click** while paused | Resume |
| **Double-click** | Back to 60:00, waiting for your next click |
| **Triple-click** | Quits DOGPAU completely (it won't relaunch at login) |
| **Drag** | Move the poodle anywhere; it remembers its spot |
| **Right-click** | Menu: pause, reset, move back to the right edge, launch at login, quit |

When the 60 minutes are up, the poodle hops and the slate shows 00:00 until you click it. That click resets the slate to 60:00 without starting the timer, and the next click starts it again.

The cursor changes as you go: an open hand on hover, a pointing hand when you press, a closed hand while dragging.

## Data
The timer state and the poodle's position are stored in `~/Library/Application Support/DOGPAU/memoire.json`, created automatically. No permission is requested.

## Uninstall
Triple-click the poodle, then move DOGPAU.app to the Trash.

## Source code
All the code lives in `main.swift` (Swift / AppKit, no dependencies). The poodle, the slate and the app icon are all drawn pixel by pixel by the code itself.

To rebuild (requires the Xcode command line tools):
```bash
./build.sh
```
The rebuilt app is placed on your Desktop.

*A copy of the source code and this README is also bundled inside the app: right-click DOGPAU.app → Show Package Contents → Contents/Resources/Source.*
