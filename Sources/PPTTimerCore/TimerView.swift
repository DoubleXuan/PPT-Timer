import AppKit
import SwiftUI

// MARK: - AppKit Bridges

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct HoverTracker: NSViewRepresentable {
    let onHoverChanged: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingNSView {
        let view = TrackingNSView()
        view.onHoverChanged = onHoverChanged
        return view
    }

    func updateNSView(_ nsView: TrackingNSView, context: Context) {
        nsView.onHoverChanged = onHoverChanged
    }

    final class TrackingNSView: NSView {
        var onHoverChanged: ((Bool) -> Void)?
        private var trackingArea: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func mouseEntered(with event: NSEvent) {
            onHoverChanged?(true)
        }

        override func mouseExited(with event: NSEvent) {
            onHoverChanged?(false)
        }
    }
}

struct InlineDurationField: NSViewRepresentable {
    @Binding var text: String
    let onCommit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.alignment = .center
        field.textColor = .white
        field.font = NSFont.monospacedDigitSystemFont(ofSize: 34, weight: .bold)
        field.placeholderAttributedString = NSAttributedString(
            string: "MM:SS",
            attributes: [
                .foregroundColor: NSColor.white.withAlphaComponent(0.35),
                .font: NSFont.monospacedDigitSystemFont(ofSize: 34, weight: .bold)
            ]
        )
        field.stringValue = text
        field.delegate = context.coordinator

        DispatchQueue.main.async {
            if let window = field.window {
                window.makeFirstResponder(field)
                field.currentEditor()?.selectAll(nil)
            }
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        private let parent: InlineDurationField
        private var didFinish = false

        init(_ parent: InlineDurationField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                guard !didFinish else { return true }
                didFinish = true
                parent.onCommit()
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                guard !didFinish else { return true }
                didFinish = true
                parent.onCancel()
                return true
            }
            return false
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard !didFinish else { return }
            didFinish = true
            parent.onCommit()
        }
    }
}

// MARK: - Main Timer View

public struct TimerView: View {
    @ObservedObject var store: TimerStore
    @State private var pulseOpacity: Double = 0.35

