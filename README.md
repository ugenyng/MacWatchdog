<p align="center">
  <img src="docs/images/banner.png" alt="MacWatchdog menu with a load graph and a list of apps sorted by CPU use" width="820">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-1f6f5c" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Swift-6-f05138" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-45c49a" alt="MIT license"></a>
</p>

MacWatchdog is a small menu bar app for macOS. It draws the system load as a graph, and when the Mac slows down it shows which apps are using the most CPU and memory.

One app can run dozens of processes. MacWatchdog adds them up, so you see "Browser, 890 MB" instead of nine separate helpers.

## Features

- **Load graph** in the menu bar with the last ten minutes, refreshed every 10 seconds.
- **Totals per app** for CPU and memory, with the heaviest apps on top.
- **Overload alert** that names the most likely cause, at most once every five minutes.
- **Quit or Force Quit** from the menu. Force Quit always asks first.
- **Background processes** that use at least half a CPU core and do not belong to an app.
- **Warnings** about heat, heavy swap use and a long time without a restart.
- English and Russian interface. It follows the system language.

<p align="center">
  <img src="docs/images/app-actions.png" alt="Submenu of an app with Quit and Force Quit" width="600">
</p>
<p align="center">
  <img src="docs/images/alert.png" alt="Alert that says the Mac is overloaded and names the top app" width="450">
</p>

The screenshots show sample data from the built-in demo mode.

## Install

There is no ready-made download yet, so you build the app yourself. You need:

- macOS 13 or later
- Swift 6 or later, which comes with Xcode 16 or its Command Line Tools. Run `swift --version` to check, or `xcode-select --install` to get the tools.

Build and start it. The first build takes about a minute.

```bash
git clone https://github.com/ugenyng/MacWatchdog.git
cd MacWatchdog
scripts/build-app.sh
open build/MacWatchdog.app
```

MacWatchdog has no window and no Dock icon. Look for it in the menu bar: it starts with a colored dot and a number, and the graph replaces them after about 10 seconds. If the menu bar is full, macOS can hide the icon until you remove a few others.

To keep the app, choose **Quit MacWatchdog** in its menu, then copy it to Applications. The first line removes an older copy, if there is one.

```bash
rm -rf /Applications/MacWatchdog.app
cp -R build/MacWatchdog.app /Applications/
open /Applications/MacWatchdog.app
```

To start it with your Mac, add it in **System Settings > General > Login Items**. To uninstall, quit the app and move it to the Trash.

## Use

Click the MacWatchdog icon in the menu bar. Point at an app to see its process count and the Quit options.

| Color | Load per CPU core | Swap in use |
| --- | --- | --- |
| Green | below 0.5 | up to 6 GB |
| Yellow | 0.5 or more | more than 6 GB |
| Red, with an alert | 1.0 or more | more than 15 GB |

The graph color follows load only. The status in the menu and the alert also take swap into account.

CPU is a percentage of one core, as in Activity Monitor, so a busy app can go above 100%. Alert sound and the menu bar graph can be changed in **Settings**.

To look around with sample data, quit the app and run `open build/MacWatchdog.app --args --demo`. This mode never stops a process.

## Privacy

- No network requests, analytics or accounts.
- It reads process names, CPU time and memory use, and keeps them only in memory.
- The only thing saved to disk is your settings.
- No administrator rights. macOS asks for permission once, if you use the restart item.

## Limitations

- The app is not notarized by Apple. A copy built on your own Mac opens normally, but a copy received from someone else is blocked until you allow it in **System Settings > Privacy & Security**.
- Banners are sent through a macOS script, so they appear under the name Script Editor.
- Processes of other users, including root, show resident memory, which can differ from Activity Monitor. They cannot be stopped from the menu.
- Web pages in Safari run in separate system processes and are not added to Safari's total.
- Load is a one-minute average, so a very short spike may not show up.

## Development

| Command | What it does |
| --- | --- |
| `scripts/test.sh` | Runs the tests, with or without Xcode |
| `scripts/build-app.sh --universal` | Builds for Apple silicon and Intel |
| `swift scripts/make-icon.swift` | Makes the app icon from `docs/images/logo.svg` |

The app uses only Apple frameworks and has no third-party dependencies. The logo is in `docs/images/logo.svg`.

## History

MacWatchdog has been in development since August 2026. The public repository starts from a clean copy made in December 2026, so earlier commits are not here.

## License

[MIT](LICENSE) © 2026 [Yevhenii Zubov](https://lucianforseti.vercel.app)
