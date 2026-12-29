import AppKit
import Foundation

public enum PPTSlideshowStatus: Equatable, Sendable {
    case started
    case ended
}

public enum PPTPollOutput: Equatable, Sendable {
    case active
    case inactive
    case notRunning
    case error
}

public final class PPTMonitor {
    private let pollInterval: TimeInterval
    private let initialScriptTimeout: TimeInterval
    private let scriptTimeout: TimeInterval
    private let onStatusChange: @Sendable (PPTSlideshowStatus) -> Void

    private let queue = DispatchQueue(label: "com.ppttimer.ppt-monitor", qos: .utility)
    private var isStopped = false
    private var isSlideshowActive = false
    private var hasCompletedFirstCheck = false
    private var pendingWorkItem: DispatchWorkItem?
    private var timeoutWorkItem: DispatchWorkItem?
    private var currentProcess: Process?

    private static let powerPointBundleId = "com.microsoft.Powerpoint"
    private static let powerPointAppName = "Microsoft PowerPoint"

    // Talks only to Microsoft PowerPoint (no System Events permission required)
    private static let checkScript = """
    if application "Microsoft PowerPoint" is running then
        tell application "Microsoft PowerPoint"
            try
                if (count of slide show windows) > 0 then
                    return "true"
                else
                    return "false"
                end if
            on error
                return "error"
            end try
        end tell
    else
        return "not-running"
    end if
    """

    public init(
        pollInterval: TimeInterval = 2.0,
        initialScriptTimeout: TimeInterval = 60.0,
        scriptTimeout: TimeInterval = 5.0,
        onStatusChange: @escaping @Sendable (PPTSlideshowStatus) -> Void
    ) {
        self.pollInterval = pollInterval
        self.initialScriptTimeout = initialScriptTimeout
        self.scriptTimeout = scriptTimeout
        self.onStatusChange = onStatusChange
    }

    public func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.isStopped = false
            self.runCheck()
        }
    }

    public func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.isStopped = true
            self.pendingWorkItem?.cancel()
            self.pendingWorkItem = nil
            self.timeoutWorkItem?.cancel()
            self.timeoutWorkItem = nil
            if let proc = self.currentProcess, proc.isRunning {
                proc.terminate()
            }
            self.currentProcess = nil
        }
    }

    // MARK: - Pure State Machine (Unit Testable)

    static func parseOutput(_ raw: String) -> PPTPollOutput {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "true":
            return .active
        case "false":
            return .inactive
        case "not-running":
            return .notRunning
        default:
            return .error
        }
    }

    static func transition(
        currentActive: Bool,
        output: PPTPollOutput
    ) -> (nextActive: Bool, event: PPTSlideshowStatus?) {
        switch output {
        case .active:
            return currentActive ? (true, nil) : (true, .started)
        case .inactive, .notRunning:
            return currentActive ? (false, .ended) : (false, nil)
        case .error:
            // Preserve previous state so transient AppleScript errors never reset a running timer
            return (currentActive, nil)
        }
    }

    static func effectiveTimeout(
        hasCompletedFirstCheck: Bool,
        initialTimeout: TimeInterval = 60.0,
        regularTimeout: TimeInterval = 5.0
    ) -> TimeInterval {
        hasCompletedFirstCheck ? regularTimeout : initialTimeout
    }

    // MARK: - Internal Polling (Non-Blocking)

    private static func isPowerPointRunning() -> Bool {
        if !NSRunningApplication.runningApplications(withBundleIdentifier: powerPointBundleId).isEmpty {
            return true
        }
        return NSWorkspace.shared.runningApplications.contains {
            $0.localizedName == powerPointAppName
        }
    }

    private func scheduleNext() {
        guard !isStopped else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.runCheck()
        }
        pendingWorkItem = work
        queue.asyncAfter(deadline: .now() + pollInterval, execute: work)
    }

    private func applyPollOutput(_ output: PPTPollOutput) {
        let result = Self.transition(currentActive: isSlideshowActive, output: output)
        isSlideshowActive = result.nextActive
        if let event = result.event {
            onStatusChange(event)
        }
    }

    private func runCheck() {
        guard !isStopped else { return }

        // Avoid spawning osascript at all when PowerPoint is not running
        guard Self.isPowerPointRunning() else {
            applyPollOutput(.notRunning)
            scheduleNext()
            return
        }

        let process = Process()
        let outputPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", Self.checkScript]
        process.standardOutput = outputPipe
        process.standardError = FileHandle.nullDevice

        currentProcess = process

        let timeoutWork = DispatchWorkItem { [weak self, weak process] in
            guard let self, let proc = process, self.currentProcess === proc else { return }
            if proc.isRunning {
                proc.terminate()
            }
        }
        timeoutWorkItem = timeoutWork

        process.terminationHandler = { [weak self] finishedProcess in
            self?.queue.async { [weak self] in
                guard let self else { return }
                self.timeoutWorkItem?.cancel()
                self.timeoutWorkItem = nil

                if self.currentProcess === finishedProcess {
                    self.currentProcess = nil
                }

                guard !self.isStopped else { return }

                let output: PPTPollOutput
                if finishedProcess.terminationStatus == 0 {
                    let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
                    let text = String(data: data, encoding: .utf8) ?? ""
                    output = Self.parseOutput(text)
                    if output == .active || output == .inactive {
                        self.hasCompletedFirstCheck = true
                    }
                } else {
                    output = .error
                }

                self.applyPollOutput(output)
                self.scheduleNext()
            }
        }

        let activeTimeout = Self.effectiveTimeout(
            hasCompletedFirstCheck: hasCompletedFirstCheck,
            initialTimeout: initialScriptTimeout,
            regularTimeout: scriptTimeout
        )

        do {
            try process.run()
            queue.asyncAfter(deadline: .now() + activeTimeout, execute: timeoutWork)
        } catch {
            timeoutWork.cancel()
            timeoutWorkItem = nil
            currentProcess = nil
            applyPollOutput(.error)
            scheduleNext()
        }
    }
}
