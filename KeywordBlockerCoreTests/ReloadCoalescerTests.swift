import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

/// FB17959360: Safari can keep stale rules when reloads overlap or repeat quickly.
/// One reload in flight, one shared follow-up, ≥ 3 s between reloads.
@MainActor
struct ReloadCoalescerTests {
    /// Fake clock + sleep (sleep advances the clock) + an operation that can be held open.
    @MainActor
    final class Harness {
        var now = Date(timeIntervalSince1970: 1_000)
        var slept: [TimeInterval] = []
        var startedAt: [Date] = []
        var finishedAt: [Date] = []
        var holds = false
        var waiting: CheckedContinuation<Void, Never>?
        var stillNeeded = true

        func release() {
            waiting?.resume()
            waiting = nil
        }

        func make(gap: TimeInterval = 3) -> ReloadCoalescer {
            ReloadCoalescer(
                minimumGap: gap,
                clock: { self.now },
                sleep: { seconds in
                    self.slept.append(seconds)
                    self.now = self.now.addingTimeInterval(seconds)
                },
                isStillNeeded: { self.stillNeeded },
                operation: {
                    self.startedAt.append(self.now)
                    if self.holds {
                        await withCheckedContinuation { self.waiting = $0 }
                    }
                    self.now = self.now.addingTimeInterval(0.5)
                    self.finishedAt.append(self.now)
                    return ReloadPolicy.Outcome(attempts: 1, errorMessage: nil)
                }
            )
        }
    }

    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    @Test
    func singleRequestRunsOnceWithoutWaiting() async {
        let h = Harness()
        let c = h.make()
        let outcome = await c.request()
        #expect(outcome?.succeeded == true)
        #expect(c.runCount == 1)
        #expect(h.slept.isEmpty)
        #expect(!c.isBusy)
    }

    @Test
    func backToBackRequestsAreSpacedByTheGap() async {
        let h = Harness()
        let c = h.make()
        await c.request()
        await c.request()
        await c.request()
        #expect(c.runCount == 3)
        #expect(h.slept == [3, 3])
        for i in 1..<h.startedAt.count {
            #expect(h.startedAt[i].timeIntervalSince(h.finishedAt[i - 1]) >= 3)
        }
    }

    @Test
    func noWaitWhenTheLastReloadWasLongAgo() async {
        let h = Harness()
        let c = h.make()
        await c.request()
        h.now = h.now.addingTimeInterval(60)
        await c.request()
        #expect(h.slept.isEmpty)
    }

    @Test
    func requestsDuringAReloadShareOneFollowUp() async {
        let h = Harness()
        h.holds = true
        let c = h.make()
        let first = Task { await c.request() }
        await settle()
        #expect(c.isBusy)
        #expect(h.startedAt.count == 1)

        // Three more arrive while the first is still running.
        let b = Task { await c.request() }
        let d = Task { await c.request() }
        let e = Task { await c.request() }
        await settle()
        #expect(h.startedAt.count == 1) // never two at once

        h.release()
        await settle()
        h.release() // the follow-up
        _ = await (first.value, b.value, d.value, e.value)

        #expect(c.runCount == 2) // first + ONE follow-up, not four
        #expect(h.startedAt[1].timeIntervalSince(h.finishedAt[0]) >= 3)
        #expect(!c.isBusy)
    }

    @Test
    func followUpIsSkippedWhenTheRunningReloadCoveredIt() async {
        let h = Harness()
        h.holds = true
        let c = h.make()
        let first = Task { await c.request() }
        await settle()
        let second = Task { await c.request() }
        await settle()
        h.stillNeeded = false // e.g. launch + foreground both asked; the first reload did it
        h.release()
        let skipped = await second.value
        _ = await first.value
        #expect(skipped == nil)
        #expect(c.runCount == 1)
        #expect(!c.isBusy)
    }

    @Test
    func forcedFollowUpRunsEvenIfNotNeeded() async {
        let h = Harness()
        h.holds = true
        let c = h.make()
        let first = Task { await c.request() }
        await settle()
        let plain = Task { await c.request() }
        let button = Task { await c.request(force: true) } // user's "Reload in Safari"
        await settle()
        h.stillNeeded = false
        h.release()
        await settle()
        h.release()
        let (a, b) = await (plain.value, button.value)
        _ = await first.value
        #expect(c.runCount == 2)
        #expect(a?.succeeded == true)
        #expect(b?.succeeded == true)
    }
}
