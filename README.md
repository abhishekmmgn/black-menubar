# BlackMenubar

Headless macOS helper experiment for changing the menu bar when the focused window exactly fills the screen's usable area.

## macOS Limitation

macOS does not provide a public API for third-party apps to set the real system menu bar background color. The menu bar is owned by `SystemUIServer`.

Earlier versions used a best-effort overlay near the menu bar. Drawing below the real menu bar is visible but looks like a strip at the top of the focused app. Drawing directly into the menu bar layer is not reliable because macOS keeps the real menu bar above normal app windows.

The current build intentionally does not draw that incorrect strip.

## Run

```sh
swift run menubarctl
```

When run from a terminal, macOS may ask for Accessibility permission for the terminal app. That is useful for development only.

For normal use, build and run the hidden app bundle instead:

```sh
sh scripts/build-app.sh
open dist/BlackMenubar.app
```

The first launch requests Accessibility permission for `BlackMenubar.app`. Grant it in System Settings, then quit and reopen the app.

## Build

```sh
swift build -c release
```

The release binary is created at:

```text
.build/release/menubarctl
```

## Keep It Running At Login

Build the release binary, copy it somewhere stable, then create a LaunchAgent that runs it at login:

```sh
sh scripts/build-app.sh
mkdir -p /Users/abhishekmmgn/Applications
cp -R dist/BlackMenubar.app /Users/abhishekmmgn/Applications/BlackMenubar.app
```

Create `~/Library/LaunchAgents/com.local.blackmenubar.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.local.blackmenubar</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/open</string>
    <string>-a</string>
    <string>/Users/abhishekmmgn/Applications/BlackMenubar.app</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
</dict>
</plist>
```

Load it:

```sh
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.blackmenubar.plist
```

Stop it:

```sh
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.local.blackmenubar.plist
```
