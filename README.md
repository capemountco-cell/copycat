# Copycat

A private, offline clipboard library for iPhone. Save text, links and images from your clipboard, copy them back with one tap, organise them with categories and tags, search everything, and set local reminders on any clip.

- SwiftUI, iOS 17+, iPhone only
- Data stays on device (JSON + image files in Application Support, file protection on). No servers, no sign-in, no tracking.
- Local notifications for reminders (once / daily / weekly), with a **Copy** action on the notification.

## Project layout

| Path | What |
| --- | --- |
| `project.yml` | XcodeGen spec (the `.xcodeproj` is generated, not committed) |
| `Copycat/Models` | `Clip`, `Category`, `Reminder` |
| `Copycat/Logic` | Search, tag parsing, link detection, relative time, reminder scheduling (pure, unit-tested) |
| `Copycat/Store` | `ClipStore` (observable source of truth), JSON persistence, image files |
| `Copycat/Services` | Clipboard access, notification delegate/routing |
| `Copycat/Views`, `Copycat/Design` | SwiftUI screens and the design system |
| `CopycatTests` | XCTest unit tests |
| `.github/workflows/ios.yml` | CI: tests on the simulator, then builds an unsigned Release `.ipa` artifact |

## Build

CI on GitHub Actions (`macos-15`) does everything: `xcodegen generate`, `xcodebuild test`, then an unsigned Release build zipped as `Payload/Copycat.app` → `Copycat.ipa`, uploaded as the `Copycat-ipa` artifact.

Locally on a Mac: `brew install xcodegen && xcodegen generate && open Copycat.xcodeproj`.

## Install (Sideloadly)

Download `Copycat-ipa` from the latest green workflow run, unzip it to get `Copycat.ipa`, drag it into Sideloadly, sign in with your Apple ID and press Start. On the iPhone, trust your developer profile in Settings → General → VPN & Device Management.
