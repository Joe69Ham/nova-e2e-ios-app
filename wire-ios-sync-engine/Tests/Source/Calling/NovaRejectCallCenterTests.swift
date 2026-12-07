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

import Foundation
import XCTest

@testable import WireSyncEngine

final class NovaRejectCallCenterTests: MessagingTest {

    var flowManager: FlowManagerMock!
    var mockAVSWrapper: MockAVSWrapper!
    var transport: NovaRejectTransport!
    var sut: WireCallCenterV3!
    var otherUser: ZMUser!
    var otherUserID: AVSIdentifier!
    let otherClientID = "caller-client"
    var selfUserID: AVSIdentifier!
    var selfClientID: String!
    var oneOnOne: ZMConversation!
    var oneOnOneID: AVSIdentifier!
    var group: ZMConversation!
    var groupID: AVSIdentifier!
    let offerSecond = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUp() {
        super.setUp()
        let selfUser = ZMUser.selfUser(in: uiMOC)
        selfUser.remoteIdentifier = UUID.create()
        selfUser.domain = BackendInfo.domain
        selfUserID = selfUser.avsIdentifier
        selfClientID = setupSelfClient(inMoc: uiMOC).remoteIdentifier

        let otherUser = ZMUser.insertNewObject(in: uiMOC)
        otherUser.remoteIdentifier = UUID()
        otherUser.domain = BackendInfo.domain
        self.otherUser = otherUser
        otherUserID = otherUser.avsIdentifier

        let oneOnOne = ZMConversation.insertNewObject(in: uiMOC)
        oneOnOne.remoteIdentifier = UUID.create()
        oneOnOne.conversationType = .oneOnOne
        oneOnOne.addParticipantAndUpdateConversationState(user: selfUser, role: nil)
        oneOnOne.addParticipantAndUpdateConversationState(user: otherUser, role: nil)
        self.oneOnOne = oneOnOne
        oneOnOneID = oneOnOne.avsIdentifier!

        let group = ZMConversation.insertNewObject(in: uiMOC)
        group.remoteIdentifier = UUID.create()
        group.conversationType = .group
        group.addParticipantAndUpdateConversationState(user: selfUser, role: nil)
        group.addParticipantAndUpdateConversationState(user: otherUser, role: nil)
        self.group = group
        groupID = group.avsIdentifier!

        flowManager = FlowManagerMock()
        transport = NovaRejectTransport()
        mockAVSWrapper = MockAVSWrapper(
            userId: selfUserID,
            clientId: "foo",
            observer: nil,
            isFederationEnabled: false
        )
        sut = WireCallCenterV3(
            userId: selfUserID,
            clientId: "foo",
            avsWrapper: mockAVSWrapper,
            uiMOC: uiMOC,
            flowManager: flowManager,
            transport: transport,
            notificationCenter: .init(),
            localDomain: "wire.com",
            isFederationEnabled: false
        )
        let conferenceCalling = Feature.fetch(name: .conferenceCalling, context: uiMOC)
        conferenceCalling?.status = .enabled
        sut.usePackagingFeatureConfig = true
        sut.isReady = true
        try! uiMOC.save()
    }

    override func tearDown() {
        sut = nil
        transport = nil
        mockAVSWrapper = nil
        flowManager = nil
        otherUser = nil
        oneOnOne = nil
        group = nil
        super.tearDown()
    }

    func testExplicitDeclineOfIncomingOneToOneSendsTheSchemaPayloadToTheCaller() throws {
        receiveOffer(sessid: "caller-session")
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertEqual(mockAVSWrapper.rejectCallCount, 1)
        let sent = try XCTUnwrap(transport.rejects.first)
        XCTAssertEqual(json(sent.data), json(Data(NovaRejectSignal.encode("caller-session").utf8)))
        XCTAssertEqual(sent.conversationId, oneOnOneID)
        XCTAssertEqual(sent.targets?.map(\.clientId), [otherClientID])
        XCTAssertEqual(sent.targets?.map(\.userId), [otherUserID.serialized])
        XCTAssertFalse(sent.overMLSSelfConversation)
        XCTAssertEqual(mockAVSWrapper.receivedCallEvents.count, 1)
    }

