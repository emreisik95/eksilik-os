import XCTest
@testable import EksilikApp

@MainActor
final class OnboardingTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "OnboardingTests"

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeState() -> OnboardingState {
        OnboardingState(defaults: defaults, domain: suiteName)
    }

    private func makeController() -> ExperienceSetupController {
        ExperienceSetupController(
            preferences: UserPreferences(defaults: defaults),
            themeManager: ThemeManager(defaults: defaults),
            experience: ReadingExperienceStore(defaults: defaults)
        )
    }

    func testFirstLaunchAsksUntilTheQuestionsAreFinished() {
        XCTAssertTrue(makeState().isPending)
        // Preferences are written during the first launch; a relaunch must still ask.
        _ = UserPreferences(defaults: defaults)
        let relaunched = makeState()
        XCTAssertTrue(relaunched.isPending)

        relaunched.finish()

        XCTAssertFalse(relaunched.isPending)
        XCTAssertFalse(makeState().isPending)
    }

    func testUpdatingFromAnEarlierVersionIsNeverAsked() {
        _ = UserPreferences(defaults: defaults)
        XCTAssertFalse(makeState().isPending)
        XCTAssertFalse(makeState().isPending)
    }

    func testKeysWrittenByTheSystemDoNotHideTheFirstLaunch() {
        defaults.set(["tr"], forKey: "AppleLanguages")
        defaults.set(true, forKey: "NSAllowsDefaultLineBreakStrategy")
        XCTAssertTrue(makeState().isPending)
    }

    func testChangingTheAnswerNeverMixesTwoPresets() throws {
        let controller = makeController()
        let before = controller.current
        let model = OnboardingModel(controller: controller)

        model.choose(.eksiDeck)
        XCTAssertTrue(controller.isActive(.eksiDeck))
        model.choose(.sukela)
        XCTAssertEqual(controller.current, ExperiencePreset.sukela.setup(keeping: before))
        XCTAssertEqual(controller.experience.previousSetup, before)

        model.choose(.none)
        XCTAssertEqual(controller.current, before)
        XCTAssertNil(controller.experience.previousSetup)
    }

    func testAskingAgainKeepsAnEarlierUndoWhenNothingChanges() {
        let controller = makeController()
        let original = controller.current
        controller.apply(.eksiApp)
        let model = OnboardingModel(controller: controller)

        model.choose(.sukela)
        model.choose(.none)

        XCTAssertTrue(controller.isActive(.eksiApp))
        XCTAssertEqual(controller.experience.previousSetup, original)
    }

    func testRepeatingAnAnswerKeepsLaterChanges() {
        let controller = makeController()
        let model = OnboardingModel(controller: controller)
        model.choose(.eksiDeck)
        controller.themeManager.setTheme(.coffee)

        model.choose(.eksiDeck)

        XCTAssertTrue(controller.themeManager.isSelected(.builtIn(.coffee)))
    }

    func testStepsNeedAnAnswerFirstAndEndAfterTheLast() {
        let model = OnboardingModel(controller: makeController())
        XCTAssertFalse(model.canAdvance)
        XCTAssertFalse(model.advance())
        XCTAssertEqual(model.step, .previousApp)

        model.choose(.none)
        XCTAssertTrue(model.advance())
        XCTAssertTrue(model.advance())
        XCTAssertEqual(model.step, .usage)
        XCTAssertFalse(model.advance())

        model.goBack()
        model.goBack()
        model.goBack()
        XCTAssertEqual(model.step, .previousApp)
        XCTAssertEqual(model.client, PreviousClient.none)
    }

    func testEverySwipeChoiceIsADifferentSetup() {
        let setups = SwipeChoice.allCases.map(\.configuration)
        for (index, setup) in setups.enumerated() {
            XCTAssertEqual(setups.firstIndex(of: setup), index)
        }
    }
}
