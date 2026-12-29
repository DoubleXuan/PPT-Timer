import Combine
import Foundation

public enum DisplayMode: String, CaseIterable {
    case clock
    case timer
    case stopwatch
}

@MainActor
public final class TimerStore: ObservableObject {
    nonisolated public static let defaultDuration = 5 * 60
    nonisolated public static let maxMinutes = 99
    nonisolated public static let maxDuration = maxMinutes * 60 + 59
    nonisolated public static let warningThreshold = 30
    nonisolated public static let presetMinutes = [1, 5, 10, 15]

    private static let durationStorageKey = "ppt-timer.duration"

    @Published public var mode: DisplayMode = .clock
    @Published public var currentTime: Date = Date()

    // Timer state
    @Published public var timerDuration: Int
    @Published public var timeLeft: Int
    @Published public var timerRunning: Bool = false
    @Published public var isEditingTimer: Bool = false
    @Published public var editInput: String = ""

    // Stopwatch state (milliseconds)
    @Published public var stopwatchMs: Int = 0
    @Published public var stopwatchRunning: Bool = false

    // Hover state driven by AppKit NSTrackingArea (.activeAlways)
    @Published public var isHovered: Bool = false

    // Callbacks into AppDelegate / Window controller
    public var onRequestEditFocus: (() -> Void)?
    public var onEndEditFocus: (() -> Void)?
    public var onQuitRequested: (() -> Void)?

    private let defaults: UserDefaults
    private let clockProvider: () -> TimeInterval

    nonisolated private static let clockOrigin = ContinuousClock.now

    nonisolated public static func defaultClockSeconds() -> TimeInterval {
        let elapsed = clockOrigin.duration(to: ContinuousClock.now)
        let (seconds, attoseconds) = elapsed.components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1_000_000_000_000_000_000.0
    }

    private var timerEndTime: TimeInterval?
    private var stopwatchStartTime: TimeInterval = 0
    private var tickTimer: Timer?

    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    public init(
        defaults: UserDefaults = .standard,
        uptimeProvider: @escaping () -> TimeInterval = { TimerStore.defaultClockSeconds() }
    ) {
        self.defaults = defaults
        self.clockProvider = uptimeProvider
        let saved = Self.loadSavedDuration(from: defaults)
        self.timerDuration = saved
        self.timeLeft = saved
        rescheduleTickTimer()
    }

    deinit {
        tickTimer?.invalidate()
    }

    // MARK: - Computed Display

    public var formattedDisplay: String {
        switch mode {
        case .clock:
            return Self.clockFormatter.string(from: currentTime)
        case .timer:
            return Self.formatDuration(timeLeft)
        case .stopwatch:
            return Self.formatStopwatch(stopwatchMs)
        }
    }

    public var isTimerFinished: Bool {
        mode == .timer && !isEditingTimer && timeLeft == 0
    }

    public var isTimerWarning: Bool {
        mode == .timer && !isEditingTimer && timerRunning && timeLeft > 0 && timeLeft <= Self.warningThreshold
    }

    public var isActiveModeRunning: Bool {
        switch mode {
        case .clock: return false
        case .timer: return timerRunning
        case .stopwatch: return stopwatchRunning
        }
    }

    // MARK: - Actions

    public func switchMode(_ next: DisplayMode) {
        guard next != mode else { return }
        if isEditingTimer {
            isEditingTimer = false
            onEndEditFocus?()
        }
        if next == .clock {
            currentTime = Date()
        } else if next == .stopwatch && stopwatchRunning {
            stopwatchMs = currentStopwatchElapsedMs()
        }
        mode = next
        rescheduleTickTimer()
    }

    public func togglePlayPause() {
        switch mode {
        case .clock:
            break
        case .timer:
            toggleTimer()
        case .stopwatch:
            toggleStopwatch()
        }
    }

    public func reset() {
        switch mode {
        case .clock:
            break
        case .timer:
            timerEndTime = nil
            timerRunning = false
            timeLeft = timerDuration
            rescheduleTickTimer()
        case .stopwatch:
            stopwatchStartTime = 0
            stopwatchRunning = false
            stopwatchMs = 0
            rescheduleTickTimer()
        }
    }

    public func selectPreset(minutes: Int) {
        let seconds = minutes * 60
        timerEndTime = nil
        timerRunning = false
        timerDuration = seconds
        timeLeft = seconds
        saveDuration(seconds)
        rescheduleTickTimer()
    }

    public func beginEditingTimer() {
        // Ignore clicks on digits while countdown is running to avoid accidental interruption
        guard mode == .timer, !timerRunning, !isEditingTimer else { return }
        editInput = Self.formatDuration(timerDuration)
        isEditingTimer = true
        onRequestEditFocus?()
    }

