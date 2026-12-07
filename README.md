# Simple Mac Fixes

<img src="docs/assets/icon-stable-light.svg" alt="Simple Mac Fixes icon" width="96" />

A free app that fixes the small things about a Mac that annoy people, especially if you're used to Windows. Every fix has its own switch, and they're all on by default.

**[Download Simple Mac Fixes](https://apotenza92.github.io/simple-mac-fixes/)**

## What it fixes

- **Cut and paste files**: press Command-X to cut a file, then Command-V to move it to another folder.
- **Classic mouse wheel scrolling**: mice scroll in the traditional direction. Trackpads aren't affected.
- **Maximize windows**: the green button makes a window fill the screen while keeping the Dock and menu bar. Hold Option when clicking for full screen.
- **Window previews in the Dock**: point at an app with more than one window to see them all, even minimized and hidden ones and windows on other spaces. The most recent window comes first and is picked already, so clicking the icon goes to it. Scroll on the icon to bring each window forward in turn, or click one to go to it. Rest on a card to see that window in place at its real size; minimized and hidden windows show dimmed, and scrolling onto one only shows it until you click. Close or minimize windows from the preview. The preview's green button does what the window's own does, so it follows the Maximize windows setting.
- **Open Dock folders in Finder**: hold Option and click a folder in the Dock.
- **Fit the Dock to the screen** (off until you turn it on): the Dock takes a size that suits the main screen: 32, 48 or 64 points. It does not hide the Dock. Your own Dock settings come back when you turn it off.
- **Instant Dock** (off until you turn it on): when the Dock is hidden, it appears as soon as you point at it.
- **Instant space switching** (off until you turn it on): moving between spaces with your keyboard shortcuts happens straight away, without the slide.
- **Space shortcuts** (under Instant space switching, which needs to be on; off until you turn it on): Control-Option-Command (⌃⌥⌘, often known as Hyper key without Shift) and a number from 1 to 9 goes to that space; ⌃⌥⌘-Tab and ⌃⌥⌘-~ go to the next and previous one, round and round.
- **Hyper key** (off until you turn it on): Caps Lock works as Control, Option and Command held together (⌃⌥⌘), so you can use it for your own shortcuts. Press it by itself for Escape, and hold Shift too to add Shift. With Caps Lock held, H J K L are the arrow keys, ; and ' move one word, I and O go to the start and end of the line, U and P are Page Up and Page Down (hold Shift too to select), N M , . delete, Space is Return and Delete deletes forward. Caps Lock with Escape turns Caps Lock on or off. Caps Lock with a letter opens an app or brings it forward (the list is in Settings), and with Shift and S it opens OpenClaw. Press the same keys again to hide the app; a switch in Settings turns this off.
- **Arrange windows**: puts each kind of app in its own corner of its screen, or in the middle, on each screen by itself, with sizes that suit that screen: browsers top left, reading and listening top right, mail and notes bottom left, chat bottom right, and everything else in the middle. Windows of the same kind step out from the corner, so part of each one always shows for you to click. Choose Arrange Windows from the menu bar menu, use Arrange Now in Settings, or press Control-Option-Shift-Command-A (⌃⌥⇧⌘A) in any app.
- **Maximize All Windows**: from the menu bar menu. Every window is maximized on its own screen, on every screen, as the green button does it, with no animation.
- **Volume and brightness keys everywhere**: the keys also work with more speakers, audio devices and external monitors.

## Install

Download it from the [download page](https://apotenza92.github.io/simple-mac-fixes/) and drag it to Applications, or install it with [Homebrew](https://brew.sh):

```sh
brew trust apotenza92/tap 2>/dev/null; brew install --cask apotenza92/tap/simple-mac-fixes
```

The first time you open it, a short guide asks for the permissions it needs. Updates install automatically.

## Using it

Click the switch icon in the menu bar and choose **Settings** to turn fixes on or off. You can hide the icon in Settings; open Simple Mac Fixes again to get back to Settings.

It replaces [Macsimize](https://github.com/apotenza92/macsimize), [Dockmint](https://github.com/apotenza92/dockmint) and [Simple Mac Keyboard Control](https://github.com/apotenza92/simple-mac-keyboard-control), which close automatically. Apps that do the same job as a fix, like LinearMouse, also close while that fix is on.

## Permissions

- **Accessibility** (called Device Control on macOS 27): needed for every fix.
- **Input Monitoring**: only for brightness keys on a separate keyboard while a MacBook is closed.
- **System Audio Recording**: only for the volume keys on speakers and audio devices the Mac can't control. Sound stays on your Mac and is never recorded or saved.
- **Screen Recording**: only for the pictures and names of your windows in Dock previews. Nothing is recorded or saved.

## Build and run

```sh
scripts/run-dev.sh       # build, install to ~/Applications and launch; quits overlapping
                         # apps (Macsimize, LinearMouse…) and reopens them when dev quits
scripts/test.sh          # unit tests and app bundle checks
scripts/compile-icons.sh # after changing the icon artwork
```

Requires macOS 14.4 or later to run and Xcode 26 to build.
