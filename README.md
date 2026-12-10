# scrollflip

**Inverted scrolling for your mouse, natural scrolling for your trackpad**, at
the same time, on macOS.

macOS has a single scroll-direction setting. The toggle appears under both Mouse
and Trackpad, but it's the same switch, so you can't have both feel right.
`scrollflip` fixes that: leave **Natural scrolling** on for the trackpad, and this
tiny (~75 lines of Swift) background program flips mouse-wheel events back to
the traditional direction before they reach your apps.

- Works with a mouse and trackpad both connected, switching between them freely.
  Each scroll event is judged on its own, with no "current mode" to get stuck in.
- Nothing to do when the mouse disconnects: the trackpad is already natural.
- No menu bar icon, no settings. ~8 MB of memory, ~0.1 ms added per scroll event.

## Install

Requires macOS and the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/Harley-L/scrollflip.git
cd scrollflip
./install.sh
```

Then turn on **ScrollFlip** in **System Settings → Privacy & Security →
Accessibility** (the installer opens it for you). It starts working within
2 seconds. After that it runs at every login, and launchd restarts it if it ever
exits. No `sudo` needed.

Also make sure **System Settings → Trackpad → Scroll & Zoom → Natural scrolling**
is **on**. The installer tells you if it isn't.

## Uninstall

```sh
./uninstall.sh
```

## Check it's running

```sh
launchctl print gui/$(id -u)/local.scrollflip | grep state
cat ~/Library/Logs/scrollflip.log   # "scrollflip: running" once permission is granted
```

## What gets installed

| Path | Purpose |
|---|---|
| `~/Applications/ScrollFlip.app` | The compiled program (an app bundle so it shows by name in Accessibility) |
| `~/Library/LaunchAgents/local.scrollflip.plist` | Starts it at login, keeps it alive |
| `~/Library/Logs/scrollflip.log` | Status and error log |

## How it works

A Core Graphics event tap sees every scroll event. Trackpads send *continuous*
scroll events with gesture phases (began / changed / momentum); a notched mouse
wheel sends discrete line events with no phase. Discrete, phase-less events get
their deltas negated; everything else passes through untouched.

## Notes

- **Rebuilding asks for permission again.** The app is ad-hoc signed, and macOS
  ties the Accessibility grant to the exact build. `install.sh` clears the stale
  entry automatically when the build changed, so you just flip the switch once more.
- **Smooth-scrolling mice** (Apple Magic Mouse, Logitech free-spin wheels in
  smooth mode) send continuous, trackpad-like events, so they'd be left natural.
  `scrollflip` is meant for regular notched-wheel mice.
- `test/` contains the harness used to verify it: `probe.swift` speaks gesture
  prompts (mouse, trackpad, mouse off, reconnect) and grades the final scroll
  direction apps receive; `latency.swift` measures added delay with synthetic
  events. Both need Input Monitoring (and `latency` Accessibility) for your terminal.
  On a Bluetooth wheel mouse + built-in trackpad, scrollflip passed 5/5 phases.
- Same idea as [Scroll Reverser](https://github.com/pilotmoon/Scroll-Reverser)
  and [LinearMouse](https://github.com/linearmouse/linearmouse), minus the UI.

## License

MIT
