import AppKit
import SwiftUI

// MARK: - Model

final class HUDModel: ObservableObject {
    enum Mode {
        case hidden
        case recording
        case processing
        case message(String, success: Bool)
    }

    @Published var mode: Mode = .hidden
    @Published var levels: [Float] = Array(repeating: 0, count: 24)

    func push(level: Float) {
        var updated = levels
        updated.removeFirst()
        updated.append(level)
        levels = updated
    }

    func resetLevels() {
        levels = Array(repeating: 0, count: levels.count)
    }
}

// MARK: - View

struct HUDView: View {
    @ObservedObject var model: HUDModel

    var body: some View {
        content
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minWidth: 160, minHeight: 44)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Color.white.opacity(0.15))
            )
    }

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .hidden:
            EmptyView()
        case .recording:
            HStack(spacing: 3) {
                ForEach(0..<model.levels.count, id: \.self) { i in
                    Capsule()
                        .fill(Color.primary.opacity(0.85))
                        .frame(width: 3, height: CGFloat(4 + model.levels[i] * 28))
                }
            }
            .animation(.linear(duration: 0.05), value: model.levels)
        case .processing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Processing…").font(.system(size: 12, weight: .medium))
            }
        case let .message(text, success):
            HStack(spacing: 6) {
                Image(systemName: success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(success ? Color.green : Color.orange)
                Text(text).font(.system(size: 12, weight: .medium))
            }
        }
    }
}

// MARK: - Controller

/// Small non-activating floating panel shown near the bottom of the screen.
@MainActor
final class HUDController {
    let model = HUDModel()
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    func showRecording() {
        hideTask?.cancel()
        model.resetLevels()
        model.mode = .recording
        show()
    }

    func showProcessing() {
        hideTask?.cancel()
        model.mode = .processing
        show()
    }

    func showMessage(_ text: String, success: Bool, duration: TimeInterval = 2.0) {
        hideTask?.cancel()
        model.mode = .message(text, success: success)
        show()
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    func hide() {
        hideTask?.cancel()
        model.mode = .hidden
        panel?.orderOut(nil)
    }

    private func show() {
        let panel = ensurePanel()
        position(panel)
        panel.orderFrontRegardless()
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 56),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let hosting = NSHostingView(rootView: HUDView(model: model))
        panel.contentView = hosting
        self.panel = panel
        return panel
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        panel.setContentSize(NSSize(width: 280, height: 56))
        let frame = screen.visibleFrame
        let x = frame.midX - panel.frame.width / 2
        let y = frame.minY + 60
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
