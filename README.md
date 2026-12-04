<img src="Resources/AppIcon.png" alt="Cliprove logo" width="96" height="96">

# Cliprove

A native macOS menu bar app for searchable clipboard history. Requires macOS 14 or newer.

## Features

- Text and image history, kept in memory and cleared on quit.
- Global shortcut: Shift–Command–V.
- Arrow keys to select; Return to paste into the previous app.
- Configurable history limit, launch at login, pause, and clear.
- Skips confidential clipboard items and known password apps. Unmarked passwords may still be captured.

Only preferences are saved to disk. Cliprove does not upload clipboard content.

## Build and run

With Xcode installed, run:

```sh
bash scripts/build-app.sh
```

Move `dist/Cliprove.app` to Applications and open it. For updates, quit the existing app before replacing it.

Direct paste requires permission under **System Settings → Privacy & Security → Accessibility**. Without it, copy a clip and paste manually with Command–V.

## Tests

```sh
swift test --disable-sandbox --build-system native
```
