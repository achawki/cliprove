import AppKit
import ClipboardCore
import XCTest
@testable import Cliprove

@MainActor
private final class PasteFixture {
    var permitted = true
    var available = true
    var activates = true
    var focused = false
    var changeCount = 42
    var delivered = true
    var events: [String] = []
    var tick: (() throws -> Void)?

    func coordinator() -> PasteCoordinator {
        PasteCoordinator(
            requestPermission: { self.events.append("permission"); return self.permitted },
            targetIsAvailable: { self.available },
            dismiss: { self.events.append("dismiss") },
            activate: { self.events.append("activate"); return self.activates },
            targetIsFrontmost: { self.focused },
            clipboardChangeCount: { self.changeCount },
            sendPaste: { self.events.append("paste"); return self.delivered },
            wait: { self.events.append("wait"); try self.tick?() }
        )
    }
}

final class PasteCoordinatorTests: XCTestCase {
    @MainActor func testWaitsForActivationAndPastesExactlyOnce() async throws {
        let fixture = PasteFixture()
        var ticks = 0
        fixture.tick = { ticks += 1; fixture.focused = ticks == 3 }
        try await fixture.coordinator().paste(expectedChangeCount: 42)
        XCTAssertEqual(fixture.events, ["permission", "dismiss", "activate", "wait", "wait", "wait", "paste"])
    }

    @MainActor func testPermissionDeniedKeepsPopoverOpenAndDoesNotActivate() async {
        let fixture = PasteFixture()
        fixture.permitted = false
        await assertFailure(.permissionRequired, fixture)
        XCTAssertEqual(fixture.events, ["permission"])
    }

    @MainActor func testClosedDestinationDoesNotRequestPermissionOrPaste() async {
        let fixture = PasteFixture()
        fixture.available = false
        await assertFailure(.targetUnavailable, fixture)
        XCTAssertTrue(fixture.events.isEmpty)
    }

    @MainActor func testActivationFailureAndTimeoutNeverPaste() async {
        let fixture = PasteFixture()
        fixture.activates = false
        await assertFailure(.targetUnavailable, fixture)
        XCTAssertFalse(fixture.events.contains("paste"))
        fixture.activates = true
        await assertFailure(.activationTimedOut, fixture)
        XCTAssertEqual(fixture.events.filter { $0 == "wait" }.count, 20)
        XCTAssertFalse(fixture.events.contains("paste"))
    }

    @MainActor func testChangedClipboardAndExitedDestinationAbortPendingPaste() async {
        let fixture = PasteFixture()
        fixture.tick = { fixture.changeCount += 1; fixture.focused = true }
        await assertFailure(.clipboardChanged, fixture)
        XCTAssertFalse(fixture.events.contains("paste"))
        fixture.changeCount = 42
        fixture.tick = { fixture.available = false }
        await assertFailure(.targetUnavailable, fixture)
        XCTAssertFalse(fixture.events.contains("paste"))
    }

    @MainActor func testCancellationNeverSendsPaste() async {
        let fixture = PasteFixture()
        fixture.tick = { throw CancellationError() }
        do {
            try await fixture.coordinator().paste(expectedChangeCount: 42)
            XCTFail("Expected cancellation")
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertFalse(fixture.events.contains("paste"))
    }

    @MainActor func testEventFailureIsReported() async {
        let fixture = PasteFixture()
        fixture.focused = true
        fixture.delivered = false
        await assertFailure(.eventFailed, fixture)
    }

    @MainActor func testModelCopiesSelectedPayloadBeforeRequestingPaste() async {
        let board = NSPasteboard(name: .init("dev.cliprove.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let model = AppModel(monitor: ClipboardMonitor(pasteboard: board))
        let selected = Clip(payload: .text("selected fixture"), source: "Fixture")
        model.add(selected)
        model.add(Clip(payload: .text("newer fixture"), source: "Fixture"))
        model.selectedID = selected.id
        var requests = 0
        var dismissed = false
        model.onDismiss = { dismissed = true }
        model.onPaste = { count in
            requests += 1
            XCTAssertEqual(board.string(forType: .string), "selected fixture")
            XCTAssertEqual(count, board.changeCount)
        }
        model.paste(model.selected!)
        XCTAssertEqual(requests, 1)
        XCTAssertFalse(dismissed, "Coordinator owns dismissal after permission check")
        model.copy(selected)
        XCTAssertTrue(dismissed)
        XCTAssertEqual(requests, 1, "Copy-only must not trigger paste")
    }

    @MainActor func testPreviewDoesNotCopyOrRequestPaste() async {
        let board = NSPasteboard(name: .init("dev.cliprove.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let model = AppModel(preview: true, monitor: ClipboardMonitor(pasteboard: board))
        let before = board.changeCount
        model.onPaste = { _ in XCTFail("Preview must not paste") }
        model.paste(model.history.clips[0])
        XCTAssertEqual(board.changeCount, before)
    }

    @MainActor private func assertFailure(_ expected: PasteError, _ fixture: PasteFixture) async {
        do {
            try await fixture.coordinator().paste(expectedChangeCount: 42)
            XCTFail("Expected \(expected)")
        } catch { XCTAssertEqual(error as? PasteError, expected) }
    }
}
