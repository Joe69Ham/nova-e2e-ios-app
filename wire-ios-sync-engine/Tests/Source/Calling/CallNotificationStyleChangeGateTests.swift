//
// Wire
// Copyright (C) 2026 Wire Swiss GmbH
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see http://www.gnu.org/licenses/.
//

import XCTest
@testable import WireSyncEngine

final class CallNotificationStyleChangeGateTests: XCTestCase {

    private final class Token {}

    private var currentStyle: CallNotificationStyle = .pushNotifications
    private var callInProgress = false
    private var appliedStyles: [CallNotificationStyle] = []
    private var observeCount = 0
    private var onCallStateChange: (() -> Void)?
    private var sut: CallNotificationStyleChangeGate!

    override func setUp() {
        super.setUp()
        currentStyle = .pushNotifications
        callInProgress = false
        appliedStyles = []
        observeCount = 0
        onCallStateChange = nil
        sut = CallNotificationStyleChangeGate(
            currentStyle: { [unowned self] in currentStyle },
            isCallInProgress: { [unowned self] in callInProgress },
            apply: { [unowned self] style in
                appliedStyles.append(style)
                currentStyle = style
            },
            observeCallStateChanges: { [unowned self] onChange in
                observeCount += 1
                onCallStateChange = onChange
                return Token()
            }
        )
    }

    override func tearDown() {
        sut = nil
        onCallStateChange = nil
        super.tearDown()
    }

    func testThatStyleIsAppliedImmediately_WhenNoCallIsInProgress() {
        // when
        sut.request(.callKit)

        // then
        XCTAssertEqual(appliedStyles, [.callKit])
        XCTAssertNil(sut.pendingStyle)
        XCTAssertEqual(observeCount, 0)
    }

    func testThatSameStyleIsNotReappliedDuringACall() {
        // given
        callInProgress = true

        // when
        sut.request(.pushNotifications)

        // then nothing is touched while the call runs (re-applying would reset the AVS audio start mode)
        XCTAssertEqual(appliedStyles, [])
        XCTAssertNil(sut.pendingStyle)
    }

    func testThatSameStyleIsAppliedImmediately_WithoutACall() {
        // when (e.g. at launch, so AVS gets its audio start mode once)
        sut.request(.pushNotifications)

        // then
        XCTAssertEqual(appliedStyles, [.pushNotifications])
        XCTAssertNil(sut.pendingStyle)
    }

    func testThatStyleChangeIsDeferred_WhileACallIsInProgress() {
        // given
        callInProgress = true

        // when
        sut.request(.callKit)

        // then
        XCTAssertEqual(appliedStyles, [])
        XCTAssertEqual(sut.pendingStyle, .callKit)
        XCTAssertEqual(observeCount, 1)
    }

    func testThatDeferredStyleIsNotApplied_WhileTheCallIsStillInProgress() {
        // given
        callInProgress = true
        sut.request(.callKit)

        // when
        onCallStateChange?()

        // then
        XCTAssertEqual(appliedStyles, [])
        XCTAssertEqual(sut.pendingStyle, .callKit)
    }

    func testThatDeferredStyleIsApplied_WhenTheCallEnds() {
        // given
        callInProgress = true
        sut.request(.callKit)

        // when
        callInProgress = false
        onCallStateChange?()

        // then
        XCTAssertEqual(appliedStyles, [.callKit])
        XCTAssertNil(sut.pendingStyle)

        // and a later call state change does not apply it again
        onCallStateChange?()
        XCTAssertEqual(appliedStyles, [.callKit])
    }

    func testThatTheLatestRequestWins_AndObservationStartsOnlyOnce() {
        // given
        callInProgress = true
        sut.request(.callKit)

        // when switched back during the same call
        sut.request(.pushNotifications)

        // then nothing is pending, nothing was applied during the call and nothing changes when the call ends
        XCTAssertNil(sut.pendingStyle)
        XCTAssertEqual(appliedStyles, [])
        callInProgress = false
        onCallStateChange?()
        XCTAssertEqual(appliedStyles, [])
        XCTAssertEqual(observeCount, 1)
    }

    func testThatOnlyCallsUsingAudioOrRingingBlockTheChange() {
        XCTAssertTrue(CallState.established.blocksCallNotificationStyleChange)
        XCTAssertTrue(CallState.establishedDataChannel.blocksCallNotificationStyleChange)
        XCTAssertTrue(CallState.answered(degraded: false).blocksCallNotificationStyleChange)
        XCTAssertTrue(CallState.outgoing(isVideo: false, degraded: false).blocksCallNotificationStyleChange)
        XCTAssertTrue(CallState.mediaStopped.blocksCallNotificationStyleChange)
        XCTAssertTrue(
            CallState.incoming(isVideo: false, shouldRing: true, degraded: false).blocksCallNotificationStyleChange
        )
        XCTAssertFalse(
            CallState.incoming(isVideo: false, shouldRing: false, degraded: false).blocksCallNotificationStyleChange
        )
        XCTAssertFalse(CallState.none.blocksCallNotificationStyleChange)
        XCTAssertFalse(CallState.terminating(reason: .normal).blocksCallNotificationStyleChange)
        XCTAssertFalse(CallState.unknown.blocksCallNotificationStyleChange)
    }
}

final class CallStateChangeForwarderTests: MessagingTest {

    func testThatItForwardsTerminatingEvenIfConversationAndCallerCannotBeFetched() {
        // given: ids that do not exist in the database (e.g. conversation deleted or left during the call)
        let changed = customExpectation(description: "call state change forwarded")
        let sut = CallStateChangeForwarder { changed.fulfill() }

        // when
        WireCallCenterCallStateNotification(
            context: uiMOC,
            callState: .terminating(reason: .normal),
            conversationId: AVSIdentifier(identifier: UUID(), domain: "example.com", isFederationEnabled: false),
            callerId: AVSIdentifier(identifier: UUID(), domain: "example.com", isFederationEnabled: false),
            messageTime: nil,
            previousCallState: .established
        ).post(in: uiMOC.notificationContext)

        // then
        XCTAssertTrue(waitForCustomExpectations(withTimeout: 0.5))
        withExtendedLifetime(sut) {}
    }
}
