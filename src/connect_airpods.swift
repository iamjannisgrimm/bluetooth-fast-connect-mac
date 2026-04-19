import AppKit
import CoreAudio
import Foundation

struct AppConfig: Decodable {
    let deviceName: String
}

func log(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func configURL() -> URL {
    if CommandLine.arguments.count > 1 {
        return URL(fileURLWithPath: CommandLine.arguments[1])
    }

    return FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/airpods-control-connect/config.json")
}

func loadConfig() -> AppConfig? {
    do {
        let data = try Data(contentsOf: configURL())
        return try JSONDecoder().decode(AppConfig.self, from: data)
    } catch {
        log("Failed to load config: \(error)")
        return nil
    }
}

func audioDevices() -> [AudioDeviceID] {
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDevices,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    var dataSize: UInt32 = 0
    let sizeStatus = AudioObjectGetPropertyDataSize(
        AudioObjectID(kAudioObjectSystemObject),
        &address,
        0,
        nil,
        &dataSize
    )
    guard sizeStatus == noErr else {
        return []
    }

    let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
    var devices = Array(repeating: AudioDeviceID(), count: count)
    let dataStatus = AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject),
        &address,
        0,
        nil,
        &dataSize,
        &devices
    )
    guard dataStatus == noErr else {
        return []
    }

    return devices
}

func outputCapable(_ deviceID: AudioDeviceID) -> Bool {
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyStreams,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )
    var dataSize: UInt32 = 0
    let status = AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize)
    return status == noErr && dataSize > 0
}

func deviceName(_ deviceID: AudioDeviceID) -> String? {
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioObjectPropertyName,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    var cfName: CFString = "" as CFString
    var dataSize = UInt32(MemoryLayout<CFString>.size)
    let status = withUnsafeMutablePointer(to: &cfName) {
        AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, $0)
    }
    guard status == noErr else {
        return nil
    }

    return cfName as String
}

func matchingAudioDevice(targetName: String) -> AudioDeviceID? {
    let devices = audioDevices().filter(outputCapable)

    if let exact = devices.first(where: { deviceName($0) == targetName }) {
        return exact
    }

    return devices.first {
        guard let name = deviceName($0) else { return false }
        return name.localizedCaseInsensitiveContains(targetName)
    }
}

func setDefaultOutput(to deviceID: AudioDeviceID) -> Bool {
    var chosen = deviceID

    var defaultOutput = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    var defaultSystemOutput = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )

    let size = UInt32(MemoryLayout<AudioDeviceID>.size)
    let status1 = AudioObjectSetPropertyData(
        AudioObjectID(kAudioObjectSystemObject),
        &defaultOutput,
        0,
        nil,
        size,
        &chosen
    )
    let status2 = AudioObjectSetPropertyData(
        AudioObjectID(kAudioObjectSystemObject),
        &defaultSystemOutput,
        0,
        nil,
        size,
        &chosen
    )

    return status1 == noErr && status2 == noErr
}

func trySetOutputDirectly(targetName: String) -> Bool {
    guard let outputDevice = matchingAudioDevice(targetName: targetName) else {
        return false
    }

    return setDefaultOutput(to: outputDevice)
}

func runAppleScript(targetName: String) -> Bool {
    let source = """
    on attributeMatches(theItem, targetName)
        try
            if (name of theItem as text) is targetName then return true
        end try
        try
            if (title of theItem as text) is targetName then return true
        end try
        try
            if (value of theItem as text) is targetName then return true
        end try
        return false
    end attributeMatches

    on pressTarget(theItem)
        tell application "System Events"
            set currentItem to theItem
            repeat with passIndex from 1 to 8
                try
                    perform action "AXPress" of currentItem
                    return true
                end try
                try
                    click currentItem
                    return true
                end try
                try
                    set currentItem to parent of currentItem
                on error
                    return false
                end try
            end repeat
        end tell
        return false
    end pressTarget

    on run argv
        set targetName to item 1 of argv

        tell application "System Events"
            if exists process "ControlCenter" then
                tell process "ControlCenter"
                    repeat with itemRef in every menu bar item of menu bar 1
                        try
                            set itemDescription to (description of itemRef) as text
                            if itemDescription contains "Sound" or itemDescription contains "Volume" then
                                click itemRef
                                exit repeat
                            end if
                        end try
                    end repeat

                    delay 0.4

                    repeat with passIndex from 1 to 15
                        try
                            repeat with itemRef in entire contents of front window
                                if my attributeMatches(itemRef, targetName) then
                                    if my pressTarget(itemRef) then
                                        key code 53
                                        return true
                                    end if
                                end if
                            end repeat
                        end try
                        delay 0.2
                    end repeat
                end tell
            end if

            if exists process "SystemUIServer" then
                tell process "SystemUIServer"
                    repeat with itemRef in every menu bar item of menu bar 1
                        try
                            set itemDescription to (description of itemRef) as text
                            if itemDescription contains "Sound" or itemDescription contains "Volume" then
                                click itemRef
                                exit repeat
                            end if
                        end try
                    end repeat

                    delay 0.4

                    repeat with passIndex from 1 to 15
                        try
                            repeat with itemRef in entire contents of menu bar 1
                                if my attributeMatches(itemRef, targetName) then
                                    if my pressTarget(itemRef) then
                                        key code 53
                                        return true
                                    end if
                                end if
                            end repeat
                        end try
                        delay 0.2
                    end repeat
                end tell
            end if
        end tell

        return false
    end run
    """

    let temporaryURL = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("airpods-connect-\(UUID().uuidString).applescript")
    do {
        try source.write(to: temporaryURL, atomically: true, encoding: .utf8)
    } catch {
        log("Failed to write AppleScript: \(error)")
        return false
    }
    defer {
        try? FileManager.default.removeItem(at: temporaryURL)
    }

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = [temporaryURL.path, targetName]

    let outputPipe = Pipe()
    process.standardOutput = outputPipe
    process.standardError = outputPipe

    do {
        try process.run()
        process.waitUntilExit()
    } catch {
        log("Failed to execute osascript: \(error)")
        return false
    }

    let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
    if process.terminationStatus != 0 {
        if let output = String(data: outputData, encoding: .utf8), !output.isEmpty {
            log("AppleScript error: \(output.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        return false
    }

    if let output = String(data: outputData, encoding: .utf8)?
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased() {
        return output == "true"
    }

    return false
}

guard let config = loadConfig() else {
    exit(1)
}

if trySetOutputDirectly(targetName: config.deviceName) {
    exit(0)
}

if runAppleScript(targetName: config.deviceName) {
    for _ in 0..<20 {
        if trySetOutputDirectly(targetName: config.deviceName) {
            exit(0)
        }
        Thread.sleep(forTimeInterval: 0.25)
    }

    exit(0)
}

log("Unable to switch audio output to \(config.deviceName).")
exit(1)
