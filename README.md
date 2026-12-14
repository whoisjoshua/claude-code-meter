# Claude Meter

A small macOS desktop widget that shows your Claude plan usage. It also adds a percentage to the menu bar.

- **Account limits**: the current 5-hour session, the weekly limit for all models and, when your plan has them, the per-model weekly limits. Each one shows its percentage used and when it resets. These come from your Claude account using the login Claude Code already has, so you don't need an API key.
- **Claude Code on this Mac**: tokens used today, the number of responses, and a chart of the last 7 days. These come from `~/.claude/projects/*.jsonl`.

## Requirements

- macOS 14 or later, with the Swift toolchain (the Command Line Tools are enough; you don't need Xcode)
- Claude Code installed and logged in (`claude`, then `/login`)

## Build and run

```sh
./scripts/build-app.sh --install   # builds, copies to ~/Applications, launches
```

To build without installing, run `./scripts/build-app.sh`. It writes the app to `build/ClaudeMeter.app`.

## Using it

- Drag the widget to move it. It remembers where you put it.
- Right-click the widget, or click the ✦ in the menu bar, to see these options:
  - Refresh Now
  - Float Above Windows (by default the widget sits on the desktop, behind your windows)
  - Launch at Login
  - Quit
- Account usage refreshes every 5 minutes and local stats every minute.

## How the account connection works

The app reads the OAuth login that Claude Code keeps in your Keychain (the `Claude Code-credentials` item) through `/usr/bin/security`. It sends the token only to `api.anthropic.com/api/oauth/usage`, the same endpoint that Claude Code's `/usage` command calls. The endpoint isn't documented and could change.

The app never refreshes the token itself. If the widget says your login has expired, open Claude Code once and the widget will pick up the new token on its next refresh.
