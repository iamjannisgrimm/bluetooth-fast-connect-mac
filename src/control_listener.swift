import ApplicationServices
import Cocoa
import Foundation

let controlKeyCodes: Set<CGKeyCode> = [59, 62]
let maxTapDuration: TimeInterval = 0.35

func helperURL() -> URL {
    let executable = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
    return executable.deletingLastPathComponent().appendingPathComponent("connect_airpods")
}

final class ControlTapMonitor {
    private var controlDownAt: CFAbsoluteTime?
    private var candidate = false

    func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .flagsChanged:
            return handleFlagsChanged(event)
        case .keyDown:
            if controlDownAt != nil {
                candidate = false
            }
            return Unmanaged.passRetained(event)
        default:
            return Unmanaged.passRetained(event)
        }
    }

    private func handleFlagsChanged(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        guard controlKeyCodes.contains(keyCode) else {
            if controlDownAt != nil {
                candidate = false
            }
            return Unmanaged.passRetained(event)
        }

        let flags = event.flags
        let controlIsDown = flags.contains(.maskControl)
        let now = CFAbsoluteTimeGetCurrent()

        if controlIsDown {
            controlDownAt = now
            candidate = otherModifiers(in: flags).isEmpty
            return Unmanaged.passRetained(event)
        }

        defer {
            controlDownAt = nil
        }

        guard candidate, let startedAt = controlDownAt else {
            return Unmanaged.passRetained(event)
        }

        let elapsed = now - startedAt
        let shouldTrigger = elapsed <= maxTapDuration
        candidate = false

        if shouldTrigger {
            runHelper()
            return nil
        }

        return Unmanaged.passRetained(event)
    }

    private func otherModifiers(in flags: CGEventFlags) -> CGEventFlags {
        let tracked: CGEventFlags = [
            .maskCommand,
            .maskShift,
            .maskAlternate,
            .maskSecondaryFn,
            .maskAlphaShift,
            .maskHelp,
        ]
        return flags.intersection(tracked)
    }

    private func runHelper() {
        let process = Process()
        process.executableURL = helperURL()
        process.arguments = []
        process.standardOutput = nil
        process.standardError = nil
        try? process.run()
    }
}

let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true] as CFDictionary
_ = AXIsProcessTrustedWithOptions(options)

let eventMask =
    (1 << CGEventType.flagsChanged.rawValue) |
    (1 << CGEventType.keyDown.rawValue)

let monitor = ControlTapMonitor()
let callback: CGEventTapCallBack = { _, type, event, refcon in
    guard let refcon else {
        return Unmanaged.passRetained(event)
    }

    let instance = Unmanaged<ControlTapMonitor>.fromOpaque(refcon).takeUnretainedValue()
    return instance.handle(type: type, event: event)
}

let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(monitor).toOpaque())
guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: .defaultTap,
    eventsOfInterest: CGEventMask(eventMask),
    callback: callback,
    userInfo: refcon
) else {
    let message = "Unable to create event tap. Grant Input Monitoring and Accessibility to the listener binary."
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
CFRunLoopRun()
