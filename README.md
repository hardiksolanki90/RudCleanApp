# RudCleanApp

A Mac cleaner and maintenance app for **macOS 14 (Sonoma) or later**, on Apple silicon and Intel.
Written in SwiftUI with no third-party code and no Xcode project: plain Swift files, compiled by a
shell script.

**[Download RudCleanApp.dmg](https://drive.google.com/file/d/1WK1Tr8BxStRUfIENS7KSAobPdb05B9WT/view?usp=sharing)**

Everything it removes goes to the **Trash**, so you can put it back. Tasks that need admin rights use
**macOS's own password dialog**; RudCleanApp never sees your password.

- [Install](#install)
- [Using the app](#using-the-app)
- [Permissions](#permissions)
- [Build from source](#build-from-source)
- [Create the DMG to share](#create-the-dmg-to-share)
- [Project layout](#project-layout)
- [Where it keeps data](#where-it-keeps-data)
- [What it can't do](#what-it-cant-do)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)

---

## Install

### From the DMG

1. [Download RudCleanApp.dmg](https://drive.google.com/file/d/1WK1Tr8BxStRUfIENS7KSAobPdb05B9WT/view?usp=sharing) and open it.
2. Drag **RudCleanApp** onto the **Applications** shortcut.
3. Open RudCleanApp from Applications.
4. The first time, macOS says it can't verify the developer, because the app isn't notarized by
   Apple. Click **Done** (not *Move to Trash*).
5. Go to **System Settings → Privacy & Security**, scroll down, click **Open Anyway** next to
   RudCleanApp, and confirm. You only do this once.

### From source

```bash
./build.sh
cp -R build/RudCleanApp.app /Applications/
open /Applications/RudCleanApp.app
```

An app you build yourself isn't quarantined, so step 4 above doesn't apply.

---

## Using the app

The sidebar has ten modules. Most work the same way: **Scan**, review what was found (tick or
untick items), then press the big round button (**Clean**, **Remove**, **Run**, **Uninstall**, **Free up**) and confirm.
Nothing is removed before you confirm.

Results stay in place when you switch modules, so you can come back to them.

### Smart Care

One scan that covers the essentials. It shows five cards:

| Card | Shows | Click it to |
|---|---|---|
| Cleanup | Size of safe junk | Open Cleanup |
| Protection | Security items to check | Open Protection |
| Performance | Background agents, memory use | Open Performance |
| Applications | Apps with updates | Open Applications |
| My Clutter | Files over 500 MB and downloads older than 90 days | Open My Clutter |

**Run** removes only the junk that is ticked by default (see Cleanup). Everything else is for you
to review in its own module.

### Cleanup

System junk, grouped by kind:

| Group | Where | Ticked by default |
|---|---|---|
| User caches | `~/Library/Caches` | Yes |
| App caches | `Cache`, `Code Cache`, `GPUCache`, `CacheStorage` folders up to four levels deep in `~/Library/Application Support` (Teams, Slack, ClickUp, Cursor, Postman…), `~/Library/Containers/*/Data/Library/Caches`, `~/.cache` | Yes |
| macOS temporary caches | The per-user cache folder in `/private/var/folders` | No |
| User logs | `~/Library/Logs` | Yes |
| Xcode junk | DerivedData, iOS/watchOS DeviceSupport, simulator caches | Yes |
| Developer caches | npm, Gradle, pnpm, Cargo, Go module caches | Yes |
| iOS software updates | Old iPhone/iPad update files | Yes |
| Mail attachments | Mail's downloads folder | No |
| Unused installers | `.dmg`, `.pkg`, `.mpkg`, `.iso`, `.xip` in Downloads and Desktop | No |
| Local AI models | Ollama, Hugging Face, LM Studio | No |
| iOS device backups | MobileSync backups | No |

Use **Tick all / Untick all** on each group, or tick single items.

### Protection

Three tabs:

- **Security check:** whether these are on: System Integrity Protection, Gatekeeper, FileVault,
  Firewall, automatic security updates, and Apple's XProtect malware definitions (with its version).
  Anything off has an **Open Settings** button. It also lists apps whose code signature is broken
  or missing.
- **Background items:** launch agents and daemons whose program is unsigned, has a broken
  signature, or no longer exists (leftovers). Use **Reveal plist** to inspect one.
- **Privacy:** browser history and cookies for Safari, Chrome, Brave, Edge, Arc, Vivaldi and
  Firefox, plus macOS recent-item lists. All start unticked. Quit a browser before removing its
  data; RudCleanApp refuses while the browser is open. This tab needs
  [Full Disk Access](#permissions).

### Performance

- **Maintenance:** tick tasks and press **Run** (one password prompt for all of them):
  Free up RAM, Flush DNS cache, Run maintenance scripts, Thin Time Machine snapshots,
  Reindex Spotlight, Rebuild Launch Services.
- **Background items:** turn each launch agent or daemon on or off. System-wide daemons ask
  for your password.
- **Heavy consumers:** apps using the most memory and CPU, with a **Quit** button.

### Applications

- **Uninstaller:** pick an app to see it and every leftover file it left in your Library
  (caches, preferences, containers, logs, and so on), then **Uninstall** to remove them together.
- **Updater:** checks the App Store and each app's own update feed (Sparkle). **Open App Store** or
  **Open app** lets the app's own updater install the update.
- **Unused:** apps you haven't opened in 90 days or more.
- **Leftovers:** files from apps that are no longer installed. All start unticked.

Apple's own apps are never listed.

### My Clutter

Scans Desktop, Documents, Downloads, Movies, Music and Pictures:

- **Duplicates:** files over 1 MB with identical content (SHA-256). The first copy of each set
  stays unticked so you keep one.
- **Large and old:** files over 100 MB that haven't been opened in 6 months.
- **Old downloads:** items in Downloads for over 30 days.

### Space Lens

A size map of your disk, starting from your home folder (or **Choose Folder…**). Items are
sorted biggest first. Click a folder to go into it, use the back arrow to go up, and right-click
an item for **Reveal in Finder**. Space Lens only shows sizes; it doesn't delete anything.

### Cloud Cleanup

Lists files from iCloud Drive and other cloud folders (Dropbox, Google Drive, OneDrive, and other
apps under `~/Library/CloudStorage`) that also take space on this Mac. **Free up** removes the local copy; the files stay in the cloud and download again when you open them.

### My Tools

One-click tiles: the six maintenance tasks above, **Empty Trash** (asks first; this one is
permanent), and shortcuts to **Activity Monitor** and **Disk Utility** (for First Aid). A lock icon
means the task asks for your password.

### My Activity

Total space freed, how many cleanups and tasks ran, a chart of space freed per day over the last
30 days, and the full history. **Clear history** removes only the log, not anything you cleaned.

### Menu bar

The **R** icon in the menu bar shows CPU, memory, disk and battery, updated every 2 seconds.
From there you can **Free up RAM**, **Open RudCleanApp**, turn on **Open at login**, or **Quit**.
Closing the window keeps the menu bar icon; use **Quit** to stop the app completely.

---

## Permissions

| Permission | Needed for | How |
|---|---|---|
| Full Disk Access | Browser data in Protection → Privacy (macOS hides other apps' data) | System Settings → Privacy & Security → Full Disk Access → turn on RudCleanApp, then scan again. The Privacy tab has an **Open Full Disk Access** button. |
| Admin password | Maintenance tasks, system daemons, removing files you don't own | macOS asks each time. |
| Control Finder | Empty Trash | macOS asks once. |
| Login item | Open at login | Toggle in the menu bar menu. |

The app is signed ad hoc, so every rebuild counts as a new app to macOS. After installing a new
build you may need to turn Full Disk Access on again.

---

## Build from source

### Requirements

- macOS 14 or later
- Xcode command line tools (`xcode-select --install`), or full Xcode

### Build

```bash
./build.sh
```

This:

1. Compiles and runs the self-check (`checks/main.swift`). The build stops if any check fails.
2. Compiles the app for **arm64** and **x86_64** and joins them into one universal binary.
3. Draws the icon (`icon.swift`) and converts it to `AppIcon.icns`.
4. Assembles `build/RudCleanApp.app` with `Info.plist` and signs it ad hoc.

### Install your build

```bash
osascript -e 'quit app "RudCleanApp"'
rm -rf /Applications/RudCleanApp.app
cp -R build/RudCleanApp.app /Applications/
open /Applications/RudCleanApp.app
```

### Self-check only

```bash
swiftc -swift-version 5 Sources/Core.swift Sources/System.swift checks/main.swift -o build/check && build/check
```

It covers folder sizes, large, old and duplicate file detection, leftover and orphan matching,
version comparison, update-feed parsing, unsafe launch-agent labels, system readings, code
signatures and the activity log. It prints `all checks passed`.

---

## Create the DMG to share

```bash
./dmg.sh
```

This runs `build.sh`, then builds `build/RudCleanApp.dmg` containing:

- `RudCleanApp.app` (universal)
- an **Applications** shortcut to drag the app onto
- `Read Me First.txt` with the install steps, including the *Open Anyway* step

Check it before sharing:

```bash
hdiutil verify build/RudCleanApp.dmg
```

Copy it somewhere to send:

```bash
cp build/RudCleanApp.dmg ~/Desktop/
```

### Removing the "can't verify the developer" step

That warning appears because the app is signed ad hoc, not with an Apple Developer ID. To remove it
you need the paid [Apple Developer Program](https://developer.apple.com/programs/). Then:

1. Sign with your Developer ID and the hardened runtime: in `build.sh`, replace
   `codesign --force --sign -` with
   `codesign --force --options runtime --sign "Developer ID Application: YOUR NAME (TEAMID)"`.
2. Sign the DMG the same way in `dmg.sh`.
3. Notarize and staple:
   ```bash
   xcrun notarytool submit build/RudCleanApp.dmg --apple-id YOU@EXAMPLE.COM --team-id TEAMID --wait
   xcrun stapler staple build/RudCleanApp.dmg
   ```

### Releasing a new version

1. Bump `CFBundleShortVersionString` (e.g. `1.1`) and `CFBundleVersion` (e.g. `2`) in `Info.plist`.
   The Updater compares these numbers.
2. Run `./dmg.sh`.
3. Commit, tag (`git tag v1.1`), push, and attach the DMG to a GitHub release.

---

## Project layout

```
RudCleanApp/
├── Sources/
│   ├── App.swift        App entry: main window, menu bar extra, page switching
│   ├── Core.swift       File scanning: sizes, junk, large/old/duplicate files, cloud files,
│   │                    installed apps and their leftovers, activity log
│   ├── System.swift     System access: admin commands, security checks, code signatures,
│   │                    launch agents, maintenance tasks, update checks, CPU/memory/battery
│   └── UI/
│       ├── Theme.swift  Module list, colours, backdrop, sidebar, shared views and buttons
│       ├── Pages.swift  Smart Care, Cleanup, Protection, Performance, Applications,
│       │                My Clutter, Space Lens, Cloud Cleanup
│       └── Extras.swift My Tools, My Activity, menu bar monitor
├── checks/main.swift    Self-check run by build.sh
├── icon.swift           Draws the app icon
├── Info.plist           Bundle name, ID (com.local.rudcleanapp), version, minimum macOS
├── build.sh             Builds build/RudCleanApp.app
└── dmg.sh               Builds build/RudCleanApp.dmg
```

`build/` is generated and ignored by git.

### Common changes

- **Name or bundle ID:** `Info.plist`, plus the app path and binary name in `build.sh`.
- **Icon:** edit the colours, letter or sparkle in `icon.swift`, then rebuild.
- **Module text, icons and colours:** the `Tool` enum in `Sources/UI/Theme.swift`.
- **Junk locations:** the `JunkCategory` list in `Sources/Core.swift`.
- **Maintenance tasks:** `Maintenance.chores` in `Sources/System.swift`.

---

## Where it keeps data

| What | Where |
|---|---|
| Activity history | `~/Library/Application Support/RudCleanApp/activity.json` |
| Window and settings state | `~/Library/Preferences/com.local.rudcleanapp.plist` |

It sends nothing over the network except the update check: Apple's iTunes lookup for App Store
apps and each app's own HTTPS update feed.

---

## What it can't do

- **No malware signature database.** Protection relies on macOS's own defences (including XProtect),
  background-item checks and code signatures.
- **Cloud Cleanup removes local copies only.** Deleting files from your cloud accounts would need
  their sign-in.
- **The Updater doesn't install updates.** It opens the App Store or the app's own updater.
- **No similar-photo matching,** only identical duplicates.
- **No removal of unused languages or app code:** that breaks app signatures.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| "RudCleanApp can't be opened" / "can't verify the developer" | System Settings → Privacy & Security → **Open Anyway**. |
| Privacy tab finds little or nothing | Turn on Full Disk Access for RudCleanApp, then scan again. Re-check after installing a new build. |
| App is running but no window shows | Click the **R** in the menu bar → **Open RudCleanApp**. |
| Old icon still shows after an update | Run `killall Dock`, or log out and back in. |
| A maintenance task fails | It needs your admin password; cancelling the dialog stops it. |
| Something was removed by mistake | It's in the Trash: open the Trash and choose **Put Back**. |
| `build.sh` fails at the self-check | It printed which check failed. Fix that before building. |
| `swiftc: command not found` | Run `xcode-select --install`. |

---

## Uninstall

1. In the menu bar, click the **R** → **Quit RudCleanApp**. If you turned on **Open at login**, turn
   it off first.
2. Move `/Applications/RudCleanApp.app` to the Trash.
3. Optionally remove its data:
   ```bash
   rm -rf ~/Library/Application\ Support/RudCleanApp
   defaults delete com.local.rudcleanapp
   ```
4. Turn it off in System Settings → Privacy & Security → Full Disk Access, if you turned it on.
