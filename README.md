# AppBlock

**Please note, much, if not, the majority of this application was created with the help and assistance of generative AI.**

A macOS app blocker that locks you out of distracting apps for a set amount of time, with no way to end the block early. It's inspired by [SelfControl](https://github.com/SelfControlApp/selfcontrol), but blocks **apps** instead of websites.

Once a block starts, AppBlock keeps closing the blocked apps until the timer runs out. Quitting AppBlock, restarting your Mac, changing the clock, or deleting the block file won't end it.

> **Status:** beta. Built and tested on Apple Silicon. Requires macOS 13 (Ventura) or later.

---

## Features

- **Timed app blocks**: pick apps, pick a duration, start. Blocked apps are closed within about a second of opening.
- **No early exit**: the app has no stop button, and the background helper has no command to end a block.
- **Add to a running block**: you can add more apps or extend the timer during a block, but never remove apps or shorten it.
- **Flexible duration**: use the slider (15 min to 24 hrs in 15-minute steps), or click the duration to type exact hours and minutes.
- **Survives restarts**: the block picks back up when your Mac boots, and time the Mac was shut down still counts toward the block.
- **Clock-tamper resistant**: changing the date or time doesn't shorten a running block.
- **Self-repairing**: if someone deletes or edits the block file, the helper rewrites it within seconds.

---

## Installing

### Requirements
- macOS 13 or later
- Xcode or the Xcode Command Line Tools (`xcode-select --install`)

### Build the app
```bash
git clone https://github.com/jboone81/AppBlockd.git
cd AppBlockd
./build-app.sh
cp -R build/AppBlock.app /Applications/
open /Applications/AppBlock.app
```

### First launch
On first launch AppBlock shows an **Install Helper** screen. Click it and enter your admin password. This installs the background helper (`appblockd`) that enforces blocks. You only have to do this once, or again when an updated app ships a new version of the helper. In that case the button reads **Update Helper**.

---

## Using AppBlock

1. **Edit Blocklist** → **Add Apps…** and choose the apps to block. Your blocklist is saved for next time.
2. Set the duration with the slider, or click the duration (✏️) to type exact hours and minutes.
3. Click **Start Block** and confirm. You'll be asked for your admin password.

While a block is running, the window shows a red stop sign and a countdown:

| Button | What it does |
| --- | --- |
| **Add to Blocklist** | Adds more apps to the running block |
| **Extend Block Timer** | Adds 15 min, 30 min, 1 hr, or 2 hrs |
| **View Blocklist** | Shows which apps are blocked (read-only) |

You can quit AppBlock at any time and the block keeps going. Reopen it to see the countdown.

---

## How it works

AppBlock has two parts:

```
┌──────────────────────┐   writes (admin prompt)   ┌──────────────────────────────────┐
│  AppBlock.app        │ ────────────────────────▶ │ /Library/Application Support/    │
│  (SwiftUI, runs as   │                           │   AppBlock/block.json            │
│   you)               │ ◀──── reads countdown ─── │   AppBlock/request.json          │
└──────────────────────┘                           └──────────────────────────────────┘
                                                                  ▲
                                                                  │ reads / rewrites
                                                   ┌──────────────┴───────────────────┐
                                                   │  appblockd (root launchd daemon) │
                                                   │  kills blocked apps every second │
                                                   └──────────────────────────────────┘
```

### `appblockd`: the background helper
- Installed at `/Library/PrivilegedHelperTools/appblockd` and run by `launchd` as root, from `/Library/LaunchDaemons/com.jboone81.appblockd.plist`.
- `RunAtLoad` starts it at boot, and `KeepAlive` relaunches it immediately if it's killed.
- Every second it lists running processes (`proc_listallpids` / `proc_pidpath`) and sends `SIGKILL` to any process that belongs to a blocked app. Apps are matched by **bundle ID** (e.g. `com.hnc.Discord`), not just by path, so apps that relaunch themselves from another folder are still caught. Discord, for example, runs from `~/Library/Application Support/discord/`.
- When the countdown reaches zero, it deletes the block file and goes idle.

### `AppBlock.app`: the window you use
- Starting a block writes `block.json` through a macOS admin password prompt.
- **Add to Blocklist** and **Extend Block Timer** write a `request.json`. The daemon reads it, applies only changes that make the block stricter (new apps, added time), and deletes it.
- The countdown comes from reading `block.json`, which any user can read, once a second.

### Block file format
```json
{
  "apps": ["/Applications/Discord.app", "/Applications/Steam.app"],
  "remaining": 3600,
  "lastSaved": 1764217200,
  "session": "<boot session UUID>",
  "lastMono": 12345.6
}
```

### Tamper protection
| Bypass attempt | What happens |
| --- | --- |
| Quit AppBlock | Nothing. The daemon enforces the block, not the app. |
| Restart the Mac | The daemon starts at boot and resumes the block. |
| Kill the daemon | `launchd` relaunches it immediately. |
| Change the clock | The countdown uses the monotonic clock, which ignores date changes. |
| Change the clock, then kill the daemon | Within the same boot the daemon uses the monotonic clock to measure the gap, so it isn't fooled. |
| Edit `remaining` in `block.json` | The daemon keeps the real value in memory and overwrites the file every 5 seconds. |
| Delete `block.json` | The daemon rewrites it within a second. |
| Run `uninstall.sh` | It refuses while a block is active. |

### Known limitations
- **Admin users can still get around it.** Anyone with admin rights can remove the daemon manually with `sudo`. For the strongest protection, use a standard (non-admin) account day to day. SelfControl has the same limitation.
- **Changing the clock while the Mac is off** (for example from Recovery Mode) can shorten a block, because time spent shut down is measured with the wall clock. An internet time check is planned.
- Apps are closed right after they open, not stopped from launching, so a blocked app may flash briefly.
- Built with ad-hoc code signing. Other Macs will show an "unidentified developer" warning (right-click → **Open** to get past it).

---

## Project structure

```
AppBlock/
├── Package.swift                     Swift package: appblockd + AppBlockApp targets
├── Sources/
│   ├── appblockd/main.swift          Root daemon that enforces blocks
│   └── AppBlockApp/
│       ├── AppBlockApp.swift         App entry point
│       ├── BlockStore.swift          Block state, admin-prompt writes, helper installer
│       └── Views.swift               Main window, blocklist sheet, stop sign
├── scripts/make-icon.swift           Draws the stop sign into AppIcon.icns
├── com.jboone81.appblockd.plist      launchd config for the daemon
├── build-app.sh                      Builds build/AppBlock.app (with icon and bundled helper)
├── install.sh                        Dev: build and install only the daemon from Terminal
├── uninstall.sh                      Remove the daemon (refuses during a block)
└── start-block.sh                    Dev: start a block from Terminal
```

### Developer commands
```bash
# Build the app (also builds the daemon and icon)
./build-app.sh

# Install or update just the daemon without the app
./install.sh

# Start a block from Terminal: <minutes> <app paths...>
./start-block.sh 30 "/Applications/Discord.app" "/System/Applications/Chess.app"

# Watch the daemon live
tail -f /var/log/appblockd.log

# Check the daemon is running
sudo launchctl list | grep appblockd

# Remove the daemon (only works when no block is active)
./uninstall.sh
```

---

## Roadmap
- [ ] Internet time check to close the shutdown and clock-change gap
- [ ] Scheduled recurring blocks (for example, weekdays 9–5)
- [ ] Menu bar countdown
- [ ] DMG installer
