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

final class NovaRejectSignalTests: XCTestCase {

    private let canonical = "{\"type\":\"NOVA_REJECT\",\"nova_v\":1,\"sessid\":\"caller-session\"}"

    func testEncodeMatchesTheSchemaExampleWithoutTheTrailingNewline() throws {
        XCTAssertEqual(NovaRejectSignal.encode("caller-session"), canonical)

        let file = try exampleFile()
        XCTAssertEqual(file, Data((canonical + "\n").utf8))
        guard case let .reject(signal?) = NovaRejectSignal.classify(file) else {
            return XCTFail("Beispiel ist kein NOVA_REJECT v1")
        }
        XCTAssertEqual(signal.sessid, "caller-session")
    }

    func testEncodeEscapesTheSessid() {
        XCTAssertEqual(
            NovaRejectSignal.encode("a\"b\\c"),
            "{\"type\":\"NOVA_REJECT\",\"nova_v\":1,\"sessid\":\"a\\\"b\\\\c\"}"
        )
    }

    func testVersionMustBeTheUnquotedNumberOne() {
        XCTAssertEqual(classify("{\"type\":\"NOVA_REJECT\",\"nova_v\":\"1\",\"sessid\":\"caller-session\"}"), .reject(nil))
        XCTAssertEqual(classify("{\"type\":\"NOVA_REJECT\",\"nova_v\":true,\"sessid\":\"caller-session\"}"), .reject(nil))
        XCTAssertEqual(classify("{\"type\":\"NOVA_REJECT\",\"nova_v\":2,\"sessid\":\"caller-session\"}"), .reject(nil))
        XCTAssertEqual(classify("{\"type\":\"NOVA_REJECT\",\"nova_v\":1}"), .reject(nil))
        XCTAssertEqual(classify("{\"type\":\"NOVA_REJECT\",\"nova_v\":1,\"sessid\":\"\"}"), .reject(nil))
    }

    func testUnknownFieldsAndKeyOrderStillDecode() {
        let reordered = Data("{\"sessid\":\"caller-session\",\"extra\":true,\"nova_v\":1,\"type\":\"NOVA_REJECT\"}".utf8)
        XCTAssertEqual(NovaRejectSignal.classify(reordered), .reject(NovaRejectSignal(sessid: "caller-session")))
        XCTAssertEqual(classify("{\"type\":\"OTHER\"}"), .other)
        XCTAssertEqual(classify("[]"), .other)
    }

    func testOfferSessidAcceptsSetupAndConfstartWithMissingOrFalseResp() {
        XCTAssertEqual(offer("{\"type\":\"SETUP\",\"sessid\":\"a\",\"resp\":false}"), "a")
        XCTAssertEqual(offer("{\"type\":\"SETUP\",\"sessid\":\"a\"}"), "a")
        XCTAssertEqual(offer("{\"type\":\"CONFSTART\",\"sessid\":\"b\",\"resp\":false}"), "b")
        XCTAssertEqual(offer("{\"type\":\"CONFSTART\",\"sessid\":\"b\"}"), "b")
        XCTAssertNil(offer("{\"type\":\"SETUP\",\"sessid\":\"a\",\"resp\":true}"))
        XCTAssertNil(offer("{\"type\":\"SETUP\",\"sessid\":\"a\",\"resp\":\"false\"}"))
        XCTAssertNil(offer("{\"type\":\"SETUP\",\"sessid\":\"a\",\"resp\":0}"))
        XCTAssertNil(offer("{\"type\":\"GROUPSTART\",\"sessid\":\"a\",\"resp\":false}"))
        XCTAssertNil(offer("{\"type\":\"SETUP\",\"sessid\":\"\",\"resp\":false}"))
    }

    func testRejectIsNotAJournalCallEvent() {
        XCTAssertFalse(NovaRejectSignal.isJournalCallEvent(Data(canonical.utf8)))
        let setup = Data("{\"type\":\"SETUP\",\"src_clientid\":\"abc\",\"resp\":false}".utf8)
        XCTAssertTrue(NovaRejectSignal.isJournalCallEvent(setup))
    }

