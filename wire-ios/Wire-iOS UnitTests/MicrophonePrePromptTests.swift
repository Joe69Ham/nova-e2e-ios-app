//
// Nova E2E
// Copyright (C) 2026 Avegando AI Labs LLC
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

import AVFoundation
import XCTest

@testable import Wire

final class MicrophonePrePromptTests: XCTestCase {

    func testAsksWhenTheSystemHasNotDecided() {
        XCTAssertTrue(MicrophonePrePrompt.shouldAsk(.notDetermined))
    }

    func testDoesNotAskAgainAfterDenial() {
        XCTAssertFalse(MicrophonePrePrompt.shouldAsk(.denied))
    }

    func testDoesNotAskWhenRestricted() {
        XCTAssertFalse(MicrophonePrePrompt.shouldAsk(.restricted))
    }

    func testDoesNotAskWhenAlreadyGranted() {
        XCTAssertFalse(MicrophonePrePrompt.shouldAsk(.granted))
    }

    func testMapsAnUndecidedSystemStatusToAsk() {
        let state = MicrophoneAuthorizationState(captureStatus: .notDetermined)
        XCTAssertEqual(state, .notDetermined)
        XCTAssertTrue(MicrophonePrePrompt.shouldAsk(state))
    }

    func testMapsADeniedSystemStatusToStayQuiet() {
        let state = MicrophoneAuthorizationState(captureStatus: .denied)
        XCTAssertEqual(state, .denied)
        XCTAssertFalse(MicrophonePrePrompt.shouldAsk(state))
    }

    func testMapsAGrantedSystemStatusToStayQuiet() {
        XCTAssertEqual(MicrophoneAuthorizationState(captureStatus: .authorized), .granted)
        XCTAssertFalse(MicrophonePrePrompt.shouldAsk(.granted))
    }

    func testMapsARestrictedSystemStatusToStayQuiet() {
        XCTAssertEqual(MicrophoneAuthorizationState(captureStatus: .restricted), .restricted)
        XCTAssertFalse(MicrophonePrePrompt.shouldAsk(.restricted))
    }

    func testLaunchPromptAsksOnceWhileTheSystemHasNotDecided() {
        var prompt = MicrophoneLaunchPrompt()
        XCTAssertTrue(prompt.shouldOffer(
            state: .notDetermined,
            isAuthenticated: true,
            isApplicationActive: true,
            isCallInterfaceVisible: false
        ))

        prompt.markOffered()

        XCTAssertFalse(prompt.shouldOffer(
            state: .notDetermined,
            isAuthenticated: true,
            isApplicationActive: true,
            isCallInterfaceVisible: false
        ))
    }

    func testLaunchPromptDoesNotAskAfterTheUserAllowedTheMicrophone() {
        let prompt = MicrophoneLaunchPrompt()
        XCTAssertFalse(prompt.shouldOffer(
            state: .granted,
            isAuthenticated: true,
            isApplicationActive: true,
            isCallInterfaceVisible: false
        ))
    }

    func testLaunchPromptDoesNotAskAfterTheUserDeniedTheMicrophone() {
        let prompt = MicrophoneLaunchPrompt()
        XCTAssertFalse(prompt.shouldOffer(
            state: .denied,
            isAuthenticated: true,
            isApplicationActive: true,
            isCallInterfaceVisible: false
        ))
    }

    func testLaunchPromptDoesNotAskWhileACallOrCallKitScreenIsUp() {
        let prompt = MicrophoneLaunchPrompt()
        XCTAssertFalse(prompt.shouldOffer(
            state: .notDetermined,
            isAuthenticated: true,
            isApplicationActive: true,
            isCallInterfaceVisible: true
        ))
    }

    func testLaunchPromptDoesNotAskBeforeSignInOrBeforeTheAppIsActive() {
        let prompt = MicrophoneLaunchPrompt()
        XCTAssertFalse(prompt.shouldOffer(
            state: .notDetermined,
            isAuthenticated: false,
            isApplicationActive: true,
            isCallInterfaceVisible: false
        ))
        XCTAssertFalse(prompt.shouldOffer(
            state: .notDetermined,
            isAuthenticated: true,
            isApplicationActive: false,
            isCallInterfaceVisible: false
        ))
    }

    func testRecordPermissionUndeterminedIsTheOnlyLaunchAsk() {
        XCTAssertEqual(MicrophoneAuthorizationState(recordPermission: .undetermined), .notDetermined)
        XCTAssertTrue(MicrophonePrePrompt.shouldAsk(.notDetermined))
        XCTAssertEqual(MicrophoneAuthorizationState(recordPermission: .denied), .denied)
        XCTAssertFalse(MicrophonePrePrompt.shouldAsk(.denied))
        XCTAssertEqual(MicrophoneAuthorizationState(recordPermission: .granted), .granted)
        XCTAssertFalse(MicrophonePrePrompt.shouldAsk(.granted))
    }
}
