import AppKit
import PPTTimerCore
import SwiftUI

private let showExistingInstanceNotification = Notification.Name("com.ppttimer.app.showExistingInstance")

@main
struct PPTTimerMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = TimerStore()
    private var panel: FloatingPanel?
    private var statusItem: NSStatusItem?
    private var pptMonitor: PPTMonitor?
    private var reopenObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Enforce single instance
        if let bundleId = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication
                .runningApplications(withBundleIdentifier: bundleId)
                .filter { $0 != NSRunningApplication.current }
            if !others.isEmpty {
                DistributedNotificationCenter.default().post(
                    name: showExistingInstanceNotification,
                    object: nil
                )
                NSApp.terminate(nil)
                return
            }
        }

        reopenObserver = DistributedNotificationCenter.default().addObserver(
            forName: showExistingInstanceNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.panel?.orderFrontRegardless()
            }
        }

        setupPanel()
        setupStatusBar()
        setupPPTMonitor()
    }

    func applicationWillTerminate(_ notification: Notification) {
        panel?.savePositionNow()
        pptMonitor?.stop()
        if let observer = reopenObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    private func setupPanel() {
        let floatingPanel = FloatingPanel(rootView: TimerView(store: store))
        store.onRequestEditFocus = { [weak floatingPanel] in
            floatingPanel?.beginTextInput()
        }
        store.onEndEditFocus = { [weak floatingPanel] in
            floatingPanel?.endTextInput()
        }
        store.onQuitRequested = {
            NSApp.terminate(nil)
        }
        floatingPanel.orderFrontRegardless()
        self.panel = floatingPanel
    }

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            if let image = NSImage(systemSymbolName: "timer", accessibilityDescription: "PPT Timer") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "⏱"
            }
            button.toolTip = "PPT Timer"
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.statusItem = item
    }

    private func setupPPTMonitor() {
        let monitor = PPTMonitor { [weak self] status in
            Task { @MainActor [weak self] in
                self?.store.handlePPTStatus(status)
            }
        }
        monitor.start()
        self.pptMonitor = monitor
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let isVisible = panel?.isVisible ?? false
        let toggleItem = NSMenuItem(
            title: isVisible ? "隐藏计时器" : "显示计时器",
            action: #selector(togglePanelVisibility),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        let modes: [(DisplayMode, String)] = [
            (.clock, "时钟模式"),
            (.timer, "倒计时模式"),
            (.stopwatch, "秒表模式")
        ]
        for (mode, title) in modes {
            let modeItem = NSMenuItem(
                title: title,
                action: #selector(selectModeFromMenu(_:)),
                keyEquivalent: ""
            )
            modeItem.target = self
            modeItem.representedObject = mode.rawValue
            modeItem.state = (store.mode == mode) ? .on : .off
            menu.addItem(modeItem)
        }

        menu.addItem(.separator())

        let resetPosItem = NSMenuItem(
            title: "重置窗口位置",
            action: #selector(resetWindowPosition),
            keyEquivalent: ""
        )
        resetPosItem.target = self
        menu.addItem(resetPosItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 PPT Timer",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func togglePanelVisibility() {
        guard let panel else { return }
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    @objc private func selectModeFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = DisplayMode(rawValue: raw) else { return }
        store.switchMode(mode)
        panel?.orderFrontRegardless()
    }

    @objc private func resetWindowPosition() {
        panel?.resetToDefaultPosition()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
