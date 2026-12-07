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
import WireDesign
import XCTest
@testable import Wire

/// Chat mit fertiger Aufnahme-Leiste (Joe 18.11.). Testhülle, kein echtes Mikrofon.
final class NovaAufnahmeTrefferTests: XCTestCase {

    private var window: UIWindow?
    private var host: UIViewController?
    private var sut: AudioRecordViewController?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        host = nil
        sut = nil
        super.tearDown()
    }

    func testHinweisTippenSendetNurNachDerAufnahme() {
        XCTAssertEqual(NovaAufnahmeTreffer.aktionBeimHinweis(aufnahmeFertig: true), .senden)
        XCTAssertEqual(NovaAufnahmeTreffer.aktionBeimHinweis(aufnahmeFertig: false), .abbrechen)
    }

    func testHinweisTrifftNurDenTextUndHoechstens44Punkt() {
        let text = CGRect(x: 180, y: 20, width: 90, height: 16)
        let ziel = NovaAufnahmeTreffer.hinweisZiel(text)
        XCTAssertEqual(ziel.height, 44)
        XCTAssertEqual(ziel.width, 90)
        XCTAssertEqual(ziel.midX, text.midX)
        XCTAssertEqual(ziel.midY, text.midY)
        XCTAssertTrue(NovaAufnahmeTreffer.hinweisTreffer(rahmen: text, punkt: CGPoint(x: 200, y: 28)))
        XCTAssertTrue(NovaAufnahmeTreffer.hinweisTreffer(rahmen: text, punkt: CGPoint(x: 200, y: text.midY - 21)))
        XCTAssertFalse(NovaAufnahmeTreffer.hinweisTreffer(rahmen: text, punkt: CGPoint(x: 200, y: text.midY - 23)))
        XCTAssertFalse(NovaAufnahmeTreffer.hinweisTreffer(rahmen: text, punkt: CGPoint(x: 170, y: 28)))

        let gross = CGRect(x: 0, y: 0, width: 300, height: 80)
        XCTAssertEqual(NovaAufnahmeTreffer.hinweisZiel(gross), gross)
        XCTAssertFalse(NovaAufnahmeTreffer.hinweisTreffer(rahmen: .zero, punkt: .zero))
    }

    func testSendenAbspielenUndAbbrechenTreffenMindestens44Punkt() {
        let (fenster, aufnahme) = chatMitFertigerAufnahme()
        fenster.layoutIfNeeded()

        let inhalt = fenster.hitTest(CGPoint(x: 40, y: 80), with: nil)
        XCTAssertFalse(istInTaste(inhalt, von: aufnahme), "Der Chat über der Leiste bleibt bedienbar")

        for taste in [aufnahme.buttonOverlay.sendButton, aufnahme.buttonOverlay.playButton, aufnahme.cancelButton] {
            pruefe(taste, in: fenster)
        }
    }

    func testFotoDerAufnahmeleisteImChat() throws {
        guard let name = ProcessInfo.processInfo.environment["NOVA_SPRACH_FOTO"], !name.isEmpty else {
            throw XCTSkip("NOVA_SPRACH_FOTO fehlt")
        }
        let ordner = ProcessInfo.processInfo.environment["NOVA_SPRACH_ORDNER"]
            ?? "/Volumes/NovaSSD/app-arbeit/ios/wt/ios-fix-review/.grok-auftrag/fotos-sprachnachricht"
        let (fenster, _) = chatMitFertigerAufnahme()
        fenster.layoutIfNeeded()

        let format = UIGraphicsImageRendererFormat()
        format.scale = fenster.screen.scale
        // drawHierarchy liefert im Test-Host leere Bilder – die Ebenen direkt zeichnen.
        let bild = UIGraphicsImageRenderer(bounds: fenster.bounds, format: format).image { context in
            fenster.layer.render(in: context.cgContext)
        }
        let daten = try XCTUnwrap(bild.pngData())
        try FileManager.default.createDirectory(atPath: ordner, withIntermediateDirectories: true)
        let ziel = (ordner as NSString).appendingPathComponent("\(name).png")
        try daten.write(to: URL(fileURLWithPath: ziel))
        XCTAssertGreaterThan(daten.count, 1000)
    }

    private func chatMitFertigerAufnahme() -> (UIWindow, AudioRecordViewController) {
        let groesse = UIScreen.main.bounds.size
        let host = UIViewController()
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: groesse))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.rootViewController = host
        fenster.makeKeyAndVisible()
        host.view.backgroundColor = SemanticColors.View.backgroundConversationView

        let chat = UIView()
        chat.translatesAutoresizingMaskIntoConstraints = false
        chat.backgroundColor = .clear
        host.view.addSubview(chat)
        blasen(in: chat)

        let leiste = UIView()
        leiste.translatesAutoresizingMaskIntoConstraints = false
        leiste.backgroundColor = SemanticColors.View.backgroundDefault
        host.view.addSubview(leiste)

        let recorder = MockAudioRecorder()
        recorder.state = .stopped
        let aufnahme = AudioRecordViewController(audioRecorder: recorder, userSession: UserSessionMock())
        host.addChild(aufnahme)
        leiste.addSubview(aufnahme.view)
        aufnahme.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            chat.topAnchor.constraint(equalTo: host.view.topAnchor),
            chat.leadingAnchor.constraint(equalTo: host.view.leadingAnchor),
            chat.trailingAnchor.constraint(equalTo: host.view.trailingAnchor),
            chat.bottomAnchor.constraint(equalTo: leiste.topAnchor),

            leiste.leadingAnchor.constraint(equalTo: host.view.leadingAnchor),
            leiste.trailingAnchor.constraint(equalTo: host.view.trailingAnchor),
            leiste.bottomAnchor.constraint(equalTo: host.view.bottomAnchor),
            leiste.heightAnchor.constraint(equalToConstant: NovaComposer.dockHeight + 8),

            aufnahme.view.leadingAnchor.constraint(equalTo: leiste.leadingAnchor),
            aufnahme.view.trailingAnchor.constraint(equalTo: leiste.trailingAnchor),
            aufnahme.view.topAnchor.constraint(equalTo: leiste.topAnchor),
            aufnahme.view.bottomAnchor.constraint(equalTo: leiste.bottomAnchor)
        ])
        aufnahme.didMove(toParent: host)
        aufnahme.recordingState = .finishedRecording
        aufnahme.setOverlayState(.default, animated: false)
        aufnahme.updateTimeLabel(15)
        host.view.layoutIfNeeded()

        // Mikro der Nova-Leiste liegt absichtlich über dem X, wie eine überlappende Taste.
        let mikro = UIButton(type: .custom)
        mikro.backgroundColor = UIColor(white: 0.2, alpha: 0.01)
        mikro.frame = CGRect(x: groesse.width - 56, y: groesse.height - 56, width: 56, height: 56)
        host.view.addSubview(mikro)

        self.window = fenster
        self.host = host
        self.sut = aufnahme
        return (fenster, aufnahme)
    }

    private func blasen(in chat: UIView) {
        let farbe = SemanticColors.View.backgroundCollectionCell
        let rahmen = [
            CGRect(x: 16, y: 120, width: 220, height: 56),
            CGRect(x: 140, y: 190, width: 200, height: 56),
            CGRect(x: 16, y: 260, width: 180, height: 56)
        ]
        for rect in rahmen {
            let blase = UIView(frame: rect)
            blase.backgroundColor = farbe
            blase.layer.cornerRadius = 16
            chat.addSubview(blase)
        }
    }

    private func pruefe(
        _ taste: UIView,
        in fenster: UIWindow,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let rahmen = taste.convert(taste.bounds, to: fenster)
        XCTAssertGreaterThanOrEqual(rahmen.width, NovaAufnahmeTreffer.mindestseite, file: file, line: line)
        XCTAssertGreaterThanOrEqual(rahmen.height, NovaAufnahmeTreffer.mindestseite, file: file, line: line)
        let sichtbar = rahmen.intersection(fenster.bounds).insetBy(dx: 1, dy: 1)
        XCTAssertGreaterThanOrEqual(sichtbar.width, NovaAufnahmeTreffer.mindestseite - 2, file: file, line: line)
        XCTAssertGreaterThanOrEqual(sichtbar.height, NovaAufnahmeTreffer.mindestseite - 2, file: file, line: line)

        let punkte = [
            CGPoint(x: sichtbar.midX, y: sichtbar.midY),
            CGPoint(x: sichtbar.minX + 2, y: sichtbar.minY + 2),
            CGPoint(x: sichtbar.maxX - 2, y: sichtbar.minY + 2),
            CGPoint(x: sichtbar.minX + 2, y: sichtbar.maxY - 2),
            CGPoint(x: sichtbar.maxX - 2, y: sichtbar.maxY - 2)
        ]
        for punkt in punkte {
            let treffer = fenster.hitTest(punkt, with: nil)
            XCTAssertTrue(ist(treffer, taste: taste), "\(punkt) traf \(String(describing: treffer))", file: file, line: line)
        }
    }

    private func ist(_ treffer: UIView?, taste: UIView) -> Bool {
        var sicht = treffer
        while let aktuelle = sicht {
            if aktuelle === taste { return true }
            sicht = aktuelle.superview
        }
        return false
    }

    private func istInTaste(_ treffer: UIView?, von aufnahme: AudioRecordViewController) -> Bool {
        ist(treffer, taste: aufnahme.buttonOverlay.sendButton)
            || ist(treffer, taste: aufnahme.buttonOverlay.playButton)
            || ist(treffer, taste: aufnahme.cancelButton)
    }
}
