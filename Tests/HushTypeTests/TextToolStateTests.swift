import XCTest
@testable import HushType

final class TextToolStateTests: XCTestCase {
    @MainActor
    func testSelectionToolsRemainAvailableWithoutSpeechModel() {
        XCTAssertTrue(AppDelegate.AppState.idle.canStartTextTool)
        XCTAssertTrue(AppDelegate.AppState.unloaded.canStartTextTool)
    }

    @MainActor
    func testActiveForegroundOperationsStillExcludeSelectionTools() {
        let busyStates: [AppDelegate.AppState] = [
            .loading, .connecting, .recording, .transcribing,
            .inserting, .translating, .polishing,
        ]
        for state in busyStates {
            XCTAssertFalse(state.canStartTextTool, "\(state)")
        }
    }

    @MainActor
    func testCompletionPreservesUnloadedSpeechAndAllowsAnotherTextTask() {
        let state = AppDelegate.AppState.restingState(
            requiresLocalSpeech: true, speechLoaded: false
        )
        XCTAssertEqual(state, .unloaded)
        XCTAssertTrue(state.canStartTextTool)
    }

    @MainActor
    func testCompletionReflectsSpeechLoadedByAnotherProduct() {
        XCTAssertEqual(AppDelegate.AppState.restingState(
            requiresLocalSpeech: true, speechLoaded: true
        ), .idle)
    }

    @MainActor
    func testNonLocalDictationDoesNotRequireLocalSpeechResidency() {
        for loaded in [false, true] {
            XCTAssertEqual(AppDelegate.AppState.restingState(
                requiresLocalSpeech: false, speechLoaded: loaded
            ), .idle)
        }
    }
}