    public func commitEditingTimer() {
        guard isEditingTimer else { return }
        if let parsed = Self.parseDurationInput(editInput) {
            timerDuration = parsed
            timeLeft = parsed
            saveDuration(parsed)
        }
        isEditingTimer = false
        onEndEditFocus?()
    }

    public func cancelEditingTimer() {
        guard isEditingTimer else { return }
        isEditingTimer = false
        onEndEditFocus?()
    }

    public func handlePPTStatus(_ status: PPTSlideshowStatus) {
        switch status {
        case .started:
            if isEditingTimer {
                commitEditingTimer()
            }
            mode = .timer
            timeLeft = timerDuration
            timerEndTime = clockProvider() + TimeInterval(timerDuration)
            timerRunning = true
            rescheduleTickTimer()
        case .ended:
            if let endTime = timerEndTime {
                let remaining = max(0, Int(ceil(endTime - clockProvider())))
                timeLeft = remaining
                timerEndTime = nil
            }
            timerRunning = false
            rescheduleTickTimer()
        }
    }

    // MARK: - Internal Helpers

    func handleTick() {
        if mode == .clock {
            let now = Date()
            if Int(now.timeIntervalSince1970) != Int(currentTime.timeIntervalSince1970) {
                currentTime = now
            }
        }

        if timerRunning, let endTime = timerEndTime {
            let remaining = max(0, Int(ceil(endTime - clockProvider())))
            if remaining != timeLeft {
                timeLeft = remaining
            }
            if remaining <= 0 {
                timerEndTime = nil
                timerRunning = false
                rescheduleTickTimer()
            }
        }

        if mode == .stopwatch && stopwatchRunning {
            stopwatchMs = currentStopwatchElapsedMs()
        }
    }

    private func toggleTimer() {
        if timerRunning {
            if let endTime = timerEndTime {
                timeLeft = max(0, Int(ceil(endTime - clockProvider())))
            }
            timerEndTime = nil
            timerRunning = false
        } else {
            let startSeconds = timeLeft > 0 ? timeLeft : timerDuration
            if timeLeft <= 0 {
                timeLeft = timerDuration
            }
            timerEndTime = clockProvider() + TimeInterval(startSeconds)
            timerRunning = true
        }
        rescheduleTickTimer()
    }

    private func toggleStopwatch() {
        if stopwatchRunning {
            stopwatchMs = currentStopwatchElapsedMs()
            stopwatchRunning = false
        } else {
            stopwatchStartTime = clockProvider() - (Double(stopwatchMs) / 1000.0)
            stopwatchRunning = true
        }
        rescheduleTickTimer()
    }

    private func currentStopwatchElapsedMs() -> Int {
        max(0, Int((clockProvider() - stopwatchStartTime) * 1000.0))
    }

    private func rescheduleTickTimer() {
        tickTimer?.invalidate()
        tickTimer = nil

        let needsFastTick = (mode == .stopwatch && stopwatchRunning)
        let needsMediumTick = timerRunning || mode == .clock

        guard needsFastTick || needsMediumTick else { return }

        let interval: TimeInterval = needsFastTick ? 0.033 : 0.2
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    // MARK: - Formatting & Parsing

    nonisolated public static func formatDuration(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    nonisolated public static func formatStopwatch(_ ms: Int) -> String {
        let clamped = max(0, ms)
        let mins = clamped / 60_000
        let secs = (clamped % 60_000) / 1000
        let centis = (clamped % 1000) / 10
        return String(format: "%02d:%02d.%02d", mins, secs, centis)
    }

    nonisolated public static func parseDurationInput(_ raw: String) -> Int? {
        let normalized = raw
            .replacingOccurrences(of: "：", with: ":")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }

        if normalized.contains(":") {
            let parts = normalized.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  !parts[0].isEmpty,
                  parts[1].count == 2,
                  parts[0].allSatisfy({ $0.isASCII && $0.isNumber }),
                  parts[1].allSatisfy({ $0.isASCII && $0.isNumber }),
                  let mins = Int(parts[0]),
                  let secs = Int(parts[1]),
                  (0...maxMinutes).contains(mins),
                  (0...59).contains(secs) else {
                return nil
            }
            let total = mins * 60 + secs
            return total >= 1 ? total : nil
        }

        guard normalized.allSatisfy({ $0.isASCII && $0.isNumber }),
              let mins = Int(normalized),
              (1...maxMinutes).contains(mins) else {
            return nil
        }
        return mins * 60
    }

    private static func loadSavedDuration(from defaults: UserDefaults) -> Int {
        let saved = defaults.integer(forKey: durationStorageKey)
        if (1...maxDuration).contains(saved) {
            return saved
        }
        return defaultDuration
    }

    private func saveDuration(_ seconds: Int) {
        defaults.set(seconds, forKey: Self.durationStorageKey)
    }
}
