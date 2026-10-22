import Foundation

@main
struct WorkoutSessionClockChecks {
    static func main() {
        let start = Date(timeIntervalSince1970: 1000)
        var clock = WorkoutSessionClock(startedAt: start)
        precondition(clock.elapsed(at: start.addingTimeInterval(30)) == 30)
        clock.pause(at: start.addingTimeInterval(30))
        precondition(clock.isPaused)
        precondition(clock.elapsed(at: start.addingTimeInterval(300)) == 30, "Background time must not count as activity")
        clock.pause(at: start.addingTimeInterval(400))
        clock.resume(at: start.addingTimeInterval(500))
        clock.resume(at: start.addingTimeInterval(510))
        precondition(clock.elapsed(at: start.addingTimeInterval(530)) == 60, "Repeated resume cannot reset the running segment")
        clock.pause(at: start.addingTimeInterval(530))
        precondition(clock.elapsed(at: start.addingTimeInterval(800)) == 60)
        let backwardsClock = WorkoutSessionClock(startedAt: start)
        precondition(backwardsClock.elapsed(at: start.addingTimeInterval(-30)) == 0)
        print("Workout session clock checks passed")
    }
}
