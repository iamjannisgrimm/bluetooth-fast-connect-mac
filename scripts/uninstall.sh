#!/bin/zsh
set -euo pipefail

LAUNCH_AGENT_PATH="$HOME/Library/LaunchAgents/com.user.airpods-control-connect.plist"
BIN_DIR="$HOME/bin/airpods-control-connect"
CONFIG_DIR="$HOME/.config/airpods-control-connect"

launchctl bootout "gui/$(id -u)" "$LAUNCH_AGENT_PATH" >/dev/null 2>&1 || true
rm -f "$LAUNCH_AGENT_PATH"
rm -rf "$BIN_DIR" "$CONFIG_DIR"

echo "Removed AirPods Control Connect."
