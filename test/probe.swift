// probe — guided gesture test. Watches scroll events at the last stop before apps
// (annotated session tap), speaks instructions, and grades the final direction per phase.
// Usage: probe <label>
import CoreGraphics
import Foundation

struct Phase { let name: String; let prompt: String; let seconds: Double; let expect: String? }
// Gesture is always "toward you". Desired result:
//   mouse wheel toward you  -> page scrolls DOWN (traditional) -> delta < 0
//   trackpad toward you     -> page scrolls UP   (natural)     -> delta > 0
let phases: [Phase] = [
    .init(name: "mouse", prompt: "Mouse. Roll the wheel toward you.", seconds: 7, expect: "neg"),
    .init(name: "trackpad", prompt: "Trackpad. Two fingers, swipe toward you.", seconds: 7, expect: "pos"),
    .init(name: "mouse-again", prompt: "Mouse again. Wheel toward you.", seconds: 6, expect: "neg"),
    .init(name: "mouse-off", prompt: "Turn the mouse off now.", seconds: 6, expect: nil),
    .init(name: "trackpad-no-mouse", prompt: "Trackpad. Swipe toward you.", seconds: 7, expect: "pos"),
    .init(name: "mouse-on", prompt: "Turn the mouse back on and wiggle it.", seconds: 10, expect: nil),
    .init(name: "mouse-reconnected", prompt: "Mouse. Wheel toward you.", seconds: 7, expect: "neg"),
]

final class Bucket { var wheelPos = 0, wheelNeg = 0, padPos = 0, padNeg = 0 }
nonisolated(unsafe) var current: Bucket? = nil
nonisolated(unsafe) var tapPort: CFMachPort?

let cb: CGEventTapCallBack = { _, type, e, _ in
    if type == .tapDisabledByTimeout, let p = tapPort { CGEvent.tapEnable(tap: p, enable: true) }
    guard type == .scrollWheel, let b = current else { return Unmanaged.passUnretained(e) }
    let d = e.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
    if d == 0 { return Unmanaged.passUnretained(e) }
    let pad = e.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        || e.getIntegerValueField(.scrollWheelEventScrollPhase) != 0
        || e.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0
    switch (pad, d > 0) {
    case (false, true): b.wheelPos += 1
    case (false, false): b.wheelNeg += 1
    case (true, true): b.padPos += 1
    case (true, false): b.padNeg += 1
    }
    return Unmanaged.passUnretained(e)
}

func say(_ s: String) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/say"); p.arguments = [s]
    try? p.run(); p.waitUntilExit()
}

let label = CommandLine.arguments.dropFirst().first ?? "run"
guard let port = CGEvent.tapCreate(tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap,
        options: .listenOnly, eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
        callback: cb, userInfo: nil) else { print("probe: no Input Monitoring permission"); exit(2) }
tapPort = port
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
CGEvent.tapEnable(tap: port, enable: true)

var pass = 0, graded = 0
print("== \(label) ==")
say("Test: \(label). Get ready."); Thread.sleep(forTimeInterval: 2)
for ph in phases {
    let b = Bucket()
    say(ph.prompt)
    current = b
    CFRunLoopRunInMode(.defaultMode, ph.seconds, false)
    current = nil
    var verdict = ""
    if let exp = ph.expect {
        let isMouse = ph.name.hasPrefix("mouse")
        let pos = isMouse ? b.wheelPos : b.padPos, neg = isMouse ? b.wheelNeg : b.padNeg
        let wrongDevice = isMouse ? (b.padPos + b.padNeg) : (b.wheelPos + b.wheelNeg)
        graded += 1
        if pos + neg == 0 { verdict = "NO INPUT" }
        else {
            let got = pos > neg ? "pos" : "neg"
            let purity = Double(max(pos, neg)) / Double(pos + neg)
            let ok = got == exp && purity >= 0.95
            if ok { pass += 1 }
            verdict = (ok ? "PASS" : "FAIL") + String(format: " (%@ %.0f%%)", got == "pos" ? "page-up" : "page-down", purity * 100)
        }
        if wrongDevice > 0 { verdict += " [\(wrongDevice) events classified as other device]" }
    }
    print(String(format: "%-18@ wheel +%d/-%d  pad +%d/-%d  %@", ph.name as NSString,
                 b.wheelPos, b.wheelNeg, b.padPos, b.padNeg, verdict as NSString))
}
print("RESULT \(label): \(pass)/\(graded) phases correct")
say("Done.")
