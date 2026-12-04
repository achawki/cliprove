import AppKit
import ApplicationServices
import Carbon

enum PasteError: LocalizedError, Equatable {
    case permissionRequired, targetUnavailable, activationTimedOut, clipboardChanged, eventFailed

    var errorDescription: String? {
        switch self {
        case .permissionRequired:
            return "Your clip was copied. To paste directly, enable Cliprove in System Settings → Privacy & Security → Accessibility, then try again."
        case .targetUnavailable:
            return "Your clip was copied, but the destination app is no longer available. Switch to an app and press Command–V."
        case .activationTimedOut:
            return "Your clip was copied, but Cliprove couldn't focus the destination app. Switch to it and press Command–V."
        case .clipboardChanged:
            return "The clipboard changed before pasting. Select your clip again to retry."
        case .eventFailed:
            return "Your clip was copied, but automatic pasting failed. Press Command–V in the destination app."
        }
    }
}

/// Waits for focus before sending one process-targeted paste. Injected operations keep
/// tests away from real applications, permission prompts, and keyboard events.
@MainActor
struct PasteCoordinator {
    var requestPermission: () -> Bool
    var targetIsAvailable: () -> Bool
    var dismiss: () -> Void
    var activate: () -> Bool
    var targetIsFrontmost: () -> Bool
    var clipboardChangeCount: () -> Int
    var sendPaste: () -> Bool
    var wait: () async throws -> Void = { try await Task.sleep(nanoseconds: 50_000_000) }

    func paste(expectedChangeCount: Int) async throws {
        try Task.checkCancellation()
        guard targetIsAvailable() else { throw PasteError.targetUnavailable }
        guard requestPermission() else { throw PasteError.permissionRequired }
        dismiss()
        guard activate() else { throw PasteError.targetUnavailable }
        for _ in 0..<20 {
            // Lets Return's key-up and popover dismissal finish before Command–V.
            try await wait()
            try Task.checkCancellation()
            guard targetIsAvailable() else { throw PasteError.targetUnavailable }
            guard clipboardChangeCount() == expectedChangeCount else { throw PasteError.clipboardChanged }
            if targetIsFrontmost() {
                guard sendPaste() else { throw PasteError.eventFailed }
                return
            }
        }
        throw PasteError.activationTimedOut
    }

    static func live(target: NSRunningApplication, dismiss: @escaping () -> Void) -> Self {
        Self(
            requestPermission: {
                let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                return AXIsProcessTrustedWithOptions(options)
            },
            targetIsAvailable: { !target.isTerminated && target.processIdentifier != ProcessInfo.processInfo.processIdentifier },
            dismiss: dismiss,
            activate: {
                NSApp.yieldActivation(to: target)
                return target.activate(from: .current, options: [])
            },
            targetIsFrontmost: { NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier },
            clipboardChangeCount: { NSPasteboard.general.changeCount },
            sendPaste: {
                guard !target.isTerminated,
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier,
                      AXIsProcessTrusted(),
                      let source = CGEventSource(stateID: .privateState),
                      let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                      let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
                else { return false }
                down.flags = .maskCommand
                up.flags = .maskCommand
                down.postToPid(target.processIdentifier)
                up.postToPid(target.processIdentifier)
                return true
            }
        )
    }
}
