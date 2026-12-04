import AppKit
import Carbon
import ClipboardCore

struct CaptureContext {
    var bundleID: String?
    var appName: String
    var secureInput: Bool
}

@MainActor
final class ClipboardMonitor {
    private let pasteboard: NSPasteboard
    private var lastChange: Int
    private var timer: Timer?
    private let context: () -> CaptureContext
    var paused = false {
        didSet { lastChange = pasteboard.changeCount }
    }
    var onCapture: ((Clip) -> Void)?

    init(pasteboard: NSPasteboard = .general, context: @escaping () -> CaptureContext = {
        let app = NSWorkspace.shared.frontmostApplication
        return CaptureContext(bundleID: app?.bundleIdentifier, appName: app?.localizedName ?? "Unknown app",
                              secureInput: IsSecureEventInputEnabled())
    }) {
        self.pasteboard = pasteboard
        self.context = context
        // Never import whatever was already on the clipboard at launch.
        lastChange = pasteboard.changeCount
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer?.tolerance = 0.1
    }

    func stop() { timer?.invalidate(); timer = nil }
    var currentChangeCount: Int { pasteboard.changeCount }
    func skipCurrentClipboard() { lastChange = pasteboard.changeCount }

    func poll() {
        let change = pasteboard.changeCount
        guard change != lastChange else { return }
        lastChange = change
        let items = pasteboard.pasteboardItems ?? []
        let types = Set((pasteboard.types ?? []).map(\.rawValue) + items.flatMap { $0.types.map(\.rawValue) })
        let environment = context()
        let reportedSource = pasteboard.string(forType: NSPasteboard.PasteboardType("org.nspasteboard.source"))
        let sources = [environment.bundleID, reportedSource].compactMap { $0 }
        guard CapturePolicy.shouldCapture(types: types, sourceBundleIDs: sources,
                                          secureInput: environment.secureInput, paused: paused) else { return }
        // Skip multi-item file copies; never dereference a file URL or read its contents.
        guard !types.contains(NSPasteboard.PasteboardType.fileURL.rawValue) else { return }
        let sourceID = reportedSource?.isEmpty == false ? reportedSource : environment.bundleID
        let sourceApp = sourceID.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }
        let source = sourceApp?.localizedName ?? environment.appName
        let payload: ClipPayload?
        if let text = pasteboard.string(forType: .string), text.utf8.count <= 1_024 * 1_024 {
            payload = .text(text)
        } else if let data = pasteboard.data(forType: .png), data.count <= 8 * 1_024 * 1_024 {
            payload = .image(data, type: NSPasteboard.PasteboardType.png.rawValue)
        } else if let data = pasteboard.data(forType: .tiff), data.count <= 8 * 1_024 * 1_024 {
            payload = .image(data, type: NSPasteboard.PasteboardType.tiff.rawValue)
        } else {
            payload = nil
        }
        // Reject a snapshot if the clipboard changed while inspecting it.
        guard pasteboard.changeCount == change, let payload else { return }
        onCapture?(Clip(payload: payload, source: source, sourceBundleID: sourceID))
    }

    func copy(_ clip: Clip) -> Bool {
        let item = NSPasteboardItem()
        switch clip.payload {
        case .text(let text): item.setString(text, forType: .string)
        case .image(let data, let type): item.setData(data, forType: NSPasteboard.PasteboardType(type))
        }
        item.setString(clip.sourceBundleID ?? "", forType: NSPasteboard.PasteboardType("org.nspasteboard.source"))
        pasteboard.clearContents()
        let success = pasteboard.writeObjects([item])
        lastChange = pasteboard.changeCount
        return success
    }
}
