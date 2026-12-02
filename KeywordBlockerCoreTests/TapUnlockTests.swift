import CoreGraphics
import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

/// Fake clock the tests move by hand.
private final class TestClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

/// Deterministic RNG (SplitMix64).
private struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

struct TapUnlockTests {
    private func makeGate(_ clock: TestClock, seed: UInt64 = 42) -> TapUnlock {
        TapUnlock(clock: { clock.now }, rng: SeededRNG(state: seed))
    }

    /// Taps `n` times, each exactly 250 ms apart (the fastest allowed pace).
    private func tapSteadily(_ gate: inout TapUnlock, _ clock: TestClock, times n: Int) -> TapUnlock.TapResult? {
        var last: TapUnlock.TapResult?
        for _ in 0..<n {
            clock.advance(0.25)
            last = gate.tap()
        }
        return last
    }

    @Test
    func defaultsMatchTheDesign() {
        #expect(TapUnlock.defaultTarget == 1000)
        #expect(TapUnlock.defaultMinTapInterval == 0.25)
        #expect(TapUnlock.defaultIdleReset == 10)
        #expect(TapUnlock.defaultWindowDuration == 120)
    }

    @Test
    func countsEachSpacedTap() {
        let clock = TestClock()
        var gate = makeGate(clock)
        #expect(gate.count == 0)
        do { let r = gate.tap(); #expect(r == .counted(1)) }
        clock.advance(0.5)
        do { let r = gate.tap(); #expect(r == .counted(2)) }
        clock.advance(1)
        do { let r = gate.tap(); #expect(r == .counted(3)) }
        #expect(gate.count == 3)
        #expect(!gate.isWindowOpen)
    }

    @Test
    func tapsFasterThan250msDoNotCount() {
        let clock = TestClock()
        var gate = makeGate(clock)
        gate.tap()
        clock.advance(0.125)
        do { let r = gate.tap(); #expect(r == .tooFast) }
        clock.advance(0.0625) // 187.5 ms since the counted tap
        do { let r = gate.tap(); #expect(r == .tooFast) }
        #expect(gate.count == 1)
        clock.advance(0.0625) // exactly 250 ms since the counted tap
        do { let r = gate.tap(); #expect(r == .counted(2)) }
    }

    @Test
    func floorIsMeasuredFromLastCountedTap() {
        let clock = TestClock()
        var gate = makeGate(clock)
        gate.tap()
        // Spamming does not push the floor forward.
        for _ in 0..<4 {
            clock.advance(0.03125)
            do { let r = gate.tap(); #expect(r == .tooFast) }
        }
        clock.advance(0.125) // 250 ms since the counted tap
        do { let r = gate.tap(); #expect(r == .counted(2)) }
    }

    @Test
    func idleMoreThan10SecondsResetsToZero() {
        let clock = TestClock()
        var gate = makeGate(clock)
        _ = tapSteadily(&gate, clock, times: 50)
        #expect(gate.count == 50)

        clock.advance(10) // exactly 10 s: still alive
        #expect(gate.count == 50)
        clock.advance(0.01) // > 10 s
        #expect(gate.count == 0)
        do { let r = gate.tap(); #expect(r == .counted(1)) }
    }

    @Test
    func backgroundResetsToZero() {
        let clock = TestClock()
        var gate = makeGate(clock)
        _ = tapSteadily(&gate, clock, times: 400)
        #expect(gate.count == 400)
        gate.appDidEnterBackground()
        #expect(gate.count == 0)
        clock.advance(0.25)
        do { let r = gate.tap(); #expect(r == .counted(1)) }
    }

    @Test
    func windowOpensAtExactly1000() {
        let clock = TestClock()
        var gate = makeGate(clock)
        #expect(tapSteadily(&gate, clock, times: 999) == .counted(999))
        #expect(!gate.isWindowOpen)
        clock.advance(0.25)
        do { let r = gate.tap(); #expect(r == .windowOpened) }
        #expect(gate.isWindowOpen)
        #expect(gate.windowRemaining == 120)
        #expect(gate.count == 0)
        clock.advance(0.25)
        do { let r = gate.tap(); #expect(r == .alreadyOpen) }
    }

    @Test
    func windowExpiresAfter2Minutes() {
        let clock = TestClock()
        var gate = makeGate(clock)
        _ = tapSteadily(&gate, clock, times: 1000)
        #expect(gate.isWindowOpen)

        clock.advance(119)
        #expect(gate.isWindowOpen)
        #expect(gate.windowRemaining == 1)
        do { let r = gate.expireIfNeeded(); #expect(!r) }

        clock.advance(1)
        #expect(!gate.isWindowOpen)
        #expect(gate.windowRemaining == 0)
        do { let r = gate.expireIfNeeded(); #expect(r) }
        do { let r = gate.expireIfNeeded(); #expect(!r) } // only reports the close once
        do { let r = gate.consumeAction(); #expect(!r) }
    }

    @Test
    func windowClosesAfterOneAction() {
        let clock = TestClock()
        var gate = makeGate(clock)
        _ = tapSteadily(&gate, clock, times: 1000)
        clock.advance(5)
        do { let r = gate.consumeAction(); #expect(r) }
        #expect(!gate.isWindowOpen)
        do { let r = gate.consumeAction(); #expect(!r) } // second action is refused
        do { let r = gate.expireIfNeeded(); #expect(!r) }
    }

    @Test
    func backgroundKeepsAnOpenWindow() {
        let clock = TestClock()
        var gate = makeGate(clock)
        _ = tapSteadily(&gate, clock, times: 1000)
        gate.appDidEnterBackground()
        #expect(gate.isWindowOpen)
    }

    @Test
    func clockMovedBackwardsDoesNotHelp() {
        let clock = TestClock()
        var gate = makeGate(clock)
        _ = tapSteadily(&gate, clock, times: 1000)
        clock.advance(-60)
        #expect(!gate.isWindowOpen)

        var fresh = makeGate(clock)
        _ = tapSteadily(&fresh, clock, times: 10)
        clock.advance(-5)
        do { let r = fresh.tap(); #expect(r == .counted(1)) }
    }

    @Test
    func closeLocksAndClearsProgress() {
        let clock = TestClock()
        var gate = makeGate(clock)
        _ = tapSteadily(&gate, clock, times: 1000)
        gate.close()
        #expect(!gate.isWindowOpen)
        #expect(gate.count == 0)
    }

    @Test
    func buttonStaysInsideTheArea() {
        let clock = TestClock()
        var gate = makeGate(clock)
        let area = CGSize(width: 390, height: 600)
        let button = CGSize(width: 180, height: 80)
        var points = Set<String>()
        for _ in 0..<500 {
            let p = gate.nextButtonCenter(in: area, buttonSize: button)
            #expect(p.x >= 90 && p.x <= 300)
            #expect(p.y >= 40 && p.y <= 560)
            points.insert("\(p.x),\(p.y)")
        }
        #expect(points.count > 400) // it really jumps around
    }

    @Test
    func buttonPositionIsDeterministicWithASeed() {
        let clock = TestClock()
        var a = makeGate(clock, seed: 7)
        var b = makeGate(clock, seed: 7)
        let area = CGSize(width: 400, height: 700)
        let button = CGSize(width: 200, height: 90)
        for _ in 0..<20 {
            let pa = a.nextButtonCenter(in: area, buttonSize: button)
            let pb = b.nextButtonCenter(in: area, buttonSize: button)
            #expect(pa == pb)
        }
    }

    @Test
    func tinyAreaCentersTheButton() {
        let clock = TestClock()
        var gate = makeGate(clock)
        let p = gate.nextButtonCenter(in: CGSize(width: 100, height: 50), buttonSize: CGSize(width: 200, height: 90))
        #expect(p == CGPoint(x: 50, y: 25))
    }
}