    func testEndKindPrefersRemoteDeclineUnlessTheCallWasAnswered() {
        XCTAssertEqual(
            NovaCallEndTracker.oneToOneEndKind(
                wasAnswered: true,
                remoteDeclined: true,
                isMissed: true,
                isNoAnswer: true
            ),
            .ended
        )
        XCTAssertEqual(
            NovaCallEndTracker.oneToOneEndKind(
                wasAnswered: false,
                remoteDeclined: true,
                isMissed: true,
                isNoAnswer: true
            ),
            .declined
        )
        XCTAssertEqual(
            NovaCallEndTracker.oneToOneEndKind(
                wasAnswered: false,
                remoteDeclined: false,
                isMissed: true,
                isNoAnswer: true
            ),
            .missed
        )
        XCTAssertEqual(
            NovaCallEndTracker.oneToOneEndKind(
                wasAnswered: false,
                remoteDeclined: false,
                isMissed: false,
                isNoAnswer: true
            ),
            .noAnswer
        )
        XCTAssertEqual(
            NovaCallEndTracker.oneToOneEndKind(
                wasAnswered: false,
                remoteDeclined: false,
                isMissed: false,
                isNoAnswer: false
            ),
            .none
        )
    }

    func testClosedOutgoingAttemptDoesNotSwallowTheNextIncomingEstablished() {
        let conversation = AVSIdentifier(identifier: UUID(), domain: "wire.com", isFederationEnabled: false)
        let binding = NovaRejectBook.RingBinding(
            user: AVSIdentifier(identifier: UUID(), domain: "wire.com", isFederationEnabled: false),
            clientId: "client",
            second: 1
        )

        for finishedByTimeout in [true, false] {
            var book = NovaRejectBook()
            book.beginOutgoingAttempt(conversation)
            if finishedByTimeout {
                closeByFinish(&book, conversation)
            } else {
                closeByDecline(&book, conversation)
            }
            XCTAssertFalse(book.noteRemoteAnswered(conversation))

            book.bindIncomingRing(conversation, binding: binding)
            XCTAssertTrue(book.noteRemoteAnswered(conversation))
        }
    }

    func testSuppressMissedAppliesOnlyToTheRejectedAttempt() {
        var book = NovaRejectBook()
        let conversation = AVSIdentifier(identifier: UUID(), domain: "wire.com", isFederationEnabled: false)
        book.beginOutgoingAttempt(conversation)
        closeByDecline(&book, conversation)
        XCTAssertTrue(book.suppressesMissed(conversation))

        book.bindIncomingRing(
            conversation,
            binding: NovaRejectBook.RingBinding(
                user: AVSIdentifier(identifier: UUID(), domain: "wire.com", isFederationEnabled: false),
                clientId: "client",
                second: 2
            )
        )
        XCTAssertFalse(book.suppressesMissed(conversation))
        XCTAssertTrue(book.noteRemoteAnswered(conversation))
    }

    func testNewOutgoingAttemptClearsTheClosedCallerBooking() {
        var book = NovaRejectBook()
        let conversation = AVSIdentifier(identifier: UUID(), domain: "wire.com", isFederationEnabled: false)
        book.beginOutgoingAttempt(conversation)
        book.noteOutgoingOffer(conversation, sessid: "old")
        closeByDecline(&book, conversation)
        XCTAssertTrue(book.suppressesMissed(conversation))

        book.beginOutgoingAttempt(conversation)
        XCTAssertFalse(book.suppressesMissed(conversation))
        XCTAssertEqual(
            book.claimCallerDecline(conversation: conversation, sessid: "old", senderMatches: true),
            .ignored("sessid")
        )
        XCTAssertTrue(book.noteRemoteAnswered(conversation))
    }

    private func closeByFinish(_ book: inout NovaRejectBook, _ conversation: AVSIdentifier) {
        book.noteCallerFinished(conversation)
    }

    private func closeByDecline(_ book: inout NovaRejectBook, _ conversation: AVSIdentifier) {
        book.noteOutgoingOffer(conversation, sessid: "caller-session")
        XCTAssertEqual(
            book.claimCallerDecline(conversation: conversation, sessid: "caller-session", senderMatches: true),
            .won
        )
    }

    private func classify(_ json: String) -> NovaRejectSignal.Classification {
        NovaRejectSignal.classify(Data(json.utf8))
    }

    private func offer(_ json: String) -> String? {
        NovaRejectSignal.offerSessid(in: Data(json.utf8))
    }

    private func exampleFile() throws -> Data {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("nova-reject-v1-beispiel.json")
        if FileManager.default.fileExists(atPath: source.path) {
            return try Data(contentsOf: source)
        }
        let bundle = Bundle(for: NovaRejectSignalTests.self)
        let bundled = bundle.url(forResource: "nova-reject-v1-beispiel", withExtension: "json")
            ?? bundle.url(
                forResource: "nova-reject-v1-beispiel",
                withExtension: "json",
                subdirectory: "Source/Calling"
            )
        return try Data(contentsOf: try XCTUnwrap(bundled))
    }

}
