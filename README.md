# Bluetooth Fast Connect for Mac

Mac utility that connects a specific Bluetooth audio device when you quick-tap `control`.

It runs a background listener with a LaunchAgent, opens the macOS sound picker, presses the matching output row, and then switches the system output to that device.

## What It Installs

- `~/bin/airpods-control-connect/control_listener`
- `~/bin/airpods-control-connect/connect_airpods`
- `~/.config/airpods-control-connect/config.json`
- `~/Library/LaunchAgents/com.user.airpods-control-connect.plist`

## Requirements

- MacOS
- Xcode Command Line Tools with `swiftc`
- A Bluetooth audio device already paired with the Mac
- Permissions granted in `System Settings > Privacy & Security`

## Install

```bash
git clone https://github.com/iamjannisgrimm/bluetooth-fast-connect-mac.git
cd bluetooth-fast-connect-mac
./scripts/install.sh --device-name "Jannis’s AirPods Max"
```

Then grant:

- `Input Monitoring` to `~/bin/airpods-control-connect/control_listener`
- `Accessibility` to `~/bin/airpods-control-connect/control_listener`
- `Accessibility` to `~/bin/airpods-control-connect/connect_airpods`

After permissions are granted, either log out and back in or run:

```bash
launchctl kickstart -k gui/$(id -u)/com.user.airpods-control-connect
```

## Update The Device Name

Re-run install with a different device name:

```bash
./scripts/install.sh --device-name "Your Device Name"
```

The installed config file is:

`~/.config/airpods-control-connect/config.json`

It stores the exact visible Bluetooth/audio device name that macOS shows in the sound picker.

## Uninstall

```bash
./scripts/uninstall.sh
```

## AI Handoff

If another AI or operator needs to install this on a different Mac, the minimal workflow is:

1. Clone the repo.
2. Run `./scripts/install.sh --device-name "Exact Device Name"`.
3. Grant Input Monitoring and Accessibility to the installed binaries.
4. Verify the LaunchAgent is loaded with `launchctl print gui/$(id -u)/com.user.airpods-control-connect`.
5. Test by quick-tapping `control`.

## Notes

- The listener only triggers on a quick standalone tap of `control`. Normal control-key combinations still work.
- If the menu opens but the device is not selected, the exact visible device name in macOS is the first thing to verify.
- Logs are written to `~/Library/Logs/airpods-control-connect.log`.
