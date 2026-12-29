import Foundation
@testable import PPTTimerCore

// Zero-dependency test harness so tests run with Xcode Command Line Tools alone (`swift run PPTTimerTests`)
private var passedCount = 0
private var failedCount = 0

private func expectEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String = "",
    file: String = #fileID,
    line: Int = #line
) {
    if actual == expected {
        passedCount += 1
    } else {
        failedCount += 1
        let note = message.isEmpty ? "" : " (\(message))"
        fputs("FAIL [\(file):\(line)] expected \(expected), got \(actual)\(note)\n", stderr)
    }
}

private func expectTrue(
    _ condition: Bool,
    _ message: String = "",
    file: String = #fileID,
    line: Int = #line
) {
    expectEqual(condition, true, message, file: file, line: line)
}

private func expectFalse(
    _ condition: Bool,
    _ message: String = "",
    file: String = #fileID,
    line: Int = #line
) {
    expectEqual(condition, false, message, file: file, line: line)
}

private func expectNil<T>(
    _ value: T?,
    _ message: String = "",
    file: String = #fileID,
    line: Int = #line
) {
    if value == nil {
        passedCount += 1
    } else {
        failedCount += 1
        let note = message.isEmpty ? "" : " (\(message))"
        fputs("FAIL [\(file):\(line)] expected nil, got \(String(describing: value))\(note)\n", stderr)
    }
}

@main
struct PPTTimerTestRunner {
    @MainActor
    static func main() {
        runTest("parseValidDurationInputs", testParseValidDurationInputs)
        runTest("parseChineseFullWidthColon", testParseChineseFullWidthColon)
        runTest("parseRejectsOverflowAndInvalidInputs", testParseRejectsOverflowAndInvalidInputs)
        runTest("pptMonitorParseOutput", testPPTMonitorParseOutput)
        runTest("pptMonitorTransitionsPreserveStateOnError", testPPTMonitorTransitionsPreserveStateOnError)
        runTest("pptMonitorEffectiveTimeout", testPPTMonitorEffectiveTimeout)
        runTest("clickingDigitsWhileRunningDoesNotInterruptCountdown", testClickingDigitsWhileRunningDoesNotInterruptCountdown)
        runTest("editingWhenPausedUpdatesDurationAndFiresFocusCallbacks", testEditingWhenPausedUpdatesDurationAndFiresFocusCallbacks)
        runTest("unsavedEditIsCommittedWhenSlideshowStarts", testUnsavedEditIsCommittedWhenSlideshowStarts)
        runTest("monotonicCountdownFinishesAndRestartsOnPlay", testMonotonicCountdownFinishesAndRestartsOnPlay)
        runTest("pptSlideshowStartAndEnd", testPPTSlideshowStartAndEnd)

        print("Test summary: \(passedCount) assertions passed, \(failedCount) failed.")
        if failedCount > 0 {
            exit(1)
        }
    }

    @MainActor
    private static func runTest(_ name: String, _ body: @MainActor () -> Void) {
        let beforeFailed = failedCount
        body()
        let status = (failedCount == beforeFailed) ? "PASS" : "FAIL"
        print("[\(status)] \(name)")
    }

    // MARK: - Duration Input Parsing

    private static func testParseValidDurationInputs() {
        expectEqual(TimerStore.parseDurationInput("5:30"), 330)
        expectEqual(TimerStore.parseDurationInput("05:30"), 330)
        expectEqual(TimerStore.parseDurationInput("0:01"), 1)
        expectEqual(TimerStore.parseDurationInput("00:45"), 45)
        expectEqual(TimerStore.parseDurationInput("99:59"), 5999)
        expectEqual(TimerStore.parseDurationInput("5"), 300)
        expectEqual(TimerStore.parseDurationInput(" 15 "), 900)
        expectEqual(TimerStore.parseDurationInput("99"), 5940)
    }

