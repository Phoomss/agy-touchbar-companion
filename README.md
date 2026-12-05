# AGY Touch Bar Companion

A native macOS Menu Bar and Touch Bar companion utility for **Antigravity CLI (`agy`)**.

Built with native **SwiftUI** and **AppKit** (`NSTouchBar`, `NSStatusItem`, `NavigationSplitView`) with zero third-party dependencies.

## Features

- **Native macOS Dashboard (`⌃⌥A`)**: Clean `NavigationSplitView` sidebar with **Overview**, **Sessions**, **Activity**, and **Settings**.
- **Glanceable Touch Bar**: Priority-ordered layout `[ AGY ] [ Status ] [ Timer ] [ Actions ▾ ]` with semantic status indicators and immediate press feedback.
- **Menu Bar Status**: Live AGY status dot, active timer, optional token count, and quick actions.
- **Real Lifecycle Telemetry**: Event-driven hook reporter (`agy_hook_reporter.py`) + zero-subprocess native process monitoring (`proc_listallpids`).
- **Native Settings**: Instant-apply grouped settings for General (Launch at Login, Light/Dark/System Appearance), Touch Bar & Menu Bar, granular Notifications, Monitoring (interval, automatic recovery, debug logging), and Advanced diagnostics/log export.

## Project Structure

```text
agy-touchbar-companion/
├── src/
│   ├── main.swift               # AppDelegate, Menu Bar, Monitoring & Notifications
│   ├── Models.swift             # Status, Config, Snapshot, Store & Process Monitor
│   ├── DesignSystem.swift       # Native macOS semantic colors, pills, cards & empty states
│   ├── DashboardViews.swift     # Overview, Sessions & Activity SwiftUI views
│   ├── SettingsView.swift       # Grouped macOS Settings view
│   └── TouchBarController.swift # Main NSWindow + NSTouchBarDelegate
├── scripts/
│   ├── agy_hook_reporter.py     # Antigravity lifecycle hook reporter -> state.json
│   ├── touchbar_status.sh       # Standalone Touch Bar status script (text / --json)
│   ├── select_model_dialog.sh   # AppleScript model selector
│   ├── set_model.sh             # Updates Antigravity model setting
│   └── get_usage.py             # Usage helper script
├── AppBundle/
│   └── Info.plist               # macOS App Bundle metadata
└── build.sh                     # Compile & install to ~/Applications/AntigravityMenuBar.app
```

## Build & Install

Requirements: macOS 13+ with Xcode Command Line Tools (`swiftc`).

```bash
chmod +x build.sh
./build.sh
open -a ~/Applications/AntigravityMenuBar.app
```

## Keyboard Shortcuts

- `⌃⌥A` — Toggle AGY Companion Dashboard (Global)
- `⌘1` — Overview
- `⌘2` — Sessions
- `⌘3` — Activity
- `⌘4` / `⌘,` — Settings
- `⌘R` — Refresh Status
