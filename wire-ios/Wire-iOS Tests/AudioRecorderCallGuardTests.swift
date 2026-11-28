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
@testable import Wire

/// Nova E2E: Die Sprachaufnahme darf während eines Anrufs die Audio-Sitzung nicht anfassen.
final class AudioRecorderCallGuardTests: XCTestCase {

    private var userSession: UserSessionMock!
    private var sut: AudioRecorder!

    override func setUp() {
        super.setUp()
        userSession = UserSessionMock()
        sut = AudioRecorder(maxRecordingDuration: 10, maxFileSize: nil, userSession: userSession)
    }

    override func tearDown() {
        sut = nil
        userSession = nil
        super.tearDown()
    }

    func testThatRecordingDoesNotStart_WhenCallIsOngoing() {
        // given
        sut.isCallOngoing = { true }
        var completionCalled = false

        // when
        sut.startRecording { _ in completionCalled = true }

        // then
        XCTAssertNil(sut.audioRecorder, "no recorder (and no audio session change) during a call")
        XCTAssertFalse(completionCalled)
        XCTAssertEqual(sut.state, .initializing)
    }

    func testThatDefaultCallCheck_IsFalseForNonZMUserSession() {
        // then
        XCTAssertFalse(sut.isCallOngoing())
    }
}
