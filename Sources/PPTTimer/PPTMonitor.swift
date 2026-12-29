import Foundation

enum PPTSlideshowStatus: Sendable {
    case started
    case ended
}

final class PPTMonitor {
    private let pollInterval: TimeInterval
    private let scriptTimeout: TimeInterval
    private let onStatusChange: @Sendable (PPTSlideshowStatus) -> Void

    private let queue = DispatchQueue(label: "com.ppttimer.ppt-monitor", qos: .utility)
    private var isStopped = false
    private var isSlideshowActive = false
    private var pendingWorkItem: DispatchWorkItem?
    private var currentProcess: Process?

    private static let checkScript = """
    tell application "System Events"
        set appRunning to (name of processes) contains "Microsoft PowerPoint"
    end tell
    if appRunning then
        tell application "Microsoft PowerPoint"
            try
                set winCount to count of slide show windows
                if winCount > 0 then
                    return "true"
                else
                    return "false"
                end if
            on error
                return "false"
            end try
        end tell
    else
        return "not-running"
    end if
    """

    init(
        pollInterval: TimeInterval = 2.0,
        scriptTimeout: TimeInterval = 5.0,
        onStatusChange: @escaping @Sendable (PPTSlideshowStatus) -> Void
    ) {
        self.pollInterval = pollInterval
        self.scriptTimeout = scriptTimeout
        self.onStatusChange = onStatusChange
    }

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.isStopped = false
            self.runCheck()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.isStopped = true
            self.pendingWorkItem?.cancel()
            self.pendingWorkItem = nil
            if let proc = self.currentProcess, proc.isRunning {
                proc.terminate()
            }
            self.currentProcess = nil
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

    private func runCheck() {
        guard !isStopped else { return }

        let process = Process()
        let outputPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", Self.checkScript]
        process.standardOutput = outputPipe
        process.standardError = FileHandle.nullDevice

        currentProcess = process

        let timeoutWork = DispatchWorkItem { [weak process] in
            if let proc = process, proc.isRunning {
                proc.terminate()
            }
        }

        do {
            try process.run()
        } catch {
            currentProcess = nil
            scheduleNext()
            return
        }

        queue.asyncAfter(deadline: .now() + scriptTimeout, execute: timeoutWork)
        process.waitUntilExit()
        timeoutWork.cancel()

        currentProcess = nil
        guard !isStopped else { return }

        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if process.terminationStatus == 0 {
            let isActiveNow = (output == "true")
            if isActiveNow && !isSlideshowActive {
                isSlideshowActive = true
                onStatusChange(.started)
            } else if !isActiveNow && isSlideshowActive {
                isSlideshowActive = false
                onStatusChange(.ended)
            }
        }

        scheduleNext()
    }
}