    func testConfstartOfferIsTheSessidThatGetsSentBack() throws {
        receiveOffer(type: "CONFSTART", sessid: "sft-session")
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        let sent = try XCTUnwrap(transport.rejects.first)
        XCTAssertEqual(json(sent.data), json(Data(NovaRejectSignal.encode("sft-session").utf8)))
    }

    func testGroupDeclineDoesNotSend() {
        receiveOffer(conversation: groupID)
        sut.handleIncomingCall(
            conversationId: groupID.serialized,
            messageTime: offerSecond,
            userId: otherUserID.serialized,
            clientId: otherClientID,
            isVideoCall: false,
            shouldRing: true,
            conversationType: .group
        )
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))

        sut.rejectCall(conversationId: groupID, explicit: true)

        XCTAssertEqual(mockAVSWrapper.rejectCallCount, 1)
        XCTAssertTrue(transport.rejects.isEmpty)
    }

    func testNonExplicitRejectDoesNotSendAndConsumesTheIncomingCall() {
        receiveOffer()
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID)
        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertEqual(mockAVSWrapper.rejectCallCount, 2)
        XCTAssertTrue(transport.rejects.isEmpty)
    }

    func testSecondExplicitTapSendsOnce() {
        receiveOffer()
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)
        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertEqual(transport.rejects.count, 1)
    }

    func testAnsweredIncomingCallDoesNotSendOrReject() throws {
        receiveOffer()
        bindRing()
        try sut.answerCall(conversation: oneOnOne, video: false)

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertEqual(mockAVSWrapper.rejectCallCount, 0)
        XCTAssertTrue(transport.rejects.isEmpty)
    }

    func testDeclineWinsTheRaceAgainstAnswer() {
        receiveOffer()
        bindRing()
        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertThrowsError(try sut.answerCall(conversation: oneOnOne, video: false))
        XCTAssertNil(mockAVSWrapper.answerCallArguments)
        XCTAssertEqual(transport.rejects.count, 1)
    }

    func testTwoOffersSendNothing() {
        receiveOffer(sessid: "one", clientId: otherClientID)
        receiveOffer(sessid: "two", clientId: otherClientID)
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertEqual(mockAVSWrapper.rejectCallCount, 1)
        XCTAssertTrue(transport.rejects.isEmpty)
    }

    func testOfferForADifferentClientSendsNothing() {
        receiveOffer(sessid: "only", clientId: "someone-else")
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertTrue(transport.rejects.isEmpty)
        XCTAssertEqual(mockAVSWrapper.rejectCallCount, 1)
    }

    func testIdenticalOffersAreDedupedAndStillSend() {
        receiveOffer(sessid: "caller-session")
        receiveOffer(sessid: "caller-session")
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertEqual(transport.rejects.count, 1)
        XCTAssertEqual(mockAVSWrapper.receivedCallEvents.count, 2)
    }

    func testMlsOneToOneSendsIntoTheConversation() throws {
        oneOnOne.messageProtocol = .mls
        receiveOffer()
        bindRing(conversationType: .oneToOne)

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        let sent = try XCTUnwrap(transport.rejects.first)
        XCTAssertNil(sent.targets)
        XCTAssertFalse(sent.overMLSSelfConversation)
    }

    func testSendFailureDoesNotRetry() {
        transport.status = 500
        receiveOffer()
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertEqual(transport.rejects.count, 1)
    }

    func testOwnOfferIsNotStoredForTheCallee() {
        receiveOffer(sender: selfUserID, clientId: selfClientID)
        bindRing()

        sut.rejectCall(conversationId: oneOnOneID, explicit: true)

        XCTAssertTrue(transport.rejects.isEmpty)
        XCTAssertEqual(mockAVSWrapper.rejectCallCount, 1)
    }

    func testCallerEndsOnceWhenEveryConditionHolds() {
        startOutgoing(video: true)
        noteOwnOffer(sessid: "caller-session")

        sut.processCallEvent(reject(sessid: "caller-session"))

        XCTAssertEqual(mockAVSWrapper.endCallCount, 1)
        XCTAssertEqual(mockAVSWrapper.setVideoStateArguments?.videoState, .stopped)
        XCTAssertEqual(sut.callSnapshots[oneOnOneID]?.videoState, .stopped)
        XCTAssertTrue(sut.novaConsumeRemoteDecline(for: oneOnOneID))
        XCTAssertFalse(sut.novaConsumeRemoteDecline(for: oneOnOneID))
        XCTAssertTrue(mockAVSWrapper.receivedCallEvents.isEmpty)

        sut.processCallEvent(reject(sessid: "caller-session"))
        XCTAssertEqual(mockAVSWrapper.endCallCount, 1)
    }

    func testEachConditionFailsOnItsOwn() throws {
        startOutgoing()
        noteOwnOffer(sessid: "caller-session")

        sut.processCallEvent(reject(sessid: "caller-session", sender: selfUserID))
        XCTAssertEqual(mockAVSWrapper.endCallCount, 0)

        let stranger = ZMUser.insertNewObject(in: uiMOC)
        stranger.remoteIdentifier = UUID()
        stranger.domain = BackendInfo.domain
        sut.processCallEvent(reject(sessid: "caller-session", sender: stranger.avsIdentifier))
        XCTAssertEqual(mockAVSWrapper.endCallCount, 0)

        sut.processCallEvent(reject(sessid: "other-session"))
        XCTAssertEqual(mockAVSWrapper.endCallCount, 0)

        sut.processCallEvent(reject(sessid: "caller-session", version: 2))
        sut.processCallEvent(reject(sessid: "caller-session", version: "1"))
        XCTAssertEqual(mockAVSWrapper.endCallCount, 0)
        XCTAssertTrue(mockAVSWrapper.receivedCallEvents.isEmpty)

        sut.processCallEvent(reject(sessid: "caller-session"))
        XCTAssertEqual(mockAVSWrapper.endCallCount, 1)
    }

    func testSignalWithoutARingingAttemptDoesNothing() {
        sut.processCallEvent(reject(sessid: "caller-session"))
        XCTAssertEqual(mockAVSWrapper.endCallCount, 0)
        XCTAssertTrue(mockAVSWrapper.receivedCallEvents.isEmpty)
    }

    func testAnsweredOutgoingCallIgnoresTheSignalBeforeTheSnapshotUpdates() {
        startOutgoing()
        noteOwnOffer(sessid: "caller-session")
        sut.handleAnsweredCall(conversationId: oneOnOneID.serialized)

        sut.processCallEvent(reject(sessid: "caller-session"))

        XCTAssertEqual(mockAVSWrapper.endCallCount, 0)
        XCTAssertTrue(mockAVSWrapper.receivedCallEvents.isEmpty)
    }

    func testBufferedRejectEndsWithoutReachingAVS() {
        sut.isReady = false
        startOutgoing()
        noteOwnOffer(sessid: "caller-session")
        sut.processCallEvent(reject(sessid: "caller-session"))
        XCTAssertEqual(mockAVSWrapper.endCallCount, 0)
        XCTAssertTrue(mockAVSWrapper.receivedCallEvents.isEmpty)

        sut.setCallReady(version: 3)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))

        XCTAssertEqual(mockAVSWrapper.endCallCount, 1)
        XCTAssertTrue(mockAVSWrapper.receivedCallEvents.isEmpty)
    }

    func testReplayOnAFreshCenterIsIgnored() {
        let replay = makeCenter()
        replay.center.isReady = true
        replay.center.processCallEvent(reject(sessid: "caller-session"))

        XCTAssertEqual(replay.mock.endCallCount, 0)
        XCTAssertTrue(replay.mock.receivedCallEvents.isEmpty)
        XCTAssertFalse(replay.center.novaConsumeRemoteDecline(for: oneOnOneID))
    }

    func testNewAttemptRetiresTheOldSessid() {
        startOutgoing()
        noteOwnOffer(sessid: "old")
        startOutgoing()
        let endedByRedial = mockAVSWrapper.endCallCount
        noteOwnOffer(sessid: "old")
        sut.processCallEvent(reject(sessid: "old"))
        XCTAssertEqual(mockAVSWrapper.endCallCount, endedByRedial)

        noteOwnOffer(sessid: "new")
        sut.processCallEvent(reject(sessid: "new"))
        XCTAssertEqual(mockAVSWrapper.endCallCount, endedByRedial + 1)
    }

    func testHangupWhileRingingDoesNotDropTheNextIncomingEstablished() {
        startOutgoing()
        sut.closeCall(conversationId: oneOnOneID)

        sut.handleAnsweredCall(conversationId: oneOnOneID.serialized)
        sut.handleEstablishedCall(conversationId: oneOnOneID.serialized)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
        XCTAssertEqual(sut.callSnapshots[oneOnOneID]?.callState, .terminating(reason: .normal))
        XCTAssertNil(sut.establishedDate)

        bindRing()
        sut.handleAnsweredCall(conversationId: oneOnOneID.serialized)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
        sut.handleEstablishedCall(conversationId: oneOnOneID.serialized)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
        XCTAssertEqual(sut.callSnapshots[oneOnOneID]?.callState, .established)
        XCTAssertNotNil(sut.establishedDate)
    }

    func testOutgoingTimeoutDoesNotDropTheNextIncomingEstablished() {
        startOutgoing()
        sut.handleCallEnd(
            reason: .timeout,
            conversationId: oneOnOneID.serialized,
            messageTime: nil,
            userId: selfUserID.serialized
        )
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))

        sut.handleEstablishedCall(conversationId: oneOnOneID.serialized)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
        XCTAssertNil(sut.establishedDate)
        XCTAssertNil(sut.callSnapshots[oneOnOneID])

        bindRing()
        sut.handleAnsweredCall(conversationId: oneOnOneID.serialized)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
        sut.handleEstablishedCall(conversationId: oneOnOneID.serialized)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
        XCTAssertEqual(sut.callSnapshots[oneOnOneID]?.callState, .established)
    }

    func testRemoteDeclineSuppressesMissedOnlyUntilTheNextIncomingCall() {
        startOutgoing()
        noteOwnOffer(sessid: "caller-session")
        sut.processCallEvent(reject(sessid: "caller-session"))
        XCTAssertTrue(sut.novaSuppressesMissed(oneOnOneID))

        var posted = false
        let token = NotificationCenter.default.addObserver(
            forName: WireCallCenterMissedCallNotification.notificationName,
            object: nil,
            queue: nil
        ) { _ in
            posted = true
        }
        sut.missed(
            conversationId: oneOnOneID,
            userId: otherUserID,
            timestamp: offerSecond,
            isVideoCall: false
        )
        XCTAssertFalse(posted)

        bindRing()
        XCTAssertFalse(sut.novaSuppressesMissed(oneOnOneID))
        sut.missed(
            conversationId: oneOnOneID,
            userId: otherUserID,
            timestamp: offerSecond,
            isVideoCall: false
        )
        NotificationCenter.default.removeObserver(token)
        XCTAssertTrue(posted)

        sut.handleAnsweredCall(conversationId: oneOnOneID.serialized)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
        sut.handleEstablishedCall(conversationId: oneOnOneID.serialized)
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
        XCTAssertEqual(sut.callSnapshots[oneOnOneID]?.callState, .established)
    }

    func testRemoteDeclineSuppressesTheMissedCallNotification() {
        startOutgoing()
        noteOwnOffer(sessid: "caller-session")
        sut.processCallEvent(reject(sessid: "caller-session"))

        // ZMTNotificationExpectation hat kein isInverted. Die Meldung geht an das Default-Center.
        var posted = false
        let token = NotificationCenter.default.addObserver(
            forName: WireCallCenterMissedCallNotification.notificationName,
            object: nil,
            queue: nil
        ) { _ in
            posted = true
        }
        sut.missed(
            conversationId: oneOnOneID,
            userId: otherUserID,
            timestamp: offerSecond,
            isVideoCall: false
        )
        NotificationCenter.default.removeObserver(token)
        XCTAssertFalse(posted)
    }

    func testUnknownCallingTypeIsStillForwarded() {
        sut.processCallEvent(
            CallEvent(
                data: Data("{\"type\":\"WIRE_UNKNOWN\"}".utf8),
                currentTimestamp: offerSecond,
                serverTimestamp: offerSecond,
                conversationId: oneOnOneID,
                userId: otherUserID,
                clientId: otherClientID
            )
        )
        XCTAssertEqual(mockAVSWrapper.receivedCallEvents.count, 1)
        XCTAssertEqual(mockAVSWrapper.endCallCount, 0)
    }

    private func receiveOffer(
        type: String = "SETUP",
        sessid: String = "caller-session",
        resp: Bool? = false,
        sender: AVSIdentifier? = nil,
        clientId: String? = nil,
        conversation: AVSIdentifier? = nil
    ) {
        var fields = "{\"type\":\"\(type)\",\"sessid\":\"\(sessid)\""
        if let resp {
            fields += ",\"resp\":\(resp ? "true" : "false")"
        }
        fields += "}"
        sut.processCallEvent(
            CallEvent(
                data: Data(fields.utf8),
                currentTimestamp: offerSecond,
                serverTimestamp: offerSecond,
                conversationId: conversation ?? oneOnOneID,
                userId: sender ?? otherUserID,
                clientId: clientId ?? otherClientID
            )
        )
    }

    private func bindRing(
        at date: Date? = nil,
        clientId: String? = nil,
        conversationType: AVSConversationType = .oneToOne
    ) {
        sut.handleIncomingCall(
            conversationId: oneOnOneID.serialized,
            messageTime: date ?? offerSecond,
            userId: otherUserID.serialized,
            clientId: clientId ?? otherClientID,
            isVideoCall: false,
            shouldRing: true,
            conversationType: conversationType
        )
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
    }

    private func startOutgoing(video: Bool = false) {
        try! sut.startCall(in: oneOnOne, isVideo: video)
    }

    private func noteOwnOffer(sessid: String, type: String = "SETUP") {
        let data = Data("{\"type\":\"\(type)\",\"sessid\":\"\(sessid)\",\"resp\":false}".utf8)
        sut.handleCallMessageRequest(
            token: UnsafeMutableRawPointer(bitPattern: 1)!,
            conversationId: oneOnOneID.serialized,
            senderUserId: selfUserID.serialized,
            senderClientId: selfClientID,
            targets: nil,
            data: data
        )
        XCTAssertTrue(waitForAllGroupsToBeEmpty(withTimeout: 0.5))
    }

    private func reject(sessid: String, version: Any = 1, sender: AVSIdentifier? = nil) -> CallEvent {
        let versionJSON: String
        if let text = version as? String {
            versionJSON = "\"\(text)\""
        } else {
            versionJSON = "\(version)"
        }
        return CallEvent(
            data: Data("{\"type\":\"NOVA_REJECT\",\"nova_v\":\(versionJSON),\"sessid\":\"\(sessid)\"}".utf8),
            currentTimestamp: offerSecond,
            serverTimestamp: offerSecond,
            conversationId: oneOnOneID,
            userId: sender ?? otherUserID,
            clientId: otherClientID
        )
    }

    private func json(_ data: Data) -> NSDictionary {
        (try? JSONSerialization.jsonObject(with: data)) as? NSDictionary ?? [:]
    }

    private func makeCenter() -> (center: WireCallCenterV3, mock: MockAVSWrapper, transport: NovaRejectTransport) {
        let mock = MockAVSWrapper(
            userId: selfUserID,
            clientId: "foo",
            observer: nil,
            isFederationEnabled: false
        )
        let transport = NovaRejectTransport()
        let center = WireCallCenterV3(
            userId: selfUserID,
            clientId: "foo",
            avsWrapper: mock,
            uiMOC: uiMOC,
            flowManager: flowManager,
            transport: transport,
            notificationCenter: .init(),
            localDomain: "wire.com",
            isFederationEnabled: false
        )
        return (center, mock, transport)
    }

}

