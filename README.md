# Copycat

A clipboard keeper for iPhone: save what you copy, sort it into categories, get reminded about it, and copy it back with one tap.

Native SwiftUI, iOS 17+, black monochrome design:

- **White** marks the one primary action and whatever is selected.
- **Amber** means a reminder is scheduled.
- **Red** is only for deleting.

## Features

- Save the clipboard with one tap (PasteButton, so there's no "Allow Paste" prompt), or write a clip. New clip → Quick takes one line, a paste or a photo and saves it in one tap.
- Search across titles, text, tags and categories; filter by one or more categories.
- Pin clips to the top. Swipe left to delete, with Undo.
- Reminders: quick presets or a custom day/time, repeating daily, weekly or monthly. Local notifications with a Copy action.
- Categories with icons, plus a Reminders view.
- Home-screen widgets: Recent clips (tap to copy), Save clipboard, Pinned clip.
- Backup and sync of text and links through a Supabase edge function, with a recovery code to restore on a new phone. Images stay on the device.

## Project layout

| Path | What |
|---|---|
| `project.yml` | XcodeGen spec. Run `xcodegen generate` to create `Copycat.xcodeproj`. |
| `Copycat/` | The app (SwiftData models, logic, services, views). |
| `CopycatWidget/` | WidgetKit extension. |
| `Shared/` | Palette and widget snapshot code used by both targets. |
| `CopycatTests/` | Unit tests for titles, tags, search, reminder dates, deep links and sync. |
| `supabase/` | The `copycat-sync` edge function and its migration. |
| `.github/workflows/ios.yml` | CI: tests on a simulator, builds an unsigned Release `.ipa`, smoke-tests the backend. |

## Building

CI does everything on a GitHub macOS runner. The unsigned `.ipa` is uploaded as the `Copycat-ipa` workflow artifact.

Locally, on a Mac with Xcode 16:

```sh
brew install xcodegen
xcodegen generate
open Copycat.xcodeproj
```

## Installing with Sideloadly

1. Download `Copycat-ipa` from the latest successful workflow run and unzip it to get `Copycat.ipa`.
2. Open Sideloadly, connect your iPhone, drag in `Copycat.ipa`, enter your Apple ID and press Start.
3. On the iPhone: Settings › General › VPN & Device Management › trust your Apple ID. On iOS 16+, turn on Developer Mode when asked.

With a free Apple ID the app must be re-signed every 7 days.

## Backend

`copycat-sync` runs on Supabase (project `fillsign`). Each install has a random device id and secret kept in the Keychain; the function stores only a SHA-256 of the secret and uses the service-role key server-side. The tables `copycat_accounts` and `copycat_items` have RLS on and no client policies.
