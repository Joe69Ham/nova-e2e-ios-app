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
@testable import Wire

/// Sprachnachricht (Joe 03.12.): nur beenden, wenn der Player zu dieser Unterhaltung gehört
/// und die Ansicht wirklich aus der Hierarchie geht. Pause und Wiedergabe sind dieselbe Entscheidung.
final class NovaSprachabbruchTests: XCTestCase {

    func testBeendetBeimPoppenDerselbenUnterhaltung() {
        let chat = NSObject()
        XCTAssertTrue(entscheidung(spieler: chat, verlassen: chat, selbstWeg: true))
    }

    func testBeendetWennDerElternteilGeht() {
        let chat = NSObject()
        XCTAssertTrue(entscheidung(spieler: chat, verlassen: chat, elternteilWeg: true))
    }

    func testBeendetWennDieNavigationGeht() {
        let chat = NSObject()
        XCTAssertTrue(entscheidung(spieler: chat, verlassen: chat, navigationWeg: true))
    }

    func testLaesstEineAndereUnterhaltungLaufen() {
        XCTAssertFalse(entscheidung(spieler: NSObject(), verlassen: NSObject(), selbstWeg: true))
    }

    func testOhnePlayerNichtBeenden() {
        XCTAssertFalse(entscheidung(spieler: nil, verlassen: NSObject(), selbstWeg: true))
    }

    func testModalesOverlayBeendetNicht() {
        let chat = NSObject()
        XCTAssertFalse(entscheidung(
            spieler: chat,
            verlassen: chat,
            selbstWeg: true,
            zeigtModalesOverlay: true
        ))
    }

    func testHintergrundBeendetNicht() {
        let chat = NSObject()
        XCTAssertFalse(entscheidung(
            spieler: chat,
            verlassen: chat,
            selbstWeg: true,
            appIstImHintergrund: true
        ))
    }

    func testProfilImStapelBeendetNicht() {
        let chat = NSObject()
        XCTAssertFalse(entscheidung(spieler: chat, verlassen: chat))
    }

    func testAnrufBeendetDieWiedergabe() {
        let eingehend = CallState.incoming(isVideo: false, shouldRing: true, degraded: false)
        XCTAssertTrue(NovaSprachabbruch.sollWegenAnrufStoppen(eingehend))
        XCTAssertTrue(NovaSprachabbruch.sollWegenAnrufStoppen(.outgoing(isVideo: true, degraded: false)))
        XCTAssertTrue(NovaSprachabbruch.sollWegenAnrufStoppen(.answered(degraded: false)))
        XCTAssertTrue(NovaSprachabbruch.sollWegenAnrufStoppen(.established))
        XCTAssertTrue(NovaSprachabbruch.sollWegenAnrufStoppen(.establishedDataChannel))
    }

    func testAnrufEndeSetztNichtFort() {
        XCTAssertFalse(NovaSprachabbruch.sollWegenAnrufStoppen(.none))
        XCTAssertFalse(NovaSprachabbruch.sollWegenAnrufStoppen(.mediaStopped))
        XCTAssertFalse(NovaSprachabbruch.sollWegenAnrufStoppen(.unknown))
        XCTAssertFalse(NovaSprachabbruch.sollWegenAnrufStoppen(.terminating(reason: .normal)))
    }

    /// Kein Abspielzustand in der Entscheidung: Pause und Wiedergabe enden gleich.
    func testPauseUndWiedergabeTeilenDieselbeEntscheidung() {
        let chat = NSObject()
        let beimVerlassen = entscheidung(spieler: chat, verlassen: chat, selbstWeg: true)
        XCTAssertTrue(beimVerlassen)
        XCTAssertFalse(NovaSprachabbruch.sollBeenden(
            spielerUnterhaltung: chat,
            verlasseneUnterhaltung: chat,
            selbstWeg: false,
            elternteilWeg: false,
            navigationWeg: false,
            zeigtModalesOverlay: false,
            appIstImHintergrund: false
        ))
    }

    private func entscheidung(
        spieler: NSObject?,
        verlassen: NSObject?,
        selbstWeg: Bool = false,
        elternteilWeg: Bool = false,
        navigationWeg: Bool = false,
        zeigtModalesOverlay: Bool = false,
        appIstImHintergrund: Bool = false
    ) -> Bool {
        NovaSprachabbruch.sollBeenden(
            spielerUnterhaltung: spieler,
            verlasseneUnterhaltung: verlassen,
            selbstWeg: selbstWeg,
            elternteilWeg: elternteilWeg,
            navigationWeg: navigationWeg,
            zeigtModalesOverlay: zeigtModalesOverlay,
            appIstImHintergrund: appIstImHintergrund
        )
    }
}
