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

import WireSyncEngine
import XCTest

/// Design D (Joe 07.12.): minimiertes 1:1-Klingeln holt das Blatt zurück.
/// Ein minimierter laufender Anruf bleibt der Balken. Gruppe bleibt beim Balken.
final class NovaKlingelblattEndeTests: XCTestCase {

    func testMinimiertUndEingehendKlingeltZeigtDasBlatt() {
        let ringing = CallState.incoming(isVideo: false, shouldRing: true, degraded: false)
        XCTAssertEqual(
            NovaRingSheetRestore.surface(
                isOneOnOne: true,
                state: ringing,
                usesCallKit: false,
                isMinimized: true,
                waitingForCall: false
            ),
            .sheet
        )
    }

    func testMinimiertUndLaufendBleibtDerBalken() {
        XCTAssertEqual(
            NovaRingSheetRestore.surface(
                isOneOnOne: true,
                state: .established,
                usesCallKit: false,
                isMinimized: true,
                waitingForCall: false
            ),
            .bar
        )
        XCTAssertEqual(
            NovaRingSheetRestore.surface(
                isOneOnOne: true,
                state: .outgoing(isVideo: false, degraded: false),
                usesCallKit: false,
                isMinimized: true,
                waitingForCall: false
            ),
            .bar
        )
    }

    func testGruppeUndCallKitBleibenBeimBalkenWennMinimiert() {
        let ringing = CallState.incoming(isVideo: false, shouldRing: true, degraded: false)
        XCTAssertEqual(
            NovaRingSheetRestore.surface(
                isOneOnOne: false,
                state: ringing,
                usesCallKit: false,
                isMinimized: true,
                waitingForCall: false
            ),
            .bar
        )
        XCTAssertEqual(
            NovaRingSheetRestore.surface(
                isOneOnOne: true,
                state: ringing,
                usesCallKit: true,
                isMinimized: true,
                waitingForCall: false
            ),
            .bar
        )
        XCTAssertEqual(
            NovaRingSheetRestore.surface(
                isOneOnOne: false,
                state: ringing,
                usesCallKit: false,
                isMinimized: false,
                waitingForCall: false
            ),
            .sheet
        )
    }
}
