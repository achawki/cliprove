import AppKit
import ClipboardCore
import ServiceManagement
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var history: ClipboardHistory
    @Published var query = ""
    @Published var selectedID: UUID?
    @Published var showingSettings = false
    @Published var isPaused = false { didSet { monitor.paused = isPaused } }
    @Published var shortcut: ShortcutChoice
    @Published var shortcutError: String?
    @Published var loginStatus: SMAppService.Status = .notRegistered
    @Published var loginError: String?
    @Published var copyError: String?
    let isPreview: Bool
    let monitor: ClipboardMonitor
    let hotKey = GlobalShortcut()
    var onDismiss: (() -> Void)?
    var onPaste: ((Int) -> Void)?
    private let defaults: UserDefaults

    init(preview: Bool = false, monitor: ClipboardMonitor? = nil) {
        isPreview = preview
        self.monitor = monitor ?? ClipboardMonitor()
        defaults = preview ? UserDefaults(suiteName: "dev.cliprove.preview")! : .standard
        let savedLimit = defaults.integer(forKey: "historyLimit")
        history = ClipboardHistory(limit: savedLimit == 0 ? 100 : savedLimit)
        shortcut = ShortcutChoice(rawValue: defaults.integer(forKey: "shortcut")) ?? .commandShiftV
        self.monitor.onCapture = { [weak self] clip in self?.add(clip) }
        if preview {
            let samples: [(String, String, String)] = [
                ("A little less searching. A little more flow.", "Notes", "com.apple.Notes"),
                ("swift build -c release", "Terminal", "com.apple.Terminal"),
                ("The best tools are the ones that quietly get out of your way.", "Safari", "com.apple.Safari"),
                ("https://developer.apple.com/swift/", "Safari", "com.apple.Safari"),
                ("Make room for your next good idea.", "Notes", "com.apple.Notes")
            ]
            for (index, sample) in samples.enumerated() {
                add(Clip(payload: .text(sample.0), source: sample.1, sourceBundleID: sample.2,
                         copiedAt: Date().addingTimeInterval(Double(index - samples.count) * 80)))
            }
        }
    }

    var filtered: [Clip] { history.clips.filter { $0.matches(query) } }
    var selected: Clip? { filtered.first { $0.id == selectedID } ?? filtered.first }
    var memoryLabel: String { ByteCountFormatter.string(fromByteCount: Int64(history.byteCount), countStyle: .memory) }

    func start() {
        guard !isPreview else { return }
        monitor.start()
        if !hotKey.register(shortcut) { shortcutError = "This shortcut is in use. Choose another in Settings." }
        refreshLoginStatus()
        if !defaults.bool(forKey: "didConfigureLogin") {
            setLaunchAtLogin(true)
            // Do not silently re-enable after the user disables it in macOS Settings.
            defaults.set(true, forKey: "didConfigureLogin")
        }
    }

    func add(_ clip: Clip) {
        history.insert(clip)
        if selectedID == nil { selectedID = history.clips.first?.id }
    }

    func setLimit(_ value: Int) {
        history.setLimit(value)
        if !isPreview { defaults.set(history.limit, forKey: "historyLimit") }
        normalizeSelection()
    }

    func setShortcut(_ choice: ShortcutChoice) {
        guard choice != shortcut else { return }
        guard isPreview || hotKey.register(choice) else {
            shortcutError = "That shortcut is already in use. Your previous shortcut is still active."
            return
        }
        shortcut = choice
        shortcutError = nil
        if !isPreview { defaults.set(choice.rawValue, forKey: "shortcut") }
    }

    func copy(_ clip: Clip) {
        guard !isPreview else { onDismiss?(); return }
        guard copyToClipboard(clip) else { return }
        onDismiss?()
    }

    func paste(_ clip: Clip) {
        guard !isPreview else { onDismiss?(); return }
        guard copyToClipboard(clip) else { return }
        onPaste?(monitor.currentChangeCount)
    }

    private func copyToClipboard(_ clip: Clip) -> Bool {
        guard monitor.copy(clip) else {
            copyError = "The clipboard could not be updated. Please try again."
            return false
        }
        add(Clip(payload: clip.payload, source: clip.source, sourceBundleID: clip.sourceBundleID))
        return true
    }

    func remove(_ clip: Clip) { history.remove(id: clip.id); normalizeSelection() }
    func clear() { history.clear(); query = ""; selectedID = nil; monitor.skipCurrentClipboard() }
    func normalizeSelection() {
        if !filtered.contains(where: { $0.id == selectedID }) { selectedID = filtered.first?.id }
    }
    func moveSelection(_ offset: Int) {
        let clips = filtered
        guard !clips.isEmpty else { return }
        let index = clips.firstIndex { $0.id == selectedID } ?? 0
        selectedID = clips[min(max(index + offset, 0), clips.count - 1)].id
    }

    func refreshLoginStatus() { if !isPreview { loginStatus = SMAppService.mainApp.status } }
    func setLaunchAtLogin(_ enabled: Bool) {
        guard !isPreview else { return }
        loginError = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = "macOS couldn't update launch at login. Move Cliprove to Applications, then try again."
        }
        refreshLoginStatus()
    }
}
