import Combine
import Foundation

enum DisplayMode: String, CaseIterable {
    case clock
    case timer
    case stopwatch
}

@MainActor
final class TimerStore: ObservableObject {
    static let defaultDuration = 5 * 60
    static let maxDuration = 99 * 60 + 59
    static let warningThreshold = 30
    static let presetMinutes = [1, 5, 10, 15]

    private static let durationStorageKey = "ppt-timer.duration"

    @Published var mode: DisplayMode = .clock
    @Published var currentTime: Date = Date()

    // Timer state
    @Published var timerDuration: Int
    @Published var timeLeft: Int
    @Published var timerRunning: Bool = false
    @Published var isEditingTimer: Bool = false
    @Published var editInput: String = ""

    // Stopwatch state (milliseconds)
    @Published var stopwatchMs: Int = 0
    @Published var stopwatchRunning: Bool = false

    // Hover state driven by AppKit NSTrackingArea (.activeAlways)
    @Published var isHovered: Bool = false

    // Callbacks into AppDelegate / Window controller
    var onRequestEditFocus: (() -> Void)?
    var onQuitRequested: (() -> Void)?

    private var timerEndDate: Date?
    private var stopwatchStartUptime: TimeInterval = 0
    private var tickTimer: Timer?

    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    init() {
        let saved = Self.loadSavedDuration()
        self.timerDuration = saved
        self.timeLeft = saved
        rescheduleTickTimer()
    }

    deinit {
        tickTimer?.invalidate()
    }

    // MARK: - Computed Display

    var formattedDisplay: String {
        switch mode {
        case .clock:
            return Self.clockFormatter.string(from: currentTime)
        case .timer:
            return Self.formatDuration(timeLeft)
        case .stopwatch:
            return Self.formatStopwatch(stopwatchMs)
        }
    }

    var isTimerFinished: Bool {
        mode == .timer && !isEditingTimer && timeLeft == 0
    }

    var isTimerWarning: Bool {
        mode == .timer && !isEditingTimer && timerRunning && timeLeft > 0 && timeLeft <= Self.warningThreshold
    }

    var isActiveModeRunning: Bool {
        switch mode {
        case .clock: return false
        case .timer: return timerRunning
        case .stopwatch: return stopwatchRunning
        }
    }

    // MARK: - Actions

    func switchMode(_ next: DisplayMode) {
        guard next != mode else { return }
        if isEditingTimer {
            isEditingTimer = false
        }
        if next == .clock {
            currentTime = Date()
        } else if next == .stopwatch && stopwatchRunning {
            stopwatchMs = currentStopwatchElapsedMs()
        }
        mode = next
        rescheduleTickTimer()
    }

    func togglePlayPause() {
        switch mode {
        case .clock:
            break
        case .timer:
            toggleTimer()
        case .stopwatch:
            toggleStopwatch()
        }
    }

    func reset() {
        switch mode {
        case .clock:
            break
        case .timer:
            timerEndDate = nil
            timerRunning = false
            timeLeft = timerDuration
            rescheduleTickTimer()
        case .stopwatch:
            stopwatchStartUptime = 0
            stopwatchRunning = false
            stopwatchMs = 0
            rescheduleTickTimer()
        }
    }

    func selectPreset(minutes: Int) {
        let seconds = minutes * 60
        timerEndDate = nil
        timerRunning = false
        timerDuration = seconds
        timeLeft = seconds
        Self.saveDuration(seconds)
        rescheduleTickTimer()
    }

    func beginEditingTimer() {
        guard mode == .timer, !isEditingTimer else { return }
        if timerRunning {
            timerEndDate = nil
            timerRunning = false
            rescheduleTickTimer()
        }
        editInput = Self.formatDuration(timerDuration)
        isEditingTimer = true
        onRequestEditFocus?()
    }

