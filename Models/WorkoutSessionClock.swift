import Foundation

struct WorkoutSessionClock {
    private(set) var accumulatedSeconds: TimeInterval = 0
    private(set) var runningSince: Date?

    init(startedAt: Date = .now) { runningSince = startedAt }

    var isPaused: Bool { runningSince == nil }

    func elapsed(at date: Date = .now) -> TimeInterval {
        accumulatedSeconds + (runningSince.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    mutating func pause(at date: Date = .now) {
        accumulatedSeconds = elapsed(at: date)
        runningSince = nil
    }

    mutating func resume(at date: Date = .now) {
        guard isPaused else { return }
        runningSince = date
    }
}
