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

import UIKit
import WireDataModel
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

    func testEndbildschirmNutztNovaIconsMit22Punkt() {
        let bundle = Bundle(for: NovaCallEndedViewController.self)
        for name in ["nova-annehmen", "nova-nachricht", "nova-schliessen"] {
            XCTAssertNotNil(
                UIImage(named: name, in: bundle, compatibleWith: nil),
                name
            )
        }
        for glyph in [NovaCallGlyph.annehmen, .nachricht, .schliessen] {
            let image = glyph.image(pointSize: 22)
            XCTAssertEqual(image.size.width, 22, accuracy: 0.5)
            XCTAssertEqual(image.size.height, 22, accuracy: 0.5)
        }
    }

    func testKlingelndesEinsZuEinsVerdraengtKeinLaufendesGruppenblatt() {
        let group = UUID()
        let direct = UUID()
        let ringing = CallState.incoming(isVideo: false, shouldRing: true, degraded: false)
        XCTAssertTrue(NovaRingSheetRestore.forcesRingSheet(
            isOneOnOne: true,
            state: ringing,
            usesCallKit: false
        ))
        XCTAssertEqual(
            NovaRingAgainstForeignSheet.action(
                incomingWantsSheet: true,
                foreignSheetVisible: true,
                visibleConversationID: group,
                incomingConversationID: direct,
                visibleCallIsOngoing: true
            ),
            .keepAndUseBanner
        )
        XCTAssertTrue(NovaRingAgainstForeignSheet.callIsOngoing(.established))
        XCTAssertTrue(NovaRingAgainstForeignSheet.callIsOngoing(.establishedDataChannel))
        XCTAssertTrue(NovaRingAgainstForeignSheet.callIsOngoing(.answered(degraded: false)))
        XCTAssertTrue(NovaRingAgainstForeignSheet.callIsOngoing(.outgoing(isVideo: true, degraded: false)))
        XCTAssertFalse(NovaRingAgainstForeignSheet.callIsOngoing(ringing))
        XCTAssertFalse(NovaRingAgainstForeignSheet.callIsOngoing(.terminating(reason: .normal)))
        XCTAssertFalse(NovaRingAgainstForeignSheet.callIsOngoing(nil))

        XCTAssertEqual(
            NovaRingAgainstForeignSheet.action(
                incomingWantsSheet: true,
                foreignSheetVisible: false,
                visibleConversationID: nil,
                incomingConversationID: direct,
                visibleCallIsOngoing: false
            ),
            .present
        )
        XCTAssertEqual(
            NovaRingAgainstForeignSheet.action(
                incomingWantsSheet: true,
                foreignSheetVisible: true,
                visibleConversationID: direct,
                incomingConversationID: direct,
                visibleCallIsOngoing: false
            ),
            .present
        )
        XCTAssertEqual(
            NovaRingAgainstForeignSheet.action(
                incomingWantsSheet: true,
                foreignSheetVisible: true,
                visibleConversationID: group,
                incomingConversationID: direct,
                visibleCallIsOngoing: false
            ),
            .replace
        )
        XCTAssertEqual(
            NovaRingAgainstForeignSheet.action(
                incomingWantsSheet: false,
                foreignSheetVisible: true,
                visibleConversationID: group,
                incomingConversationID: direct,
                visibleCallIsOngoing: true
            ),
            .present
        )
        XCTAssertEqual(
            NovaRingAgainstForeignSheet.action(
                incomingWantsSheet: true,
                foreignSheetVisible: true,
                visibleConversationID: nil,
                incomingConversationID: direct,
                visibleCallIsOngoing: false
            ),
            .keepAndUseBanner
        )
    }

    func testEndbildschirmUeberbruecktMindestensEineKommaZweiSekunden() {
        let window = NovaEndScreenPresentation.missingPresenterWindow()
        XCTAssertGreaterThanOrEqual(window, 1.2)
        XCTAssertEqual(window, 1.2, accuracy: 0.001)
        let previous = NovaEndScreenPresentation.missingPresenterWindow(
            attemptLimit: 8,
            firstDelay: 0.1,
            laterDelay: 0.15
        )
        XCTAssertEqual(previous, 1.15, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(window, previous)
        XCTAssertEqual(NovaEndScreenSchedule.delay(beforeAttempt: 0), 0)
        XCTAssertEqual(NovaEndScreenSchedule.delay(beforeAttempt: 1), 0.05)
        XCTAssertEqual(
            NovaEndScreenPresentation.whenPresenterMissing(
                attempt: NovaEndScreenPresentation.presenterRetryLimit - 2
            ),
            .retry
        )
        XCTAssertEqual(
            NovaEndScreenPresentation.whenPresenterMissing(
                attempt: NovaEndScreenPresentation.presenterRetryLimit - 1
            ),
            .giveUpKeepEntry
        )
    }

    func testEndbildschirmTimerPausiertUndBehaeltDieRestzeit() {
        let started = NovaEndScreenSchedule.Hold.start(hold: NovaEndScreenSchedule.visibleHold)
        XCTAssertTrue(started.running)
        XCTAssertEqual(started.remaining, 2.5, accuracy: 0.001)
        let paused = started.pause(elapsed: 0.4)
        XCTAssertFalse(paused.running)
        XCTAssertEqual(paused.remaining, 2.1, accuracy: 0.001)
        // Die inaktive Lücke zählt nicht. Ein zweites Pausieren verkürzt die Restzeit nicht.
        let duringGap = paused.pause(elapsed: 10)
        XCTAssertEqual(duringGap.remaining, 2.1, accuracy: 0.001)
        XCTAssertFalse(duringGap.running)
        let resumed = paused.resume()
        XCTAssertTrue(resumed.running)
        XCTAssertEqual(resumed.remaining, 2.1, accuracy: 0.001)
        XCTAssertGreaterThan(resumed.remaining, 0)
        let spent = started.pause(elapsed: 3)
        XCTAssertEqual(spent.remaining, 0, accuracy: 0.001)
    }

    func testAnrufBeendetBleibtZweieinhalbSekundenSichtbar() {
        let marks = NovaEndScreenSchedule.replay(
            closesAfterDelay: true,
            sheetClearsAt: 0.35,
            transition: NovaEndScreenSchedule.animatedTransition
        )
        let shown = marks.first { $0.step == .shown }?.time ?? -1
        let timer = marks.first { $0.step == .timer }?.time ?? -1
        let finished = marks.first { $0.step == .dismissFinished }?.time ?? -1
        XCTAssertEqual(timer - shown, 2.5, accuracy: 0.001)
        XCTAssertEqual(finished, 3.55, accuracy: 0.001)
        XCTAssertLessThanOrEqual(finished, 3.6)
        XCTAssertTrue(NovaEndScreenSchedule.animatesTransition(closesAfterDelay: true))
        XCTAssertTrue(NovaEndScreenSchedule.animatesTransition(closesAfterDelay: false))
        XCTAssertEqual(marks.map(\.step), [.detected, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .presentBegin, .shown, .timer, .close, .dismissFinished])
    }

    /// Schreibt die Fotos nur mit NOVA_FOTO=1 und NOVA_FOTO_DIR. Sonst übersprungen.
    @MainActor
    func testFotosDerEndbildschirmeUndDesKlingelblatts() async throws {
        guard ProcessInfo.processInfo.environment["NOVA_FOTO"] == "1" else {
            throw XCTSkip("Nur mit NOVA_FOTO=1")
        }
        let ordnerPfad = try XCTUnwrap(ProcessInfo.processInfo.environment["NOVA_FOTO_DIR"])
        let ordner = URL(fileURLWithPath: ordnerPfad, isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let breite = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
        let token = breite <= 375 ? "se" : (breite >= 420 ? "promax" : "iphone17")
        let size = UIScreen.main.bounds.size
        let deutsch = Locale.current.language.languageCode?.identifier == "de"

        let selfUser = MockUserType.createSelfUser(name: "Du")
        let sarah = MockUserType.createUser(name: "Sarah Miller")
        let fixture = CallInfoTestFixture(otherUser: sarah, selfUser: selfUser, mockUsers: [sarah])
        let ring = CallInfoRootViewController(
            configuration: fixture.oneToOneIncomingAudioRinging,
            selfUser: selfUser,
            userSession: UserSessionMock()
        )
        try foto(ring, size: size, datei: ordner.appendingPathComponent("klingelblatt-\(token).png"))

        let group = DispatchGroup()
        let documents = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let stack = CoreDataStack(
            account: Account(userName: "", userIdentifier: UUID()),
            applicationContainer: documents,
            inMemoryStore: true,
            dispatchGroup: ZMSDispatchGroup(dispatchGroup: group, label: "NovaKlingelblattEnde"),
            localDomain: "wire.com",
            isFederationEnabled: false
        )
        try await stack.load()
        let me = ZMUser.selfUser(in: stack.viewContext)
        me.remoteIdentifier = UUID()
        me.name = "Du"
        let other = ZMUser.insertNewObject(in: stack.viewContext)
        other.remoteIdentifier = UUID()
        other.name = "Sarah Miller"
        let conversation = ZMConversation.createOtherUserConversation(moc: stack.viewContext, otherUser: other)
        stack.viewContext.saveOrRollback()
        SelfUser.provider = SelfProvider(providedSelfUser: me)
        defer { SelfUser.provider = nil }

        let faelle: [(NovaCallEndedViewController.Kind, String, String)] = [
            (.noAnswer, "keine-antwort", deutsch ? "Keine Antwort" : "No answer"),
            (.declined, "abgelehnt", deutsch ? "Anruf abgelehnt" : "Call declined"),
            (.ended(duration: 65), "beendet", deutsch ? "Anruf beendet" : "Call ended")
        ]
        for (kind, name, titel) in faelle {
            let screen = NovaCallEndedViewController(
                conversation: conversation,
                user: other,
                kind: kind,
                userSession: nil
            )
            try foto(screen, size: size, datei: ordner.appendingPathComponent("\(name)-\(token).png"))
            let texte = etiketten(in: screen.view)
            XCTAssertTrue(texte.contains { $0.contains(titel) }, texte.joined(separator: " | "))
        }
    }

    @MainActor
    private func foto(_ controller: UIViewController, size: CGSize, datei: URL) throws {
        controller.overrideUserInterfaceStyle = .dark
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: size))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.rootViewController = controller
        fenster.isHidden = false
        controller.view.frame = fenster.bounds
        fenster.makeKeyAndVisible()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        (controller as? NovaCallEndedViewController)?.novaCancelFollowUp()
        quallenAnhalten(controller.view)
        controller.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        let bild = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            fenster.layer.render(in: context.cgContext)
        }
        try XCTUnwrap(bild.pngData()).write(to: datei)
        print("NOVA-FOTO \(datei.path)")
        fenster.isHidden = true
        fenster.rootViewController = nil
    }

    @MainActor
    private func quallenAnhalten(_ view: UIView) {
        view.layer.speed = 0
        if String(describing: type(of: view)) == "NovaWebJelliesView" {
            view.isHidden = true
        }
        view.subviews.forEach(quallenAnhalten)
    }

    private func etiketten(in view: UIView) -> [String] {
        var texte = (view as? UILabel)?.text.map { [$0] } ?? []
        view.subviews.forEach { texte.append(contentsOf: etiketten(in: $0)) }
        return texte
    }
}
