import XCTest
@testable import Poki

/// The background idle policy decides one thing: whether a conversation in the background keeps the
/// microphone. A step Poki started outlives the turn that asked for it (field report 2026-12-20: five
/// turns in a row each ended as its reply went quiet, and the run was cut in the middle), and a
/// finished turn leaves a window to go on instead of ending at once.
final class VoiceBackgroundIdlePolicyTests: XCTestCase {
    private func evaluate(
        inBackground: Bool = true,
        isIdle: Bool = true,
        awaitingPhoneTaskReturn: Bool = false,
        hasRunningTask: Bool = false,
        hasCompletedTurn: Bool = true,
        hasUserTurn: Bool = true,
        startedInBackgroundForInitialUtterance: Bool = false,
        openingBufferedDuration: Duration = .zero
    ) -> VoiceBackgroundIdleAction {
        VoiceBackgroundIdlePolicy.evaluate(
            inBackground: inBackground,
            isIdle: isIdle,
            awaitingPhoneTaskReturn: awaitingPhoneTaskReturn,
            hasRunningTask: hasRunningTask,
            hasCompletedTurn: hasCompletedTurn,
            hasUserTurn: hasUserTurn,
            startedInBackgroundForInitialUtterance: startedInBackgroundForInitialUtterance,
            openingBufferedDuration: openingBufferedDuration
        )
    }

    func testARunningStepKeepsTheConversationOpenInTheBackground() {
        XCTAssertEqual(evaluate(hasRunningTask: true), .keepOpen)
        // Also before the first turn has finished: a step is a step.
        XCTAssertEqual(evaluate(hasRunningTask: true, hasCompletedTurn: false, hasUserTurn: true), .keepOpen)
    }

    func testARunningStepDoesNotHoldAForegroundConversation() {
        XCTAssertEqual(evaluate(inBackground: false, hasRunningTask: true), .keepOpen)
    }

    func testAFinishedTurnInTheBackgroundWaitsBeforeReleasingTheMicrophone() {
        XCTAssertEqual(
            evaluate(),
            .closeAfter(delay: VoiceBackgroundIdlePolicy.continuationWindow, reason: "background voice turn completed")
        )
        XCTAssertGreaterThan(VoiceBackgroundIdlePolicy.continuationWindow, .zero)
    }

    func testAConversationWithSomethingStillDueIsNeverEnded() {
        XCTAssertEqual(evaluate(isIdle: false), .keepOpen)
        XCTAssertEqual(evaluate(isIdle: false, hasRunningTask: true), .keepOpen)
    }

    func testAnIdleSessionPutInTheBackgroundWithNothingSaidEndsAtOnce() {
        XCTAssertEqual(
            evaluate(hasCompletedTurn: false, hasUserTurn: false),
            .closeImmediately(reason: "voice session idle in the background")
        )
    }

    func testAFreshlyBackgroundedSessionWaitingForItsOpeningWordsGetsTheListenWindow() {
        let buffered = Duration.seconds(2)
        XCTAssertEqual(
            evaluate(hasCompletedTurn: false, hasUserTurn: false, startedInBackgroundForInitialUtterance: true,
                     openingBufferedDuration: buffered),
            .closeAfter(delay: VoiceBackgroundIdlePolicy.initialUtteranceWindow + buffered,
                        reason: "no opening speech arrived in the background")
        )
        XCTAssertEqual(
            evaluate(hasCompletedTurn: false, hasUserTurn: false, openingBufferedDuration: buffered),
            .closeAfter(delay: VoiceBackgroundIdlePolicy.initialUtteranceWindow + buffered,
                        reason: "no opening speech arrived in the background")
        )
    }

    func testRunningTaskTakesPrecedenceOverPhoneTaskReturnTimer() {
        XCTAssertEqual(evaluate(awaitingPhoneTaskReturn: true, hasRunningTask: true), .keepOpen)
        XCTAssertEqual(
            evaluate(awaitingPhoneTaskReturn: true, hasRunningTask: false),
            .closeAfter(delay: .seconds(60), reason: "no follow-up after phone task")
        )
    }
}
