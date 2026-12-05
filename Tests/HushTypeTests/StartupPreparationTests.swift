import AppKit
import XCTest
@testable import HushType

final class StartupPreparationTests: XCTestCase {
    @MainActor
    func testStartupMenuHasQuitAndFullControllerAdoptsSameItem() {
        _ = NSApplication.shared
        let item = StatusBarController.makeStartupItem()
        defer { NSStatusBar.system.removeStatusItem(item) }
        let startupMenu = item.menu
        XCTAssertNotNil(item.button?.image)
        XCTAssertEqual(startupMenu?.items.last?.action, #selector(NSApplication.terminate(_:)))
        XCTAssertTrue(startupMenu?.items.last?.target === NSApplication.shared)
        let controller = StatusBarController(localEngine: Qwen3TranscriptionEngine(), startupItem: item)
        withExtendedLifetime(controller) {
            XCTAssertFalse(item.menu === startupMenu, "Full menu must replace the placeholder on the same item")
            XCTAssertNotNil(item.button?.image)
        }
    }

    @MainActor
    func testBlockedRuntimePreparationLeavesMainActorResponsive() async throws {
        let began = expectation(description: "background preparation began")
        let finished = expectation(description: "preparation finished")
        let release = DispatchSemaphore(value: 0)
        let task = Task {
            try await StartupPreparation.run {
                XCTAssertFalse(Thread.isMainThread)
                began.fulfill()
                XCTAssertEqual(release.wait(timeout: .now() + 5), .success)
                finished.fulfill()
            }
        }
        await fulfillment(of: [began], timeout: 3)
        // Reaching here while preparation is blocked proves the UI actor can
        // still handle a menu click; awaiting run also preserves setup order.
        release.signal()
        try await task.value
        await fulfillment(of: [finished], timeout: 1)
    }

    @MainActor
    func testQuitDuringPreparationDoesNotContinueStartup() async {
        let began = expectation(description: "background preparation began")
        let release = DispatchSemaphore(value: 0)
        let task = Task {
            try await StartupPreparation.run {
                began.fulfill()
                _ = release.wait(timeout: .now() + 5)
            }
            XCTFail("Canceled preparation must not continue into service setup")
        }
        await fulfillment(of: [began], timeout: 3)
        task.cancel()
        release.signal()
        do {
            try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
