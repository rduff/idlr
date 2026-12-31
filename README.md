<img src="idlr/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="96" alt="idlr's icon: a steaming cup of coffee">

# idlr

A small Mac menu bar app that keeps your Mac from going idle. While it's active:

- **The screen stays on.** Your Mac doesn't dim, start the screen saver or fall asleep because you haven't touched it.
- **Your Mac doesn't count as idle.** Apps that mark you away after a few minutes without input, such as Microsoft Teams, see a Mac in use. This part needs [Accessibility access](#accessibility-access).

It never moves the pointer or types anything. Closing the lid or choosing Sleep still puts your Mac to sleep.

**[Download idlr for Mac](https://github.com/rduff/idlr/releases/latest/download/idlr.zip)** (macOS 13 or later, Apple silicon or Intel)

## Install

1. Open the downloaded `idlr.zip`, then move idlr to your Applications folder.
2. Open idlr. A coffee cup appears in the menu bar. There's no window or Dock icon.
3. Click the cup, choose **Enable Accessibility Access…**, and turn on idlr in System Settings.

To start idlr whenever you log in, add it in System Settings > General > Login Items.

## Use

idlr is active as soon as it opens. Click its icon to change that:

| Menu item | What it does |
| --- | --- |
| **Pause** / **Resume** | Lets your Mac go idle as usual, or keeps it active again. Pausing also clears any deadline. |
| **Active Until** | Pauses idlr at a time you choose: in 1 or 2 hours, at 5:00 PM, at midnight, or at another time. If that time has passed today, it means tomorrow. **Clear Deadline** removes it. |
| **Accessibility** | Shows whether idlr has access, or opens the setting to give it. |
| **Quit idlr** | Closes idlr. Your Mac goes back to normal at once. |

A steaming cup means idlr is active (a plain cup before macOS 15). A moon means it's paused.

Your Mac won't lock itself while idlr is active, so lock it when you walk away: press Control-Command-Q.

## Accessibility access

macOS keeps a count of the seconds since you last used the mouse or keyboard. Once a minute, idlr resets it by sending a mouse movement of zero distance. macOS only accepts that from apps with Accessibility access.

Without access, idlr still keeps the screen on, but your Mac counts as idle and other apps can mark you away.

If the menu still says **Enable Accessibility Access…** after you've turned idlr on, remove idlr from the list in System Settings > Privacy & Security > Accessibility, then add it again. This can happen after you replace the app with a copy you built yourself.

## Privacy

idlr makes no network connections and collects nothing. It doesn't read what you type or what's on your screen.

For troubleshooting, you can turn on a log. Quit idlr, run this in Terminal, and open idlr again:

```bash
defaults write com.idlr.app DiagnosticLog -bool YES
```

The log is `/tmp/idlr.log`. Each minute it adds the idle time, the pointer's position and whether idlr has Accessibility access. To turn it off, run `defaults delete com.idlr.app DiagnosticLog` and reopen idlr.

## Build it yourself

You need Xcode.

```bash
git clone https://github.com/rduff/idlr.git
cd idlr
./build.sh
open build/idlr.app
```

macOS treats each build you make as a new app, so you may have to give it Accessibility access again after rebuilding.

The app is one file, [idlr/AppDelegate.swift](idlr/AppDelegate.swift). It keeps the screen on with an [IOKit power assertion](https://developer.apple.com/documentation/iokit/1557134-iopmassertioncreatewithname) and resets the idle count with a [Core Graphics event](https://developer.apple.com/documentation/coregraphics/cgevent).

## Uninstall

Quit idlr and move it to the Trash. Then remove it from the Accessibility list and, if you added it, from Login Items.

## License

MIT. See [LICENSE](LICENSE).
