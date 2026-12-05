#!/bin/bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
RUNTIME_DIR="$HOME/.antigravity-menubar"
APP_BUNDLE="$HOME/Applications/AntigravityMenuBar.app"
APP_MACOS="$APP_BUNDLE/Contents/MacOS"
APP_BIN="$APP_MACOS/AntigravityMenuBar"

mkdir -p "$RUNTIME_DIR" "$APP_MACOS"

echo "Compiling AGY Touch Bar Companion..."
swiftc -O \
  -framework Cocoa \
  -framework Carbon \
  -framework SwiftUI \
  "$REPO_DIR/src/Models.swift" \
  "$REPO_DIR/src/DesignSystem.swift" \
  "$REPO_DIR/src/DashboardViews.swift" \
  "$REPO_DIR/src/SettingsView.swift" \
  "$REPO_DIR/src/TouchBarController.swift" \
  "$REPO_DIR/src/main.swift" \
  -o "$APP_BIN"

chmod +x "$APP_BIN"
cp "$REPO_DIR/AppBundle/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

echo "Installing helper scripts to $RUNTIME_DIR..."
cp "$REPO_DIR/scripts/"* "$RUNTIME_DIR/"
chmod +x "$RUNTIME_DIR"/*.sh "$RUNTIME_DIR/agy_hook_reporter.py"

echo "Build & install complete: $APP_BUNDLE"
echo "Run with: open -a \"$APP_BUNDLE\""
