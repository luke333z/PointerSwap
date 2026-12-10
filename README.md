# PointerSwap

A tiny macOS menu bar app that replaces your mouse pointer with any image.

- Pick any picture as your cursor, set its size, opacity and click point
- Global shortcut to toggle it (default ⌃⌥⌘C, changeable in Settings)
- Optional menu bar icon and open at login

## Install

Download `PointerSwap.dmg` from [Releases](../../releases), open it and drag **PointerSwap** into Applications.

The app isn't notarized, so the first time macOS will block it: open it once, then go to
**System Settings → Privacy & Security** and click **Open Anyway**.

If the menu bar icon is hidden, open PointerSwap again from Finder to get to Settings.

## Build from source

Requires Xcode command line tools, macOS 13+ on Apple silicon.

```sh
./build.sh      # builds PointerSwap.app
./make-dmg.sh   # builds PointerSwap.dmg
```
