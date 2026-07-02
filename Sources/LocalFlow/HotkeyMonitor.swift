import AppKit
import CoreGraphics

/// Listens globally for the fn (globe) key using a listen-only CGEventTap.
/// Hold fn to record, release to commit. Esc cancels.
/// Requires the Input Monitoring permission.
final class HotkeyMonitor {
    var onFnDown: (@MainActor () -> Void)?
    var onFnUp: (@MainActor () -> Void)?
    var onEscape: (@MainActor () -> Void)?

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var fnIsDown = false

    private static let fnKeyCode: Int64 = 63
    private static let escKeyCode: Int64 = 53

    /// Returns false when the event tap could not be created (usually a
    /// missing Input Monitoring grant). Safe to call again later to retry.
    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }

        let mask =
            (CGEventMask(1) << CGEventType.flagsChanged.rawValue) |
            (CGEventMask(1) << CGEventType.keyDown.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
            monitor.handle(type: type, event: event)
            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false
        }

        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes) }
        tap = nil
        runLoopSource = nil
    }

    private func handle(type: CGEventType, event: CGEvent) {
        switch type {
        case .flagsChanged:
            // Only react to the fn key itself (keycode 63); arrow keys etc.
            // also toggle the fn flag but carry their own keycodes.
            guard event.getIntegerValueField(.keyboardEventKeycode) == Self.fnKeyCode else { return }
            let isDown = event.flags.contains(.maskSecondaryFn)
            guard isDown != fnIsDown else { return }
            fnIsDown = isDown
            DispatchQueue.main.async { [self] in
                MainActor.assumeIsolated {
                    isDown ? onFnDown?() : onFnUp?()
                }
            }
        case .keyDown:
            if event.getIntegerValueField(.keyboardEventKeycode) == Self.escKeyCode {
                DispatchQueue.main.async { [self] in
                    MainActor.assumeIsolated { onEscape?() }
                }
            }
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS disables taps that appear stuck; re-enable ours.
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        default:
            break
        }
    }
}