    func commitEditingTimer() {
        guard isEditingTimer else { return }
        if let parsed = Self.parseDurationInput(editInput) {
            timerDuration = parsed
            timeLeft = parsed
            Self.saveDuration(parsed)
        }
        isEditingTimer = false
    }

    func cancelEditingTimer() {
        isEditingTimer = false
    }

    func handlePPTStatus(_ status: PPTSlideshowStatus) {
        switch status {
        case .started:
            isEditingTimer = false
            mode = .timer
            timeLeft = timerDuration
            timerEndDate = Date().addingTimeInterval(TimeInterval(timerDuration))
            timerRunning = true
            rescheduleTickTimer()
        case .ended:
            if let endDate = timerEndDate {
                let remaining = max(0, Int(ceil(endDate.timeIntervalSinceNow)))
                timeLeft = remaining
                timerEndDate = nil
            }
            timerRunning = false
            rescheduleTickTimer()
        }
    }

    // MARK: - Internal Helpers

    private func toggleTimer() {
        if timerRunning {
            if let endDate = timerEndDate {
                timeLeft = max(0, Int(ceil(endDate.timeIntervalSinceNow)))
            }
            timerEndDate = nil
            timerRunning = false
        } else {
            let startSeconds = timeLeft > 0 ? timeLeft : timerDuration
            if timeLeft <= 0 {
                timeLeft = timerDuration
            }
            timerEndDate = Date().addingTimeInterval(TimeInterval(startSeconds))
            timerRunning = true
        }
        rescheduleTickTimer()
    }

    private func toggleStopwatch() {
        if stopwatchRunning {
            stopwatchMs = currentStopwatchElapsedMs()
            stopwatchRunning = false
        } else {
            stopwatchStartUptime = ProcessInfo.processInfo.systemUptime - (Double(stopwatchMs) / 1000.0)
            stopwatchRunning = true
        }
        rescheduleTickTimer()
    }

    private func currentStopwatchElapsedMs() -> Int {
        max(0, Int((ProcessInfo.processInfo.systemUptime - stopwatchStartUptime) * 1000.0))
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

    private func handleTick() {
        if mode == .clock {
            let now = Date()
            if Int(now.timeIntervalSince1970) != Int(currentTime.timeIntervalSince1970) {
                currentTime = now
            }
        }

        if timerRunning, let endDate = timerEndDate {
            let remaining = max(0, Int(ceil(endDate.timeIntervalSinceNow)))
            if remaining != timeLeft {
                timeLeft = remaining
            }
            if remaining <= 0 {
                timerEndDate = nil
                timerRunning = false
                rescheduleTickTimer()
            }
        }

        if mode == .stopwatch && stopwatchRunning {
            stopwatchMs = currentStopwatchElapsedMs()
        }
    }

    // MARK: - Formatting & Parsing

    static func formatDuration(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    static func formatStopwatch(_ ms: Int) -> String {
        let clamped = max(0, ms)
        let mins = clamped / 60_000
        let secs = (clamped % 60_000) / 1000
        let centis = (clamped % 1000) / 10
        return String(format: "%02d:%02d.%02d", mins, secs, centis)
    }

    static func parseDurationInput(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.contains(":") {
            let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  parts[1].count == 2,
                  let mins = Int(parts[0]),
                  let secs = Int(parts[1]),
                  mins >= 0,
                  (0...59).contains(secs) else {
                return nil
            }
            let total = mins * 60 + secs
            return (1...maxDuration).contains(total) ? total : nil
        }

        guard let mins = Int(trimmed), mins > 0 else { return nil }
        let total = mins * 60
        return (1...maxDuration).contains(total) ? total : nil
    }

    private static func loadSavedDuration() -> Int {
        let saved = UserDefaults.standard.integer(forKey: durationStorageKey)
        if (1...maxDuration).contains(saved) {
            return saved
        }
        return defaultDuration
    }

    private static func saveDuration(_ seconds: Int) {
        UserDefaults.standard.set(seconds, forKey: durationStorageKey)
    }
}
