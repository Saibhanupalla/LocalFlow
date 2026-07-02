import AppKit
import CoreGraphics

/// Inserts text into the app that was focused when dictation started.
/// Primary path: set clipboard + synthesize Cmd+V (works in native apps,
/// Electron apps, browsers, and terminals), then restore the old clipboard.
/// If focus moved to a different app, the text is left on the clipboard.
enum TextInserter {
    enum Result {
        case pasted
        case clipboardOnly
    }

    private static let vKeyCode: CGKeyCode = 9

    @discardableResult
    static func insert(_ text: String, targetApp: NSRunningApplication?) -> Result {
        let pasteboard = NSPasteboard.general
        let previous = pasteboard.string(forType: .string)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        let front = NSWorkspace.shared.frontmostApplication
        let focusIntact = targetApp == nil
            || front?.processIdentifier == targetApp?.processIdentifier

        guard focusIntact, Permissions.accessibilityGranted else {
            // Leave the text on the clipboard for a manual paste.
            return .clipboardOnly
        }

        postCmdV()

        // Restore the previous clipboard once the paste has been consumed,
        // but only if nothing else replaced our text in the meantime.
        if let previous {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                if pasteboard.string(forType: .string) == text {
                    pasteboard.clearContents()
                    pasteboard.setString(previous, forType: .string)
                }
            }
        }
        return .pasted
    }

    private static func postCmdV() {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}
