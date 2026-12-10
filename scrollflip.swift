// scrollflip — reverse scroll direction for wheel mice only.
// Keep macOS "Natural scrolling" ON (for the trackpad); this flips discrete wheel events back.
// Build: swiftc -O scrollflip.swift -o scrollflip
import CoreGraphics
import ApplicationServices
import Foundation

nonisolated(unsafe) var tapPort: CFMachPort?

// Trackpads (and Magic Mouse) send continuous, phased scroll events.
// Notched mouse wheels send discrete line events with no phase.
@inline(__always)
func isWheelMouse(_ e: CGEvent) -> Bool {
    e.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 &&
    e.getIntegerValueField(.scrollWheelEventScrollPhase) == 0 &&
    e.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0
}

let callback: CGEventTapCallBack = { _, type, event, _ in
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        // macOS disables slow/stalled taps; turn ourselves back on.
        if let p = tapPort { CGEvent.tapEnable(tap: p, enable: true) }
    case .scrollWheel where isWheelMouse(event):
        // Read everything first: setting one delta field can recompute the others.
        let d1 = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let d2 = event.getIntegerValueField(.scrollWheelEventDeltaAxis2)
        let p1 = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        let p2 = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)
        let f1 = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let f2 = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -d1)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: -d2)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: -p1)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: -p2)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -f1)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: -f2)
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}

func makeTap() -> CFMachPort? {
    CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
        callback: callback,
        userInfo: nil
    )
}

// Show the Accessibility prompt once (only if not already trusted), then poll quietly.
// tapCreate is the real test: it returns nil until permission is actually in effect,
// whereas AXIsProcessTrusted can keep returning a stale answer inside a running process.
var maybePort = makeTap()
if maybePort == nil {
    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(opts)
    FileHandle.standardError.write("scrollflip: waiting for Accessibility permission…\n".data(using: .utf8)!)
    while maybePort == nil {
        sleep(2)
        maybePort = makeTap()
    }
}
let port = maybePort!
FileHandle.standardError.write("scrollflip: running\n".data(using: .utf8)!)
tapPort = port
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
CGEvent.tapEnable(tap: port, enable: true)
signal(SIGTERM) { _ in exit(0) }
CFRunLoopRun()
