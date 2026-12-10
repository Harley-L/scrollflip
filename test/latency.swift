// latency — posts synthetic wheel events at the HID tap (upstream of any scroll tool) and
// times their arrival at the annotated session tap (just before apps). Alternates +1/-1 so the
// page under the cursor ends where it started. Reports whether the tool flipped them, too.
import CoreGraphics
import Foundation

let N = 2000
nonisolated(unsafe) var sent = [UInt64](repeating: 0, count: N)
nonisolated(unsafe) var lat = [Double]()
nonisolated(unsafe) var flipped = 0
nonisolated(unsafe) var tb = mach_timebase_info()
mach_timebase_info(&tb)
let marker: Int64 = 0x5C_0000

let cb: CGEventTapCallBack = { _, type, e, _ in
    guard type == .scrollWheel else { return Unmanaged.passUnretained(e) }
    let ud = e.getIntegerValueField(.eventSourceUserData)
    guard ud & ~0xFFFF == marker else { return Unmanaged.passUnretained(e) }
    let i = Int(ud & 0xFFFF)
    let now = mach_absolute_time()
    lat.append(Double(now - sent[i]) * Double(tb.numer) / Double(tb.denom) / 1000.0)
    let expected: Int64 = i % 2 == 0 ? 1 : -1
    if e.getIntegerValueField(.scrollWheelEventDeltaAxis1) == -expected { flipped += 1 }
    return Unmanaged.passUnretained(e)
}

guard let port = CGEvent.tapCreate(tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap,
        options: .listenOnly, eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
        callback: cb, userInfo: nil) else { print("latency: no Input Monitoring permission"); exit(2) }
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
CGEvent.tapEnable(tap: port, enable: true)

let src = CGEventSource(stateID: .privateState)
for i in 0..<N {
    let ev = CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1,
                     wheel1: Int32(i % 2 == 0 ? 1 : -1), wheel2: 0, wheel3: 0)!
    ev.setIntegerValueField(.eventSourceUserData, value: marker | Int64(i))
    sent[i] = mach_absolute_time()
    ev.post(tap: .cghidEventTap)
    CFRunLoopRunInMode(.defaultMode, 0.002, false)
}
CFRunLoopRunInMode(.defaultMode, 0.5, false)
let s = lat.sorted()
func pct(_ p: Double) -> Double { s.isEmpty ? .nan : s[min(s.count - 1, Int(Double(s.count) * p))] }
let label = CommandLine.arguments.dropFirst().first ?? "run"
print(String(format: "LATENCY %-12@ received %d/%d  flipped %d  p50 %.0fµs  p95 %.0fµs  p99 %.0fµs",
             label as NSString, s.count, N, flipped, pct(0.5), pct(0.95), pct(0.99)))
