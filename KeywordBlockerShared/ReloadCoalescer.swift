import Foundation

/// Runs Safari reloads one at a time, at least `minimumGap` seconds apart.
///
/// Why: Safari can keep stale rules when `reloadContentBlocker` calls overlap or repeat
/// quickly (FB17959360). So:
///  - Nothing running → the reload starts (after the gap, if the last one just ended).
///  - One running → the request waits for ONE shared follow-up reload. Any number of
///    requests that arrive meanwhile join that same follow-up.
///  - When the follow-up's turn comes it runs only if `isStillNeeded()` (or any of its
///    requests was forced, e.g. the user's "Reload in Safari" button). A list edit made
///    while a reload ran still gets its reload; a duplicate launch/foreground one doesn't.
@MainActor
public final class ReloadCoalescer {
    public typealias Operation = @MainActor () async -> ReloadPolicy.Outcome

    public let minimumGap: TimeInterval
    private let clock: @MainActor () -> Date
    private let sleep: @MainActor (TimeInterval) async -> Void
    private let isStillNeeded: @MainActor () -> Bool
    private let operation: Operation

    private var inFlight: Task<ReloadPolicy.Outcome?, Never>?
    private var followUp: Task<ReloadPolicy.Outcome?, Never>?
    private var followUpForced = false
    private var lastFinishedAt: Date?

    /// Reloads actually started (for tests and logs).
    public private(set) var runCount = 0

    public init(
        minimumGap: TimeInterval = ReloadPolicy.minimumGap,
        clock: @escaping @MainActor () -> Date = { Date() },
        sleep: @escaping @MainActor (TimeInterval) async -> Void = { seconds in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        },
        isStillNeeded: @escaping @MainActor () -> Bool = { true },
        operation: @escaping Operation
    ) {
        self.minimumGap = minimumGap
        self.clock = clock
        self.sleep = sleep
        self.isStillNeeded = isStillNeeded
        self.operation = operation
    }

    /// Is a reload running right now?
    public var isBusy: Bool { inFlight != nil }

    /// Asks for a reload. Returns its outcome, or `nil` if a queued follow-up was
    /// skipped because the reload that just ran already covered it.
    @discardableResult
    public func request(force: Bool = false) async -> ReloadPolicy.Outcome? {
        if let followUp {
            followUpForced = followUpForced || force
            return await followUp.value
        }
        if let running = inFlight {
            followUpForced = force
            let task = Task { @MainActor () -> ReloadPolicy.Outcome? in
                _ = await running.value
                // The earlier reload is done: this follow-up is now the one in flight.
                self.inFlight = self.followUp
                self.followUp = nil
                let forced = self.followUpForced
                self.followUpForced = false
                let outcome: ReloadPolicy.Outcome?
                if forced || self.isStillNeeded() {
                    outcome = await self.runSpaced()
                } else {
                    outcome = nil
                }
                if self.followUp == nil { self.inFlight = nil }
                return outcome
            }
            followUp = task
            return await task.value
        }
        let task = Task { @MainActor () -> ReloadPolicy.Outcome? in
            let outcome = await self.runSpaced()
            if self.followUp == nil { self.inFlight = nil }
            return outcome
        }
        inFlight = task
        return await task.value
    }

    private func runSpaced() async -> ReloadPolicy.Outcome {
        if let last = lastFinishedAt {
            let wait = minimumGap - clock().timeIntervalSince(last)
            if wait > 0 { await sleep(wait) }
        }
        runCount += 1
        let outcome = await operation()
        lastFinishedAt = clock()
        return outcome
    }
}