final class NovaRejectTransport: WireCallCenterTransport {

    struct Sent: Equatable {
        let data: Data
        let conversationId: AVSIdentifier
        let targets: [AVSClient]?
        let overMLSSelfConversation: Bool
    }

    var sent: [Sent] = []
    var status = 200

    var rejects: [Sent] {
        sent.filter { sent in
            guard
                let object = try? JSONSerialization.jsonObject(with: sent.data) as? [String: Any],
                let type = object["type"] as? String
            else {
                return false
            }
            return type == "NOVA_REJECT"
        }
    }

    func send(
        data: Data,
        conversationId: AVSIdentifier,
        targets: [AVSClient]?,
        overMLSSelfConversation: Bool,
        completionHandler: @escaping ((Int) -> Void)
    ) {
        sent.append(
            Sent(
                data: data,
                conversationId: conversationId,
                targets: targets,
                overMLSSelfConversation: overMLSSelfConversation
            )
        )
        completionHandler(status)
    }

    func sendSFT(data: Data, url: URL, completionHandler: @escaping ((Result<Data, Error>) -> Void)) {}

    func requestCallConfig(completionHandler: @escaping CallConfigRequestCompletion) {}

    func requestClientsList(conversationId: AVSIdentifier, completionHandler: @escaping ([AVSClient]) -> Void) {}

}
