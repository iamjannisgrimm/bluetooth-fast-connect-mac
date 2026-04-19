#!/bin/zsh
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./scripts/install.sh --device-name "Jannis’s AirPods Max"

Optional flags:
  --device-name NAME   Bluetooth/audio device name to connect to
EOF
}

DEVICE_NAME=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --device-name)
      DEVICE_NAME="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "$DEVICE_NAME" ]]; then
  echo "--device-name is required." >&2
  usage >&2
  exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN_DIR="$HOME/bin/airpods-control-connect"
CONFIG_DIR="$HOME/.config/airpods-control-connect"
LAUNCH_AGENT_PATH="$HOME/Library/LaunchAgents/com.user.airpods-control-connect.plist"
LOG_PATH="$HOME/Library/Logs/airpods-control-connect.log"

mkdir -p "$BIN_DIR" "$CONFIG_DIR" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"

swiftc "$REPO_ROOT/src/connect_airpods.swift" -o "$BIN_DIR/connect_airpods"
swiftc "$REPO_ROOT/src/control_listener.swift" -o "$BIN_DIR/control_listener"
chmod +x "$BIN_DIR/connect_airpods" "$BIN_DIR/control_listener"

DEVICE_NAME="$DEVICE_NAME" python3 - <<'PY'
import json
import os
from pathlib import Path

config_path = Path.home() / ".config" / "airpods-control-connect" / "config.json"
config_path.write_text(
    json.dumps({"deviceName": os.environ["DEVICE_NAME"]}, ensure_ascii=False, indent=2) + "\n",
    encoding="utf-8",
)
PY

cat > "$LAUNCH_AGENT_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.user.airpods-control-connect</string>
  <key>ProgramArguments</key>
  <array>
    <string>$BIN_DIR/control_listener</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardOutPath</key>
  <string>$LOG_PATH</string>
  <key>StandardErrorPath</key>
  <string>$LOG_PATH</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)" "$LAUNCH_AGENT_PATH" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$LAUNCH_AGENT_PATH"
launchctl kickstart -k "gui/$(id -u)/com.user.airpods-control-connect"

echo
echo "Installed AirPods Control Connect."
echo "Device name: $DEVICE_NAME"
echo
echo "Grant permissions in System Settings > Privacy & Security:"
echo "  Input Monitoring: $BIN_DIR/control_listener"
echo "  Accessibility:    $BIN_DIR/control_listener"
echo "  Accessibility:    $BIN_DIR/connect_airpods"
