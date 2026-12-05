import XCTest
@testable import HushType

@MainActor
final class OverviewResourceStateTests: XCTestCase {
    func testTextPostprocessingDoesNotKeepSpeechResourceBusy() {
        var speechBusy = true
        let model = HushTypeSettingsModel()
        model.configure(actions: .init(
            loadedModelID: { AppConfig.defaultModelId },
            speechModelInUse: { speechBusy }
        ))
        model.updateAppState(.recording)
        model.updateAppState(.transcribing)
        XCTAssertTrue(model.isSpeechModelInUse)
        speechBusy = false
        model.updateAppState(.polishing)
        XCTAssertEqual(model.dictationTaskState, .finishing)
        XCTAssertFalse(model.isSpeechModelInUse)
    }

    func testCaptionSessionCanBeIdleBetweenSpeechRequests() {
        var speechBusy = false
        let model = HushTypeSettingsModel()
        model.configure(actions: .init(
            loadedModelID: { AppConfig.defaultModelId },
            speechModelInUse: { speechBusy }
        ))
        model.updateCaptionState(mode: .local, source: .mic)
        model.refreshOverviewResources()
        XCTAssertEqual(model.captionTaskState, .running)
        XCTAssertFalse(model.isSpeechModelInUse)
        speechBusy = true
        model.refreshOverviewResources()
        XCTAssertTrue(model.isSpeechModelInUse)
        speechBusy = false
        model.refreshOverviewResources()
        XCTAssertFalse(model.isSpeechModelInUse)
    }

    func testUnloadedResourceCannotRemainBusy() {
        var loadedID: String? = AppConfig.defaultModelId
        let model = HushTypeSettingsModel()
        model.configure(actions: .init(loadedModelID: { loadedID }, speechModelInUse: { true }))
        XCTAssertTrue(model.isSpeechModelInUse)
        loadedID = nil
        model.updateAppState(.unloaded)
        XCTAssertNil(model.loadedModelID)
        XCTAssertFalse(model.isSpeechModelInUse)
    }

    func testModelNameUsesActualResidencyRatherThanNextSelection() {
        let model = HushTypeSettingsModel()
        model.configure(actions: .init(loadedModelID: { AppConfig.powerSavingModelId }))
        XCTAssertEqual(model.loadedModelID, AppConfig.powerSavingModelId)
        XCTAssertFalse(model.isSpeechModelInUse)
        XCTAssertFalse(model.overviewModelName.isEmpty)
    }
}
