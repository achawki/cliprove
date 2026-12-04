import Foundation

public enum ClipPayload: Equatable {
    case text(String)
    case image(Data, type: String)

    public var byteCount: Int {
        switch self {
        case .text(let text): return text.utf8.count
        case .image(let data, _): return data.count
        }
    }

    public var searchText: String {
        switch self {
        case .text(let text): return text
        case .image: return "Image"
        }
    }

    public var isImage: Bool {
        if case .image = self { return true }
        return false
    }
}

public struct Clip: Identifiable, Equatable {
    public let id: UUID
    public let payload: ClipPayload
    public let source: String
    public let sourceBundleID: String?
    public let copiedAt: Date

    public init(payload: ClipPayload, source: String, sourceBundleID: String? = nil, copiedAt: Date = Date()) {
        id = UUID()
        self.payload = payload
        self.source = source
        self.sourceBundleID = sourceBundleID
        self.copiedAt = copiedAt
    }

    public func matches(_ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        return words.allSatisfy { word in
            payload.searchText.localizedStandardContains(String(word)) || source.localizedStandardContains(String(word))
        }
    }
}

/// Deliberately has no Codable conformance, file access, logging, or persistence layer.
public struct ClipboardHistory {
    public private(set) var clips: [Clip] = []
    public private(set) var limit: Int
    public let byteLimit: Int

    public init(limit: Int = 100, byteLimit: Int = 32 * 1_024 * 1_024) {
        self.limit = min(max(limit, 1), 1_000)
        self.byteLimit = max(byteLimit, 1)
    }

    public var byteCount: Int { clips.reduce(0) { $0 + $1.payload.byteCount } }

    public mutating func setLimit(_ value: Int) {
        limit = min(max(value, 1), 1_000)
        trim()
    }

    @discardableResult public mutating func insert(_ clip: Clip) -> Bool {
        guard clip.payload.byteCount <= byteLimit else { return false }
        if case .text(let text) = clip.payload, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        clips.removeAll { $0.payload == clip.payload }
        clips.insert(clip, at: 0)
        trim()
        return true
    }

    public mutating func remove(id: UUID) { clips.removeAll { $0.id == id } }
    public mutating func clear() { clips.removeAll(keepingCapacity: false) }

    private mutating func trim() {
        if clips.count > limit { clips.removeLast(clips.count - limit) }
        var bytes = byteCount
        while bytes > byteLimit, let last = clips.popLast() { bytes -= last.payload.byteCount }
    }
}
