import AppKit
import SwiftUI

public final class FloatingPanel: NSPanel {
    public static let panelWidth: CGFloat = 256
    public static let panelHeight: CGFloat = 172

    private static let posXKey = "ppt-timer.window.x"
    private static let posYKey = "ppt-timer.window.y"
    private static let hasPosKey = "ppt-timer.window.hasPosition"

    private var saveWorkItem: DispatchWorkItem?
    private var moveObserver: NSObjectProtocol?

    public init<Content: View>(rootView: Content) {
        let initialOrigin = Self.loadInitialOrigin()
        let contentRect = NSRect(
            x: initialOrigin.x,
            y: initialOrigin.y,
            width: Self.panelWidth,
            height: Self.panelHeight
        )

        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        level = .screenSaver
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = true
        animationBehavior = .none

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        contentView = hostingView

        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: self,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleSavePosition()
        }
    }

    deinit {
        if let observer = moveObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        saveWorkItem?.cancel()
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }

    /// Make panel key for inline editing without activating the app, keeping PowerPoint active.
    public func beginTextInput() {
        makeKeyAndOrderFront(nil)
    }

    /// Relinquish key window status cleanly so keyboard events return to the active app (e.g. PowerPoint).
    public func endTextInput() {
        makeFirstResponder(nil)
        if isKeyWindow {
            orderOut(nil)
            orderFrontRegardless()
        }
    }

    public func resetToDefaultPosition() {
        let origin = Self.defaultOrigin()
        setFrameOrigin(origin)
        savePositionNow()
        orderFrontRegardless()
    }

    public func savePositionNow() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        let defaults = UserDefaults.standard
        defaults.set(Double(frame.origin.x), forKey: Self.posXKey)
        defaults.set(Double(frame.origin.y), forKey: Self.posYKey)
        defaults.set(true, forKey: Self.hasPosKey)
    }

    private func scheduleSavePosition() {
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.savePositionNow()
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private static func defaultOrigin() -> NSPoint {
        let screen = NSScreen.screens.first ?? NSScreen.main
        guard let visible = screen?.visibleFrame else {
            return NSPoint(x: 100, y: 100)
        }
        return NSPoint(
            x: visible.maxX - panelWidth - 20,
            y: visible.maxY - panelHeight - 24
        )
    }

    private static func loadInitialOrigin() -> NSPoint {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: hasPosKey) else {
            return defaultOrigin()
        }

        let x = defaults.double(forKey: posXKey)
        let y = defaults.double(forKey: posYKey)
        guard x.isFinite, y.isFinite else {
            return defaultOrigin()
        }

        let candidateRect = NSRect(x: x, y: y, width: panelWidth, height: panelHeight)
        let isVisibleOnAnyScreen = NSScreen.screens.contains { screen in
            let intersection = screen.visibleFrame.intersection(candidateRect)
            return intersection.width >= 60 && intersection.height >= 40
        }

        return isVisibleOnAnyScreen ? NSPoint(x: x, y: y) : defaultOrigin()
    }
}
