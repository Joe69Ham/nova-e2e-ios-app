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

    func testAusgehendOhneAnnahmeIstKeineAntwortSelbstAuflegenNicht() {
        let id = UUID()
        let outgoing = CallState.outgoing(isVideo: false, degraded: false)
        var timedOut = NovaCallEndTracker()
        timedOut.note(state: outgoing, previous: nil, conversationID: id, accountShowsInAppRing: false)
        XCTAssertTrue(timedOut.isNoAnswer(conversationID: id, reason: .timeout))
        XCTAssertFalse(timedOut.isNoAnswer(conversationID: id, reason: .normal))

        var hungUp = NovaCallEndTracker()
        hungUp.note(
            state: .terminating(reason: .normal),
            previous: outgoing,
            conversationID: id,
            accountShowsInAppRing: false
        )
        XCTAssertFalse(hungUp.isNoAnswer(conversationID: id, reason: .normal))
    }

    func testKeineAntwortUndAbgelehntHabenTitelUndSchliessenNachVerzoegerung() throws {
        let app = Bundle(for: NovaCallEndedViewController.self)
        let german = try XCTUnwrap(Bundle(url: try XCTUnwrap(app.url(forResource: "de", withExtension: "lproj"))))
        let english = try XCTUnwrap(Bundle(url: try XCTUnwrap(app.url(forResource: "Base", withExtension: "lproj"))))
        XCTAssertEqual(
            german.localizedString(forKey: "nova.call.no_answer", value: "MISSING", table: "Localizable"),
            "Keine Antwort"
        )
        XCTAssertEqual(
            german.localizedString(forKey: "nova.call.declined", value: "MISSING", table: "Localizable"),
            "Anruf abgelehnt"
        )
        XCTAssertEqual(
            english.localizedString(forKey: "nova.call.no_answer", value: "MISSING", table: "Localizable"),
            "No answer"
        )
        XCTAssertEqual(
            english.localizedString(forKey: "nova.call.declined", value: "MISSING", table: "Localizable"),
            "Call declined"
        )

        let noAnswer = NovaCallEndedViewController.statusLine(for: .noAnswer)
        let declined = NovaCallEndedViewController.statusLine(for: .declined)
        XCTAssertFalse(noAnswer.text.contains("·"))
        XCTAssertFalse(declined.text.contains("·"))
        XCTAssertFalse(noAnswer.alert)
        XCTAssertFalse(declined.alert)
        XCTAssertTrue(NovaCallEndedViewController.closesAfterDelay(.noAnswer))
        XCTAssertTrue(NovaCallEndedViewController.closesAfterDelay(.declined))
        XCTAssertTrue(NovaCallEndedViewController.closesAfterDelay(.ended(duration: 12)))
        XCTAssertFalse(NovaCallEndedViewController.closesAfterDelay(.missed(at: Date())))
        // Der Fall existiert und ist nur von hier aus erreichbar. Kein Anrufgrund liefert ihn.
        _ = NovaCallEndedViewController.Kind.declined
    }

    func testAnrufBeendetBleibtZweieinhalbSekundenSichtbar() {
        let marks = NovaEndScreenSchedule.replay(closesAfterDelay: true, sheetClearsAt: 0.35, transition: 0)
        let shown = marks.first { $0.step == .shown }?.time ?? -1
        let finished = marks.first { $0.step == .dismissFinished }?.time ?? -1
        XCTAssertEqual(finished - shown, 2.5, accuracy: 0.001)
        XCTAssertLessThanOrEqual(finished, 3.2)
        XCTAssertEqual(marks.map(\.step), [.detected, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .shown, .timer, .close, .dismissFinished])
    }
}