    public init(store: TimerStore) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            cardContent
                .padding(.top, 10)
            Spacer(minLength: 0)
        }
        .frame(
            width: FloatingPanel.panelWidth,
            height: FloatingPanel.panelHeight,
            alignment: .top
        )
        .background(Color.clear)
        .onChange(of: store.isTimerFinished) { finished in
            if finished {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    pulseOpacity = 0.85
                }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    pulseOpacity = 0.35
                }
            }
        }
    }

    private var cardContent: some View {
        VStack(spacing: 6) {
            // Subtle drag handle
            Capsule()
                .fill(Color.white.opacity(store.isHovered ? 0.45 : 0.22))
                .frame(width: 28, height: 3)
                .padding(.bottom, 1)

            // Main Time Display / Inline Editor
            mainDisplay

            // Hover Controls
            if !store.isEditingTimer && store.isHovered {
                controlsRow
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Timer Presets (Timer mode + Hover + Not Running + Not Editing)
            if store.mode == .timer && store.isHovered && !store.timerRunning && !store.isEditingTimer {
                presetsRow
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .frame(minWidth: 184)
        .background(
            ZStack {
                VisualEffectBackground()
                Color.black.opacity(0.32)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 1)
        )
        .shadow(
            color: store.isTimerFinished
                ? Color.red.opacity(pulseOpacity * 0.55)
                : Color.black.opacity(0.38),
            radius: 12,
            x: 0,
            y: 4
        )
        .background(
            HoverTracker { hovered in
                withAnimation(.easeOut(duration: 0.15)) {
                    store.isHovered = hovered
                }
            }
        )
    }

    @ViewBuilder
    private var mainDisplay: some View {
        if store.isEditingTimer {
            VStack(spacing: 2) {
                InlineDurationField(
                    text: $store.editInput,
                    onCommit: { store.commitEditingTimer() },
                    onCancel: { store.cancelEditingTimer() }
                )
                .frame(width: 132, height: 40)

                Rectangle()
                    .fill(Color.white.opacity(0.8))
                    .frame(width: 120, height: 1.5)
            }
        } else if store.mode == .timer && !store.timerRunning {
            Button(action: { store.beginEditingTimer() }) {
                Text(store.formattedDisplay)
                    .font(.system(size: 36, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(displayTextColor)
                    .padding(.horizontal, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(store.isHovered ? Color.white.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .help("点击编辑倒计时 (MM:SS)")
        } else {
            Text(store.formattedDisplay)
                .font(.system(size: store.mode == .stopwatch ? 29 : 34, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(displayTextColor)
                .frame(minHeight: 40)
        }
    }

    private var controlsRow: some View {
        HStack(spacing: 8) {
            // Mode Switchers
            HStack(spacing: 4) {
                IconControlButton(
                    systemName: "clock",
                    isActive: store.mode == .clock,
                    tooltip: "时钟"
                ) {
                    store.switchMode(.clock)
                }

                IconControlButton(
                    systemName: "timer",
                    isActive: store.mode == .timer,
                    tooltip: "倒计时"
                ) {
                    store.switchMode(.timer)
                }

                IconControlButton(
                    systemName: "stopwatch",
                    isActive: store.mode == .stopwatch,
                    tooltip: "秒表"
                ) {
                    store.switchMode(.stopwatch)
                }
            }

            dividerLine

            // Action Buttons (Timer & Stopwatch)
            if store.mode != .clock {
                HStack(spacing: 4) {
                    IconControlButton(
                        systemName: store.isActiveModeRunning ? "pause.fill" : "play.fill",
                        isActive: false,
                        tooltip: store.isActiveModeRunning ? "暂停" : "开始"
                    ) {
                        store.togglePlayPause()
                    }

                    IconControlButton(
                        systemName: "arrow.counterclockwise",
                        isActive: false,
                        tooltip: "重置"
                    ) {
                        store.reset()
                    }
                }

                dividerLine
            }

            // Quit Button
            IconControlButton(
                systemName: "xmark",
                isActive: false,
                isDanger: true,
                tooltip: "退出 PPT Timer"
            ) {
                store.onQuitRequested?()
            }
        }
    }

    private var presetsRow: some View {
        HStack(spacing: 5) {
            ForEach(TimerStore.presetMinutes, id: \.self) { minutes in
                let isSelected = store.timerDuration == minutes * 60
                Button(action: { store.selectPreset(minutes: minutes) }) {
                    Text("\(minutes)m")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(isSelected ? .white : Color.white.opacity(0.82))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(isSelected ? 0.26 : 0.09))
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var dividerLine: some View {
        Rectangle()
            .fill(Color.white.opacity(0.2))
            .frame(width: 1, height: 14)
    }

    private var displayTextColor: Color {
        if store.isTimerFinished {
            return Color(red: 0.97, green: 0.44, blue: 0.44)
        }
        if store.isTimerWarning {
            return Color(red: 0.98, green: 0.75, blue: 0.15)
        }
        return .white
    }

    private var borderColor: Color {
        if store.isTimerFinished {
            return Color(red: 0.97, green: 0.44, blue: 0.44).opacity(pulseOpacity)
        }
        if store.isTimerWarning {
            return Color(red: 0.98, green: 0.75, blue: 0.15).opacity(0.6)
        }
        return Color.white.opacity(0.18)
    }
}

private struct IconControlButton: View {
    let systemName: String
    let isActive: Bool
    var isDanger: Bool = false
    let tooltip: String
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(iconColor)
                .frame(width: 24, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(backgroundColor)
                )
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { hovered = $0 }
    }

    private var iconColor: Color {
        if isDanger && hovered {
            return Color(red: 1.0, green: 0.8, blue: 0.8)
        }
        return (isActive || hovered) ? .white : Color.white.opacity(0.75)
    }

    private var backgroundColor: Color {
        if isDanger && hovered {
            return Color.red.opacity(0.38)
        }
        if isActive {
            return Color.white.opacity(0.24)
        }
        if hovered {
            return Color.white.opacity(0.15)
        }
        return .clear
    }
}
