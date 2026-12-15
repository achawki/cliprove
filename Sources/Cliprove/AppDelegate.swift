import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var model: AppModel!
    private var previousApplication: NSRunningApplication?
    private var activationObserver: NSObjectProtocol?
    private var pasteTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model = AppModel(preview: CommandLine.arguments.contains("--preview"))
        rememberApplication(NSWorkspace.shared.frontmostApplication)
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                self?.rememberApplication(notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
            }
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "document.on.clipboard", accessibilityDescription: "Cliprove clipboard history")
            button.image?.isTemplate = true
            button.target = self
            button.action = #selector(toggleHistory)
            // Avoid delayed tooltip windows lingering after menu bar/popover transitions.
            button.toolTip = nil
            button.setAccessibilityLabel("Cliprove clipboard history")
        }
        popover.behavior = .transient
        popover.delegate = self
        popover.animates = true
        popover.contentSize = NSSize(width: 420, height: 620)
        model.onDismiss = { [weak self] in
            self?.popover.performClose(nil)
            self?.previousApplication?.activate()
        }
        model.hotKey.onPress = { [weak self] in
            DispatchQueue.main.async { self?.toggleHistory() }
        }
        model.onPaste = { [weak self] changeCount in self?.pasteToPreviousApplication(changeCount: changeCount) }
        model.start()
        if model.isPreview { toggleHistory() }
    }

    @objc private func toggleHistory() {
        pasteTask?.cancel()
        if popover.isShown { popover.performClose(nil); return }
        guard let button = statusItem.button else { return }
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApplication = frontmost }
        model.query = ""
        model.showingSettings = false
        model.selectedID = model.history.clips.first?.id
        model.refreshLoginStatus()
        // Recreate only the view so search receives focus every time the popover opens.
        popover.contentViewController = NSHostingController(rootView: HistoryView(model: model))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        model.query = ""
        popover.contentViewController = nil
    }

    private func rememberApplication(_ application: NSRunningApplication?) {
        guard let application, application.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        previousApplication = application
    }

    private func pasteToPreviousApplication(changeCount: Int) {
        pasteTask?.cancel()
        guard let target = previousApplication else {
            model.copyError = PasteError.targetUnavailable.localizedDescription
            return
        }
        let coordinator = PasteCoordinator.live(target: target) { [weak self] in self?.popover.performClose(nil) }
        pasteTask = Task { [weak self] in
            do {
                try await coordinator.paste(expectedChangeCount: changeCount)
            } catch is CancellationError {
                // Opening history again cancels a pending paste.
            } catch {
                guard let self else { return }
                if !popover.isShown { toggleHistory() }
                model.copyError = error.localizedDescription
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pasteTask?.cancel()
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        model.monitor.stop()
        model.clear()
    }

    func applicationShouldSaveApplicationState(_ app: NSApplication) -> Bool { false }
    func applicationShouldRestoreApplicationState(_ app: NSApplication) -> Bool { false }
}