    private static func testParseChineseFullWidthColon() {
        expectEqual(TimerStore.parseDurationInput("5：30"), 330)
        expectEqual(TimerStore.parseDurationInput("00：10"), 10)
        expectEqual(TimerStore.parseDurationInput(" 12：00 "), 720)
    }

    private static func testParseRejectsOverflowAndInvalidInputs() {
        // Must not crash with integer overflow
        expectNil(TimerStore.parseDurationInput("999999999999999999"))
        expectNil(TimerStore.parseDurationInput("999999999999999999:00"))
        expectNil(TimerStore.parseDurationInput("99999999999999999999999999999"))

        // Out-of-range values
        expectNil(TimerStore.parseDurationInput("100"))
        expectNil(TimerStore.parseDurationInput("100:00"))
        expectNil(TimerStore.parseDurationInput("0"))
        expectNil(TimerStore.parseDurationInput("0:00"))
        expectNil(TimerStore.parseDurationInput("00:00"))
        expectNil(TimerStore.parseDurationInput("5:60"))

        // Malformed inputs
        expectNil(TimerStore.parseDurationInput(""))
        expectNil(TimerStore.parseDurationInput("   "))
        expectNil(TimerStore.parseDurationInput("-5"))
        expectNil(TimerStore.parseDurationInput("-5:10"))
        expectNil(TimerStore.parseDurationInput("+5:10"))
        expectNil(TimerStore.parseDurationInput("5:5"))
        expectNil(TimerStore.parseDurationInput("5abc"))
        expectNil(TimerStore.parseDurationInput("1:2:3"))
        expectNil(TimerStore.parseDurationInput(":30"))
    }

    // MARK: - PPTMonitor State Transitions

    private static func testPPTMonitorParseOutput() {
        expectEqual(PPTMonitor.parseOutput("true\n"), .active)
        expectEqual(PPTMonitor.parseOutput("false"), .inactive)
        expectEqual(PPTMonitor.parseOutput("not-running\n"), .notRunning)
        expectEqual(PPTMonitor.parseOutput("error"), .error)
        expectEqual(PPTMonitor.parseOutput(""), .error)
        expectEqual(PPTMonitor.parseOutput("unexpected"), .error)
    }

    private static func testPPTMonitorTransitionsPreserveStateOnError() {
        let started = PPTMonitor.transition(currentActive: false, output: .active)
        expectTrue(started.nextActive)
        expectEqual(started.event, .started)

        // Active -> error keeps active == true and emits NO event (prevents mid-talk reset)
        let hiccup = PPTMonitor.transition(currentActive: true, output: .error)
        expectTrue(hiccup.nextActive)
        expectNil(hiccup.event)

        // Recovery after error: active -> active emits NO event (no spurious restart)
        let recovered = PPTMonitor.transition(currentActive: hiccup.nextActive, output: .active)
        expectTrue(recovered.nextActive)
        expectNil(recovered.event)

        let ended = PPTMonitor.transition(currentActive: true, output: .inactive)
        expectFalse(ended.nextActive)
        expectEqual(ended.event, .ended)

        let quit = PPTMonitor.transition(currentActive: true, output: .notRunning)
        expectFalse(quit.nextActive)
        expectEqual(quit.event, .ended)

        let idleError = PPTMonitor.transition(currentActive: false, output: .error)
        expectFalse(idleError.nextActive)
        expectNil(idleError.event)
    }

    private static func testPPTMonitorEffectiveTimeout() {
        expectEqual(PPTMonitor.effectiveTimeout(hasCompletedFirstCheck: false), 60.0)
        expectEqual(PPTMonitor.effectiveTimeout(hasCompletedFirstCheck: true), 5.0)
    }

    // MARK: - TimerStore Behavior

