import XCTest
@testable import ClipboardCore

final class ClipboardHistoryTests: XCTestCase {
    private func clip(_ text: String, source: String = "Notes") -> Clip {
        Clip(payload: .text(text), source: source)
    }

    func testOldestEvictionAndImmediateLimitReduction() {
        var history = ClipboardHistory(limit: 3)
        for value in ["one", "two", "three", "four"] { history.insert(clip(value)) }
        XCTAssertEqual(history.clips.map(\.payload.searchText), ["four", "three", "two"])
        history.setLimit(1)
        XCTAssertEqual(history.clips.map(\.payload.searchText), ["four"])
    }

    func testDuplicateMovesToTopWithFreshSource() {
        var history = ClipboardHistory()
        history.insert(clip("hello"))
        history.insert(clip("world"))
        history.insert(clip("hello", source: "Safari"))
        XCTAssertEqual(history.clips.count, 2)
        XCTAssertEqual(history.clips.first?.source, "Safari")
        XCTAssertEqual(history.clips.first?.payload, .text("hello"))
    }

    func testSearchIncludesSourceAndIgnoresCaseAndDiacritics() {
        let entry = clip("Café project", source: "Safari")
        XCTAssertTrue(entry.matches("CAFE safari"))
        XCTAssertTrue(entry.matches("  \n"))
        XCTAssertFalse(entry.matches("cafe terminal"))
    }

    func testWhitespaceIgnoredButOriginalFormattingPreserved() {
        var history = ClipboardHistory()
        XCTAssertFalse(history.insert(clip(" \n\t")))
        XCTAssertTrue(history.insert(clip("  code\n")))
        XCTAssertEqual(history.clips.first?.payload, .text("  code\n"))
    }

    func testMemoryBudgetAndOversizedClipDoesNotEvictExisting() {
        var history = ClipboardHistory(byteLimit: 8)
        history.insert(clip("1234"))
        history.insert(clip("56789"))
        XCTAssertEqual(history.clips.map(\.payload.searchText), ["56789"])
        XCTAssertFalse(history.insert(clip("123456789")))
        XCTAssertEqual(history.clips.count, 1)
        XCTAssertEqual(history.byteCount, 5)
    }

    func testImagesCountTowardBudgetAndAreDeduplicated() {
        var history = ClipboardHistory(byteLimit: 8)
        let image = Clip(payload: .image(Data([1, 2, 3, 4]), type: "public.png"), source: "Preview")
        history.insert(image)
        history.insert(image)
        XCTAssertEqual(history.clips.count, 1)
        XCTAssertTrue(image.matches("image preview"))
        history.insert(clip("hello"))
        XCTAssertEqual(history.clips.count, 1)
        XCTAssertEqual(history.byteCount, 5)
    }

    func testClearDeleteAndFreshSession() {
        var history = ClipboardHistory()
        let entry = clip("hello")
        history.insert(entry)
        history.remove(id: entry.id)
        XCTAssertTrue(history.clips.isEmpty)
        history.insert(entry)
        history.clear()
        XCTAssertEqual(history.byteCount, 0)
        XCTAssertTrue(ClipboardHistory().clips.isEmpty)
    }

    func testLimitsAreClamped() {
        var history = ClipboardHistory(limit: 0)
        XCTAssertEqual(history.limit, 1)
        history.setLimit(5_000)
        XCTAssertEqual(history.limit, 1_000)
    }

    func testEverySensitiveMarkerBlocksCaptureEvenWithText() {
        for marker in CapturePolicy.ignoredTypes {
            XCTAssertFalse(CapturePolicy.shouldCapture(types: [marker, "public.utf8-plain-text"],
                sourceBundleIDs: [], secureInput: false, paused: false), "Failed marker: \(marker)")
        }
    }

    func testPasswordManagersBlockedWhetherForegroundOrReportedSource() {
        for id in CapturePolicy.passwordAppIDs {
            XCTAssertFalse(CapturePolicy.shouldCapture(types: [], sourceBundleIDs: ["com.apple.Safari", id.uppercased()],
                secureInput: false, paused: false), "Failed app: \(id)")
        }
    }

    func testSecureInputAndPauseBlockButOrdinaryTextIsAllowed() {
        XCTAssertFalse(CapturePolicy.shouldCapture(types: [], sourceBundleIDs: [], secureInput: true, paused: false))
        XCTAssertFalse(CapturePolicy.shouldCapture(types: [], sourceBundleIDs: [], secureInput: false, paused: true))
        XCTAssertTrue(CapturePolicy.shouldCapture(types: ["public.utf8-plain-text"], sourceBundleIDs: ["com.apple.Notes"],
            secureInput: false, paused: false))
    }
}
