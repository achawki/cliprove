import AppKit
import XCTest
import ClipboardCore
@testable import Cliprove

final class ClipboardMonitorTests: XCTestCase {
    @MainActor private func fixture() -> (NSPasteboard, ClipboardMonitor) {
        let pasteboard = NSPasteboard(name: .init("dev.cliprove.tests.\(UUID().uuidString)"))
        let monitor = ClipboardMonitor(pasteboard: pasteboard) {
            CaptureContext(bundleID: "dev.cliprove.fixture", appName: "Fixture", secureInput: false)
        }
        return (pasteboard, monitor)
    }

    @MainActor func testCaptureAndSelfCopyDoesNotRecapture() async {
        let (board, monitor) = fixture()
        defer { board.releaseGlobally() }
        var captured: [Clip] = []
        monitor.onCapture = { captured.append($0) }
        board.clearContents()
        board.setString("public test text", forType: .string)
        monitor.poll()
        XCTAssertEqual(captured.count, 1)
        XCTAssertEqual(captured.first?.payload, .text("public test text"))
        XCTAssertEqual(captured.first?.source, "Fixture")
        guard let clip = captured.first else { return }
        XCTAssertTrue(monitor.copy(clip))
        monitor.poll()
        XCTAssertEqual(captured.count, 1)
        XCTAssertEqual(board.string(forType: .string), "public test text")
    }

    @MainActor func testConfidentialMarkerOnAnotherItemBlocksEntireClipboard() async {
        let (board, monitor) = fixture()
        defer { board.releaseGlobally() }
        var captured: [Clip] = []
        monitor.onCapture = { captured.append($0) }
        let text = NSPasteboardItem()
        text.setString("fake secret fixture", forType: .string)
        let marker = NSPasteboardItem()
        marker.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        board.clearContents()
        board.writeObjects([text, marker])
        monitor.poll()
        XCTAssertTrue(captured.isEmpty)
    }

    @MainActor func testPauseDoesNotBackfillOnResume() async {
        let (board, monitor) = fixture()
        defer { board.releaseGlobally() }
        var captured: [Clip] = []
        monitor.onCapture = { captured.append($0) }
        monitor.paused = true
        board.clearContents()
        board.setString("ignored during pause", forType: .string)
        monitor.paused = false
        monitor.poll()
        XCTAssertTrue(captured.isEmpty)
        board.clearContents()
        board.setString("after resume", forType: .string)
        monitor.poll()
        XCTAssertEqual(captured.first?.payload, .text("after resume"))
    }

    @MainActor func testExistingClipboardIsNotImportedAtLaunch() async {
        let board = NSPasteboard(name: .init("dev.cliprove.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.setString("before launch", forType: .string)
        let monitor = ClipboardMonitor(pasteboard: board) {
            CaptureContext(bundleID: nil, appName: "Fixture", secureInput: false)
        }
        var captured: [Clip] = []
        monitor.onCapture = { captured.append($0) }
        monitor.poll()
        XCTAssertTrue(captured.isEmpty)
    }

    @MainActor func testReportedPasswordAppAndFileURLsAreExcluded() async {
        let (board, monitor) = fixture()
        defer { board.releaseGlobally() }
        var captured: [Clip] = []
        monitor.onCapture = { captured.append($0) }
        board.clearContents()
        board.setString("fake secret fixture", forType: .string)
        board.setString("com.apple.Passwords", forType: .init("org.nspasteboard.source"))
        monitor.poll()
        XCTAssertTrue(captured.isEmpty)
        board.clearContents()
        board.setString("file:///private/tmp/example.txt", forType: .fileURL)
        board.setString("example.txt", forType: .string)
        monitor.poll()
        XCTAssertTrue(captured.isEmpty)
    }

    @MainActor func testImageRoundTripAndOversizedTextExcluded() async {
        let (board, monitor) = fixture()
        defer { board.releaseGlobally() }
        var captured: [Clip] = []
        monitor.onCapture = { captured.append($0) }
        let data = Data([137, 80, 78, 71])
        board.clearContents()
        board.setData(data, forType: .png)
        monitor.poll()
        XCTAssertEqual(captured.first?.payload, .image(data, type: "public.png"))
        guard let clip = captured.first else { return }
        XCTAssertTrue(monitor.copy(clip))
        XCTAssertEqual(board.data(forType: .png), data)
        board.clearContents()
        board.setString(String(repeating: "x", count: 1_024 * 1_024 + 1), forType: .string)
        monitor.poll()
        XCTAssertEqual(captured.count, 1)
    }
}