    @MainActor
    private static func testClickingDigitsWhileRunningDoesNotInterruptCountdown() {
        var fakeUptime: TimeInterval = 1000
        let suiteName = "com.ppttimer.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = TimerStore(defaults: defaults, uptimeProvider: { fakeUptime })
        store.switchMode(.timer)
        store.selectPreset(minutes: 5)
        store.togglePlayPause()

        expectTrue(store.timerRunning)

        fakeUptime += 10
        store.handleTick()
        expectEqual(store.timeLeft, 290)

        // Clicking digits while running must be ignored
        store.beginEditingTimer()
        expectFalse(store.isEditingTimer)
        expectTrue(store.timerRunning)
        expectEqual(store.timeLeft, 290)
    }

    @MainActor
    private static func testEditingWhenPausedUpdatesDurationAndFiresFocusCallbacks() {
        let suiteName = "com.ppttimer.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = TimerStore(defaults: defaults)
        var beganFocus = 0
        var endedFocus = 0
        store.onRequestEditFocus = { beganFocus += 1 }
        store.onEndEditFocus = { endedFocus += 1 }

        store.switchMode(.timer)
        store.beginEditingTimer()
        expectTrue(store.isEditingTimer)
        expectEqual(beganFocus, 1)

        store.editInput = "3：30"
        store.commitEditingTimer()

        expectFalse(store.isEditingTimer)
        expectEqual(endedFocus, 1)
        expectEqual(store.timerDuration, 210)
        expectEqual(store.timeLeft, 210)
    }

    @MainActor
    private static func testUnsavedEditIsCommittedWhenSlideshowStarts() {
        let suiteName = "com.ppttimer.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = TimerStore(defaults: defaults)
        var endedFocus = 0
        store.onEndEditFocus = { endedFocus += 1 }

        // Valid unsaved edit should be committed and used for countdown
        store.switchMode(.timer)
        store.selectPreset(minutes: 5)
        store.beginEditingTimer()
        store.editInput = "10:00"
        store.handlePPTStatus(.started)

        expectFalse(store.isEditingTimer)
        expectEqual(endedFocus, 1)
        expectTrue(store.timerRunning)
        expectEqual(store.timerDuration, 600)
        expectEqual(store.timeLeft, 600)

        // Invalid unsaved edit should fall back to previous duration (600)
        store.handlePPTStatus(.ended)
        store.beginEditingTimer()
        store.editInput = "invalid"
        store.handlePPTStatus(.started)

        expectFalse(store.isEditingTimer)
        expectEqual(endedFocus, 2)
        expectTrue(store.timerRunning)
        expectEqual(store.timerDuration, 600)
        expectEqual(store.timeLeft, 600)
    }

    @MainActor
    private static func testMonotonicCountdownFinishesAndRestartsOnPlay() {
        var fakeUptime: TimeInterval = 500
        let suiteName = "com.ppttimer.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = TimerStore(defaults: defaults, uptimeProvider: { fakeUptime })
        store.switchMode(.timer)
        store.selectPreset(minutes: 1)
        store.togglePlayPause()

        fakeUptime += 60
        store.handleTick()

        expectEqual(store.timeLeft, 0)
        expectFalse(store.timerRunning)
        expectTrue(store.isTimerFinished)

        store.togglePlayPause()
        expectTrue(store.timerRunning)
        expectEqual(store.timeLeft, 60)
    }

    @MainActor
    private static func testPPTSlideshowStartAndEnd() {
        var fakeUptime: TimeInterval = 200
        let suiteName = "com.ppttimer.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = TimerStore(defaults: defaults, uptimeProvider: { fakeUptime })
        store.selectPreset(minutes: 5)
        store.switchMode(.clock)

        store.handlePPTStatus(.started)
        expectEqual(store.mode, .timer)
        expectTrue(store.timerRunning)
        expectEqual(store.timeLeft, 300)

        fakeUptime += 25
        store.handlePPTStatus(.ended)
        expectFalse(store.timerRunning)
        expectEqual(store.timeLeft, 275)
    }
}
