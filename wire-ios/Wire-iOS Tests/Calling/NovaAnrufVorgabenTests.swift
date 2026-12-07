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
import WireSyncEngine
import WireTestingPackage
import XCTest
@testable import Wire

/// Design D (Joe 03.12.): Kreismitte, Abstand zur Karte, Knopfgrößen, Glas.
/// NOVA_SNAPSHOT_RECORD=1 schreibt die Referenzen des laufenden Geräts neu (Joe 06.12.).
final class NovaAnrufVorgabenTests: XCTestCase {

    private struct Geraet {
        let token: String
        let size: CGSize
        let regular: Bool
    }

    /// SE (Höhe 667), iPhone 17 (Breite 402), Pro Max, iPad hochkant.
    private let geraete = [
        Geraet(token: "se", size: CGSize(width: 375, height: 667), regular: false),
        Geraet(token: "iphone17", size: CGSize(width: 402, height: 874), regular: false),
        Geraet(token: "promax", size: CGSize(width: 440, height: 956), regular: false),
        Geraet(token: "ipad", size: CGSize(width: 834, height: 1194), regular: true)
    ]

    private struct Zustand {
        let name: String
        let input: CallInfoViewControllerInput
        let kameraAn: Bool
    }

    override func setUp() {
        super.setUp()
        UIView.setAnimationsEnabled(false)
    }

    override func tearDown() {
        UIView.setAnimationsEnabled(true)
        super.tearDown()
    }

    @MainActor
    func testGeometrieAufAllenGroessen() throws {
        let zustaende = try zustaende()
        for geraet in geraete {
            for zustand in zustaende {
                let fenster = try aufbauen(zustand, geraet: geraet)
                pruefeGeometrie(fenster, name: "\(zustand.name)-\(geraet.token)", kameraAn: zustand.kameraAn)
                fenster.isHidden = true
                fenster.rootViewController = nil
            }
        }
    }

    /// Eine Referenz je Zustand und Gerät. Der Name enthält se, iphone17, promax oder ipad.
    @MainActor
    func testSchnappschussDesGastgebers() throws {
        let host = gastgeber()
        let helfer = SnapshotHelper()
        for zustand in try zustaende() {
            let fenster = try aufbauen(zustand, geraet: host)
            let aufnahme = ProcessInfo.processInfo.environment["NOVA_SNAPSHOT_RECORD"] == "1"
            helfer.verify(
                matching: fenster,
                named: "\(zustand.name)-\(host.token)",
                record: aufnahme
            )
            fenster.isHidden = true
            fenster.rootViewController = nil
        }
        guard host.token == "ipad" else { return }
        let schmal = Geraet(token: "ipad-schmal", size: CGSize(width: 375, height: 1194), regular: false)
        let aufnahme = ProcessInfo.processInfo.environment["NOVA_SNAPSHOT_RECORD"] == "1"
        for zustand in try zustaende() {
            let fenster = try aufbauen(zustand, geraet: schmal)
            helfer.verify(
                matching: fenster,
                named: "\(zustand.name)-ipad-schmal",
                record: aufnahme
            )
            fenster.isHidden = true
            fenster.rootViewController = nil
        }
    }

    /// Neue Referenzen nur für die Leiste, die sich ändert: laufendes 1:1-Video und Gruppe.
    /// Klingeln, ausgehend und Audio bleiben bei `testSchnappschussDesGastgebers`.
    @MainActor
    func testSchnappschussVideoUndGruppenleiste() throws {
        let host = gastgeber()
        let helfer = SnapshotHelper()
        let aufnahme = ProcessInfo.processInfo.environment["NOVA_SNAPSHOT_RECORD"] == "1"
        let selfUser = MockUserType.createSelfUser(name: "Du")
        let sarah = MockUserType.createUser(name: "Sarah Miller")
        let fixture = CallInfoTestFixture(otherUser: sarah, selfUser: selfUser, mockUsers: SwiftMockLoader.mockUsers())

        var kamerasAus = try XCTUnwrap(fixture.oneToOneVideoEstablished as? MockCallInfoViewControllerInput)
        kamerasAus.mediaState = .notSendingVideo(speakerState: .deselectedCanBeToggled)
        kamerasAus.isVideoCall = true
        kamerasAus.isOneOnOneConversation = true
        var stumm = try XCTUnwrap(fixture.oneToOneVideoEstablished as? MockCallInfoViewControllerInput)
        stumm.isMuted = true
        var lautsprecher = try XCTUnwrap(fixture.oneToOneVideoEstablished as? MockCallInfoViewControllerInput)
        lautsprecher.mediaState = .sendingVideo(speakerState: .selectedCanBeToggled)

        let overlay: [(String, CallInfoViewControllerInput)] = [
            ("video-leiste-an", fixture.oneToOneVideoEstablished),
            ("video-leiste-kameras-aus", kamerasAus),
            ("video-leiste-stumm", stumm),
            ("video-leiste-lautsprecher", lautsprecher)
        ]
        for (name, input) in overlay {
            // Nur die Leiste, über der Video-Ersatzfarbe. Der volle Anrufbildschirm zieht die
            // Quallen-Webansicht und ist hier schon durch die Klingel-Schnappschüsse abgedeckt.
            let fenster = leistenFenster(eingabe: input, geraet: host)
            try vergleicheNeueLeiste(fenster, name: "\(name)-\(host.token)", helfer: helfer, aufnahme: aufnahme)
            fenster.isHidden = true
            fenster.rootViewController = nil
        }

        let dreier = CallParticipantsListHelper.participants(
            count: 3,
            videoState: .started,
            microphoneState: .unmuted,
            mockUsers: SwiftMockLoader.mockUsers()
        )
        var gruppeAus = try XCTUnwrap(fixture.oneToOneVideoEstablished as? MockCallInfoViewControllerInput)
        gruppeAus.isOneOnOneConversation = false
        gruppeAus.isVideoCall = true
        gruppeAus.mediaState = .notSendingVideo(speakerState: .deselectedCanBeToggled)
        gruppeAus.title = "Gruppe"
        var gruppeAn = gruppeAus
        gruppeAn.mediaState = .sendingVideo(speakerState: .deselectedCanBeToggled)
        let blaetter: [(String, MockCallInfoViewControllerInput, Bool)] = [
            ("gruppe-leiste-zu", gruppeAus, false),
            ("gruppe-leiste-auf", gruppeAus, true),
            ("gruppe-leiste-kamera", gruppeAn, false)
        ]
        for (name, eingabe, offen) in blaetter {
            let fenster = blattFenster(
                breite: host.size,
                eingabe: eingabe,
                teilnehmer: dreier,
                selfUser: selfUser,
                aufgeklappt: offen
            )
            try vergleicheNeueLeiste(fenster, name: "\(name)-\(host.token)", helfer: helfer, aufnahme: aufnahme)
            fenster.isHidden = true
            fenster.rootViewController = nil
        }
    }

    /// Fehlt die neue Referenz, überspringen. Liegt sie vor, vergleichen.
    /// `record: false` wäre der Aufnahme-Modus `.missing` und schreibt fehlende Dateien. Das bleibt aus.
    private func vergleicheNeueLeiste(
        _ fenster: UIView,
        name: String,
        helfer: SnapshotHelper,
        aufnahme: Bool,
        testName: String = #function
    ) throws {
        if !aufnahme {
            let funktion = testName
                .replacingOccurrences(of: "\\W+", with: "-", options: .regularExpression)
                .replacingOccurrences(of: "^-|-$", with: "", options: .regularExpression)
            let dateiname = "\(funktion).\(name).png"
            let wurzel = ProcessInfo.processInfo.environment["SNAPSHOT_REFERENCE_DIR"] ?? ""
            let datei = URL(fileURLWithPath: wurzel, isDirectory: true)
                .appendingPathComponent("NovaAnrufVorgabenTests")
                .appendingPathComponent(dateiname)
            if wurzel.isEmpty || !FileManager.default.fileExists(atPath: datei.path) {
                throw XCTSkip("Referenz wartet auf Joes Freigabe (Regel 8)")
            }
        }
        helfer.verify(
            matching: fenster,
            named: name,
            record: aufnahme ? true : nil,
            testName: testName
        )
    }

    /// Laufendes 1:1-Video mit Kamera, über den Design-D-Bildschirm: Video-Reihenfolge.
    @MainActor
    func testReihenfolgeLaufendesEinsZuEinsVideo() throws {
        let selfUser = MockUserType.createSelfUser(name: "Du")
        let sarah = MockUserType.createUser(name: "Sarah Miller")
        let fixture = CallInfoTestFixture(otherUser: sarah, selfUser: selfUser, mockUsers: SwiftMockLoader.mockUsers())
        let zustand = Zustand(name: "laufend-video", input: fixture.oneToOneVideoEstablished, kameraAn: true)
        let fenster = try aufbauen(zustand, geraet: gastgeber())
        defer {
            fenster.isHidden = true
            fenster.rootViewController = nil
        }
        guard let controller = fenster.rootViewController,
              let info = kind(CallInfoViewController.self, in: controller),
              let leiste = erstes(CallActionsView.self, in: info.view) else {
            XCTFail("Knopfleiste fehlt")
            return
        }
        pruefeKnopfstellen(leiste, name: "laufend-video", erwartet: videoReihe)
    }

    /// Beide Leisten, dieselbe Eingabe.
    /// `.establishedDataChannel` ist verbunden im Rohzustand, die Oberfläche zeigt „verbindet“.
    /// Eine Gruppe mit zwei Teilnehmern hat `allowPresentationModeUpdates == false` und bleibt Gruppe.
    @MainActor
    func testVideoReihenfolgeInBeidenLeisten() {
        XCTAssertTrue(CallState.establishedDataChannel.isConnected)
        XCTAssertTrue(CallState.established.isConnected)

        let verbindet = videoEingabe(
            roh: .establishedDataChannel,
            oberflaeche: .connecting,
            einsZuEins: true
        )
        let verbunden = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: true
        )
        // Produktion: `allowPresentationModeUpdates` ist `participants.count > 2`. Zwei Teilnehmer → falsch.
        let gruppeZwei = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: false,
            praesentation: false
        )

        let faelle: [(String, CallActionsViewInputType, [String])] = [
            ("verbindet", verbindet, grundreihe),
            ("verbunden", verbunden, videoReihe),
            ("gruppe-zwei", gruppeZwei, grundreihe)
        ]
        for fall in faelle {
            pruefeLeiste(CallActionsView(), name: "overlay-\(fall.0)", eingabe: fall.1, erwartet: fall.2)
            pruefeLeiste(CallingActionsView(), name: "blatt-\(fall.0)", eingabe: fall.1, erwartet: fall.2)
        }
    }

    /// Laufendes 1:1-Video: dieselbe Leiste, Kamera an → aus → an.
    /// Aus und gesperrt: fünf Knöpfe, Wechseln deaktiviert. Audio, Verbindet und Gruppe wie bisher.
    @MainActor
    func testWechselnBleibtSichtbarWennKameraAus() {
        let an = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: true
        )
        let aus = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: true,
            sendetVideo: false
        )
        let gesperrt = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: true,
            sendetVideo: false,
            darfVideo: false
        )
        let audio = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: true,
            sendetVideo: false,
            istVideo: false
        )
        let gruppeAus = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: false,
            praesentation: false,
            sendetVideo: false
        )
        let verbindetAus = videoEingabe(
            roh: .establishedDataChannel,
            oberflaeche: .connecting,
            einsZuEins: true,
            sendetVideo: false
        )
        let verbindetAn = videoEingabe(
            roh: .establishedDataChannel,
            oberflaeche: .connecting,
            einsZuEins: true
        )
        let leisten: [(String, UIView)] = [
            ("overlay", CallActionsView()),
            ("blatt", CallingActionsView())
        ]
        for (name, leiste) in leisten {
            let fenster = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 240))
            fenster.overrideUserInterfaceStyle = .dark
            fenster.isHidden = false
            fenster.addSubview(leiste)
            leiste.frame = fenster.bounds
            defer {
                fenster.isHidden = true
                leiste.removeFromSuperview()
            }

            aktualisiere(leiste, mit: an)
            pruefeKnopfstellen(leiste, name: "\(name)-an", erwartet: videoReihe)
            XCTAssertTrue(wechselknopf(in: leiste)?.isEnabled == true, "\(name): Wechseln bei Kamera an")
            let plaetze = sichtbareStellen(leiste)

            aktualisiere(leiste, mit: aus)
            pruefeDeaktiviertesWechseln(leiste, name: "\(name)-aus", kameraBedienbar: true)
            let ausStellen = sichtbareStellen(leiste)
            XCTAssertEqual(ausStellen.map(\.kennung), plaetze.map(\.kennung), "\(name): Reihenfolge bleibt")
            if ausStellen.count == plaetze.count {
                for index in plaetze.indices {
                    XCTAssertEqual(
                        ausStellen[index].minX,
                        plaetze[index].minX,
                        accuracy: 1,
                        "\(name): Platz \(plaetze[index].kennung)"
                    )
                }
            }

            aktualisiere(leiste, mit: an)
            pruefeKnopfstellen(leiste, name: "\(name)-wieder-an", erwartet: videoReihe)
            XCTAssertTrue(wechselknopf(in: leiste)?.isEnabled == true, "\(name): Wechseln wieder bedienbar")
            let wieder = sichtbareStellen(leiste)
            if wieder.count == plaetze.count {
                for index in plaetze.indices {
                    XCTAssertEqual(
                        wieder[index].minX,
                        plaetze[index].minX,
                        accuracy: 1,
                        "\(name): Platz nach Wiedereinschalten \(plaetze[index].kennung)"
                    )
                }
            }

            aktualisiere(leiste, mit: gesperrt)
            pruefeDeaktiviertesWechseln(leiste, name: "\(name)-gesperrt", kameraBedienbar: false)

            aktualisiere(leiste, mit: audio)
            pruefeKnopfstellen(leiste, name: "\(name)-audio", erwartet: grundreiheOhneWechseln)
            aktualisiere(leiste, mit: gruppeAus)
            pruefeKnopfstellen(leiste, name: "\(name)-gruppe", erwartet: grundreiheOhneWechseln)
            aktualisiere(leiste, mit: verbindetAus)
            pruefeKnopfstellen(leiste, name: "\(name)-verbindet-aus", erwartet: grundreiheOhneWechseln)
            aktualisiere(leiste, mit: verbindetAn)
            pruefeKnopfstellen(leiste, name: "\(name)-verbindet-an", erwartet: grundreihe)
            XCTAssertTrue(wechselknopf(in: leiste)?.isEnabled == true, "\(name): Wechseln beim verbindenden Video")
        }
    }

    /// Verbundenes 1:1-Video, beide Kameras aus: fünf Knöpfe, Wechseln grau, Plätze bleiben.
    /// Kamera wieder an: Wechseln bedienbar. Reiner Audioanruf: vier Knöpfe.
    /// Ein neuer Anruf liest den Merker der vorigen Instanz nicht. `isVideoCall` bleibt aus,
    /// solange niemand sendet (Hauptansicht unverändert).
    @MainActor
    func testEinsZuEinsVideoBehaeltFuenfKnoepfeWennBeideKamerasAus() {
        NovaOneToOneVideoButtonMemory.shared.reset()
        defer { NovaOneToOneVideoButtonMemory.shared.reset() }

        let gespraech = UUID()
        let ersteInstanz = Date(timeIntervalSince1970: 1_700_000_000)
        let zweiteInstanz = Date(timeIntervalSince1970: 1_700_000_100)
        let dritteInstanz = Date(timeIntervalSince1970: 1_700_000_200)

        let videoAus = NovaOneToOneVideoFacts(
            conversationID: gespraech,
            instanceStartedAt: ersteInstanz,
            isOneOnOne: true,
            isEstablished: true,
            startedAsVideo: true,
            cameraSending: false
        )
        XCTAssertTrue(NovaOneToOneVideoButtonMemory.shared.keepsRow(videoAus))
        let konfigAus = konfiguration(fuer: videoAus, kamera: .stopped)
        XCTAssertFalse(konfigAus.internalIsVideo, "Hauptansicht bleibt ohne sendende Kamera kein Video")
        XCTAssertTrue(konfigAus.behaeltReihe)

        let leisten: [(String, UIView)] = [
            ("overlay", CallActionsView()),
            ("blatt", CallingActionsView())
        ]
        for (name, leiste) in leisten {
            let fenster = leisteInFenster(leiste, breite: 402)
            defer {
                fenster.isHidden = true
                leiste.removeFromSuperview()
            }

            // Vorher: dieselbe Eingabe, die `isVideoCall == false` vor dem Merker gezeichnet hat.
            aktualisiere(leiste, mit: eingabeWieKonfiguration(konfigAus, behaeltReihe: false))
            schreibeLeistenFoto(leiste, name: "vorher-\(name)")

            aktualisiere(leiste, mit: eingabeWieKonfiguration(konfigAus))
            pruefeDeaktiviertesWechseln(leiste, name: "\(name)-beide-aus", kameraBedienbar: true)
            let plaetze = sichtbareStellen(leiste)
            schreibeLeistenFoto(leiste, name: "nachher-\(name)")

            let videoAn = NovaOneToOneVideoFacts(
                conversationID: gespraech,
                instanceStartedAt: ersteInstanz,
                isOneOnOne: true,
                isEstablished: true,
                startedAsVideo: true,
                cameraSending: true
            )
            XCTAssertTrue(NovaOneToOneVideoButtonMemory.shared.keepsRow(videoAn))
            let konfigAn = konfiguration(fuer: videoAn, kamera: .started)
            XCTAssertTrue(konfigAn.internalIsVideo)
            aktualisiere(leiste, mit: eingabeWieKonfiguration(konfigAn))
            pruefeKnopfstellen(leiste, name: "\(name)-kamera-an", erwartet: videoReihe)
            XCTAssertTrue(wechselknopf(in: leiste)?.isEnabled == true, "\(name): Wechseln bei eigener Kamera")
            let wieder = sichtbareStellen(leiste)
            if wieder.count == plaetze.count {
                for index in plaetze.indices {
                    XCTAssertEqual(
                        wieder[index].minX,
                        plaetze[index].minX,
                        accuracy: 1,
                        "\(name): Platz \(plaetze[index].kennung)"
                    )
                }
            }
            aktualisiere(leiste, mit: eingabeWieKonfiguration(konfigAus))
            pruefeDeaktiviertesWechseln(leiste, name: "\(name)-wieder-aus", kameraBedienbar: true)
            let erneut = sichtbareStellen(leiste)
            if erneut.count == plaetze.count {
                for index in plaetze.indices {
                    XCTAssertEqual(
                        erneut[index].minX,
                        plaetze[index].minX,
                        accuracy: 1,
                        "\(name): Platz nach Ausschalten \(plaetze[index].kennung)"
                    )
                }
            }
        }

        schreibeBildschirmFotos(aus: konfigAus)

        let audio = NovaOneToOneVideoFacts(
            conversationID: gespraech,
            instanceStartedAt: zweiteInstanz,
            isOneOnOne: true,
            isEstablished: true,
            startedAsVideo: false,
            cameraSending: false
        )
        XCTAssertFalse(
            NovaOneToOneVideoButtonMemory.shared.keepsRow(audio),
            "neuer Anruf startet ohne den Merker des Videoanrufs"
        )
        let konfigAudio = konfiguration(fuer: audio, kamera: .stopped)
        XCTAssertFalse(konfigAudio.behaeltReihe)
        XCTAssertFalse(konfigAudio.internalIsVideo)
        for (name, leiste) in leisten {
            let fenster = leisteInFenster(leiste, breite: 390)
            defer {
                fenster.isHidden = true
                leiste.removeFromSuperview()
            }
            aktualisiere(leiste, mit: eingabeWieKonfiguration(konfigAudio))
            pruefeKnopfstellen(leiste, name: "\(name)-audio", erwartet: grundreiheOhneWechseln)
        }

        var audioMitKamera = audio
        audioMitKamera.cameraSending = true
        XCTAssertTrue(NovaOneToOneVideoButtonMemory.shared.keepsRow(audioMitKamera))
        audioMitKamera.cameraSending = false
        XCTAssertTrue(
            NovaOneToOneVideoButtonMemory.shared.keepsRow(audioMitKamera),
            "Video in diesem Anruf bleibt gemerkt, auch wenn beide Kameras wieder aus sind"
        )
        let spaeter = NovaOneToOneVideoFacts(
            conversationID: gespraech,
            instanceStartedAt: dritteInstanz,
            isOneOnOne: true,
            isEstablished: true,
            startedAsVideo: false,
            cameraSending: false
        )
        XCTAssertFalse(NovaOneToOneVideoButtonMemory.shared.keepsRow(spaeter))

        let gruppe = NovaOneToOneVideoFacts(
            conversationID: UUID(),
            instanceStartedAt: ersteInstanz,
            isOneOnOne: false,
            isEstablished: true,
            startedAsVideo: true,
            cameraSending: false
        )
        XCTAssertFalse(NovaOneToOneVideoButtonMemory.shared.keepsRow(gruppe))

        let roh = MockVoiceChannel(conversation: nil)
        roh.mockCallState = .established
        roh.mockIsVideoCall = true
        roh.mockVideoState = .stopped
        let rohFakten = roh.novaOneToOneVideoFacts()
        XCTAssertTrue(rohFakten.startedAsVideo)
        XCTAssertTrue(rohFakten.isEstablished)
        XCTAssertFalse(rohFakten.cameraSending)
        XCTAssertFalse(rohFakten.isOneOnOne)
        XCTAssertNil(rohFakten.instanceStartedAt)
        XCTAssertFalse(NovaOneToOneVideoButtonMemory.shared.keepsRow(rohFakten))
    }

    /// Fünf Knöpfe in der Glas-Karte bei 390 pt.
    /// Karte 358 pt (Rand 16), innen 326 pt. Fünf Kreise passen nicht bei 64/18, also Abstand 4 und Breite 62.
    /// Reihenfolge: Kennung, minX, minY, Breite, Höhe, Symbolbreite.
    private let lageBei390: [(String, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
        ("CallMuteButton", 32, 27, 62, 85, 62),
        ("CallVideoButton", 98, 27, 62, 85, 62),
        ("CallFlipCameraButton", 164, 27, 62, 85, 62),
        ("CallSpeakerButton", 230, 27, 62, 85, 62),
        ("EndCallButton", 296, 27, 62, 85, 62)
    ]

    /// Schmale Leiste in der Karte: zuerst Abstand bis 4 pt, dann Breite bis 48 pt.
    /// Innenbreite 256 bzw. 276. Fünf Kreise: (256 − 16) / 5 = 48; (276 − 16) / 5 = 52.
    @MainActor
    func testUnteresBlattPasstBei320() {
        let blatt = legeBlatt(breite: 320, eingabe: laufendesVideo())
        defer { raeumeBlatt(blatt) }
        pruefeInnenrand(blatt.leiste, breite: 320, reihe: videoReihe, symbolBreite: 48)
        XCTAssertTrue(alle(UIVisualEffectView.self, in: blatt.leiste).contains(where: istGlaskarte))

        setzeBreite(blatt, breite: 340)
        pruefeInnenrand(blatt.leiste, breite: 340, reihe: videoReihe, symbolBreite: 52)
    }

    /// Unter 320 pt nutzbarer Breite: fünf Knöpfe bleiben in der Karte.
    /// Zuerst Innenrand 8 pt, dann Kreis unter 48 pt, mindestens 40 pt. 320 pt bleibt 48/16.
    @MainActor
    func testUnteresBlattPasstBei280300Und320() {
        let blatt = legeBlatt(breite: 320, eingabe: laufendesVideo())
        defer { raeumeBlatt(blatt) }
        pruefeSchmaleReihe(blatt.leiste, symbol: 48, innen: 16)
        setzeBreite(blatt, breite: 300)
        pruefeSchmaleReihe(blatt.leiste, symbol: 47, innen: 8)
        setzeBreite(blatt, breite: 280)
        pruefeSchmaleReihe(blatt.leiste, symbol: 43, innen: 8)
    }

    /// Glas-Karte bei „Transparenz reduzieren“: deckend, Eckenradius 28. Nur mit der Einstellung an.
    @MainActor
    func testFotoTransparenzReduzieren() throws {
        guard ProcessInfo.processInfo.environment["NOVA_FOTO_TRANSPARENZ"] == "1" else {
            throw XCTSkip("Nur mit NOVA_FOTO_TRANSPARENZ=1")
        }
        XCTAssertTrue(UIAccessibility.isReduceTransparencyEnabled, "Transparenz reduzieren ist aus")
        let ordnerPfad = try XCTUnwrap(ProcessInfo.processInfo.environment["NOVA_FOTO_DIR"])
        let ordner = URL(fileURLWithPath: ordnerPfad, isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)

        let blatt = legeBlatt(breite: 390, eingabe: laufendesVideo())
        defer { raeumeBlatt(blatt) }
        guard let karte = blatt.leiste.subviews.first(where: { $0 is NovaGlassCardView }) else {
            XCTFail("Glas-Karte fehlt")
            return
        }
        XCTAssertEqual(karte.layer.cornerRadius, NovaGlassCardView.radius, accuracy: 0.5)
        XCTAssertEqual(karte.backgroundColor, NovaGlassCardView.opaqueBackground)
        try schreibeAnsicht(blatt.leiste, nach: ordner.appendingPathComponent("transparenz-reduzieren-blatt.png"))

        let audio = leistenFenster(eingabe: laufendesVideo(sendetVideo: false), geraet: gastgeber())
        defer {
            audio.isHidden = true
            audio.rootViewController = nil
        }
        guard let audioKarte = ersteGlasKarte(in: audio) else {
            XCTFail("Audio-Karte fehlt")
            return
        }
        XCTAssertEqual(audioKarte.layer.cornerRadius, NovaGlassCardView.radius, accuracy: 0.5)
        XCTAssertEqual(audioKarte.backgroundColor, NovaGlassCardView.opaqueBackground)
        audioKarte.layoutIfNeeded()
        try schreibeEbene(audioKarte, nach: ordner.appendingPathComponent("transparenz-reduzieren-audio.png"))
    }

    /// Gruppe, dieselbe Leiste: Kamera an (fünf Knöpfe, verkleinert), aus (vier Knöpfe, wieder 64 pt), an.
    /// Der Breiten-Cache darf die zweite Prüfung nicht überspringen.
    @MainActor
    func testUnteresBlattPrueftGruppeNachKameraNeu() {
        let an = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: false,
            sendetVideo: true
        )
        let aus = videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: false,
            sendetVideo: false
        )
        let blatt = legeBlatt(breite: 320, eingabe: an)
        defer { raeumeBlatt(blatt) }
        pruefeInnenrand(blatt.leiste, breite: 320, reihe: grundreihe, symbolBreite: 48)
        aktualisiere(blatt.leiste, mit: aus)
        pruefeInnenrand(blatt.leiste, breite: 320, reihe: grundreiheOhneWechseln, symbolBreite: 61)
        aktualisiere(blatt.leiste, mit: an)
        pruefeInnenrand(blatt.leiste, breite: 320, reihe: grundreihe, symbolBreite: 48)
    }

    /// Bildschirmfreigabe ist kein Kamera-Senden. Ein programmatisches `.flipCamera` bleibt ohne Wirkung,
    /// auch wenn die zuletzt gezeichnete Konfiguration noch „sendet“ sagt. Gestartet und pausiert wechseln.
    /// Der Bildschirm legt beim Aufbau einen eigenen Strom an. Dafür braucht `ZMUser.selfUser()` einen Client,
    /// sonst bricht das Raster ab. Der bisherige Schein-Nutzer wird danach wieder eingesetzt.
    @MainActor
    func testBildschirmfreigabeWechseltKameraNicht() {
        let vorher = MockUser.mockSelf()
        let klient = MockUserClient()
        klient.remoteIdentifier = UUID().transportString()
        let selbst = MockUser.createSelfUser(name: "Du", inTeam: nil)
        selbst.clients = Set([klient])
        selbst.isSelfUser = true
        MockUser.setMockSelf(selbst)
        defer { MockUser.setMockSelf(vorher) }

        let kanal = MockVoiceChannel(conversation: nil)
        kanal.mockVideoState = .screenSharing
        kanal.mockIsVideoCall = true
        kanal.mockCallState = .established
        let rechte = MockCallPermissions.videoAllowedForever
        let controller = CallViewController(
            voiceChannel: kanal,
            selfUser: MockUserType.createSelfUser(name: "Du"),
            proximityMonitorManager: nil,
            mediaManager: ZMMockAVSMediaManager(),
            permissionsConfiguration: rechte,
            isOverlayEnabled: false,
            userSession: UserSessionMock()
        )

        controller.callingActionsViewPerformAction(.flipCamera)
        XCTAssertTrue(kanal.capturedVideoDevices.isEmpty, "Bildschirmfreigabe wechselt die Kamera")

        kanal.mockVideoState = .started
        controller.callingActionsViewPerformAction(.flipCamera)
        XCTAssertEqual(kanal.capturedVideoDevices.count, 1, "gestartete Kamera wechselt")

        kanal.capturedVideoDevices.removeAll()
        kanal.mockVideoState = .paused
        controller.callingActionsViewPerformAction(.flipCamera)
        XCTAssertEqual(kanal.capturedVideoDevices.count, 1, "pausierte Kamera wechselt")

        kanal.capturedVideoDevices.removeAll()
        kanal.mockVideoState = .stopped
        controller.callingActionsViewPerformAction(.flipCamera)
        XCTAssertTrue(kanal.capturedVideoDevices.isEmpty, "gestoppte Kamera wechselt trotz alter Konfiguration")

        kanal.mockVideoState = .started
        rechte.canAcceptVideoCalls = false
        controller.callingActionsViewPerformAction(.flipCamera)
        XCTAssertTrue(kanal.capturedVideoDevices.isEmpty, "ohne Berechtigung wechselt die Kamera")
    }

    /// Die Leiste ist eine Glas-Karte, der Blatt-Hintergrund ist durchsichtig. Die Liste bleibt darunter.
    @MainActor
    func testUnteresBlattGlasStattBalken() {
        let selfUser = MockUserType.createSelfUser(name: "Du")
        let info = CallingActionsInfoViewController(participants: [], selfUser: selfUser)
        let fenster = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 400))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.rootViewController = info
        fenster.isHidden = false
        info.view.layoutIfNeeded()
        info.actionsView.update(with: laufendesVideo())
        info.view.layoutIfNeeded()
        XCTAssertEqual(info.view.backgroundColor?.cgColor.alpha ?? 1, 0, accuracy: 0.01)
        XCTAssertTrue(alle(UIVisualEffectView.self, in: info.view).contains(where: istGlaskarte))
        fenster.isHidden = true
        fenster.rootViewController = nil
    }

    /// 390 pt: Knöpfe in der Glas-Karte, gleiche Breite, Abstand 4 pt.
    @MainActor
    func testUnteresBlattBei390Bleibt() {
        let blatt = legeBlatt(breite: 390, eingabe: laufendesVideo())
        defer { raeumeBlatt(blatt) }
        let stellen = knopfRechtecke(blatt.leiste)
        XCTAssertEqual(stellen.count, lageBei390.count)
        for (stelle, erwartet) in zip(stellen, lageBei390) {
            XCTAssertEqual(stelle.kennung, erwartet.0)
            XCTAssertEqual(stelle.rechteck.minX, erwartet.1, accuracy: 0.5, "\(stelle.kennung) minX")
            XCTAssertEqual(stelle.rechteck.minY, erwartet.2, accuracy: 0.5, "\(stelle.kennung) minY")
            XCTAssertEqual(stelle.rechteck.width, erwartet.3, accuracy: 0.5, "\(stelle.kennung) Breite")
            XCTAssertEqual(stelle.rechteck.height, erwartet.4, accuracy: 0.5, "\(stelle.kennung) Höhe")
            XCTAssertEqual(stelle.symbol, erwartet.5, accuracy: 0.5, "\(stelle.kennung) Symbol")
        }
    }

    /// Tipp auf die Beschriftung eines deaktivierten „Wechseln“ erreicht den Delegate nicht.
    @MainActor
    func testDeaktiviertesWechselnLoestUeberBeschriftungNichtsAus() {
        final class Spion: CallingActionsViewDelegate {
            var aktionen: [CallAction] = []
            func callingActionsViewPerformAction(_ action: CallAction) {
                aktionen.append(action)
            }
        }
        let spion = Spion()
        let blatt = legeBlatt(breite: 390, eingabe: laufendesVideo())
        defer { raeumeBlatt(blatt) }
        blatt.leiste.delegate = spion

        guard let wechseln = wechselknopf(in: blatt.leiste) as? IconLabelButton else {
            XCTFail("Wechseln fehlt")
            return
        }
        let anPunkt = punktAufBeschriftung(von: wechseln, in: blatt.leiste)
        XCTAssertTrue(wechseln.point(inside: anPunkt.imKnopf, with: nil), "bedienbare Beschriftung")
        tippe(anPunkt.inLeiste, in: blatt.leiste)
        XCTAssertEqual(spion.aktionen.count, 1)
        if case .flipCamera = spion.aktionen.first {} else {
            XCTFail("bedienbares Wechseln löst keine Aktion aus")
        }

        spion.aktionen.removeAll()
        aktualisiere(blatt.leiste, mit: laufendesVideo(sendetVideo: false))
        guard let gesperrt = wechselknopf(in: blatt.leiste) as? IconLabelButton else {
            XCTFail("Wechseln fehlt")
            return
        }
        XCTAssertFalse(gesperrt.isEnabled)
        let ausPunkt = punktAufBeschriftung(von: gesperrt, in: blatt.leiste)
        XCTAssertGreaterThan(ausPunkt.imKnopf.y, gesperrt.iconButton.frame.maxY, "Punkt liegt nicht auf der Beschriftung")
        XCTAssertTrue(gesperrt.subtitleTransformLabel.frame.contains(ausPunkt.imKnopf))
        XCTAssertFalse(gesperrt.point(inside: ausPunkt.imKnopf, with: nil), "deaktivierte Beschriftung nimmt den Tipp an")
        let treffer = blatt.leiste.hitTest(ausPunkt.inLeiste, with: nil)
        XCTAssertFalse(gehoertZu(gesperrt, treffer: treffer), "deaktiviertes Wechseln ist der Treffer")
        tippe(ausPunkt.inLeiste, in: blatt.leiste)
        XCTAssertTrue(spion.aktionen.isEmpty, "deaktiviertes Wechseln löst eine Aktion aus")
    }

    private let grundreihe = [
        "CallMuteButton",
        "CallSpeakerButton",
        "CallVideoButton",
        "CallFlipCameraButton",
        "EndCallButton"
    ]

    private let videoReihe = [
        "CallMuteButton",
        "CallVideoButton",
        "CallFlipCameraButton",
        "CallSpeakerButton",
        "EndCallButton"
    ]

    /// Grundreihe ohne eigene Kamera: Wechseln ist ausgeblendet.
    private let grundreiheOhneWechseln = [
        "CallMuteButton",
        "CallSpeakerButton",
        "CallVideoButton",
        "EndCallButton"
    ]

    private struct Knopfentscheidung {
        let internalIsVideo: Bool
        let behaeltReihe: Bool
        let sendet: Bool
        let einsZuEins: Bool
    }

    /// Die Fakten kommen vom Test. `isVideoCall` der Konfiguration bleibt der sendende Zustand.
    private final class KanalMitVideoMerker: MockVoiceChannel, NovaOneToOneVideoFactSource {
        var fakten: NovaOneToOneVideoFacts
        var novaOneToOneVideoFacts: NovaOneToOneVideoFacts { fakten }

        init(fakten: NovaOneToOneVideoFacts) {
            self.fakten = fakten
            super.init(conversation: nil)
        }

        required init(conversation: ZMConversation?) {
            self.fakten = NovaOneToOneVideoFacts(
                conversationID: nil,
                instanceStartedAt: nil,
                isOneOnOne: false,
                isEstablished: false,
                startedAsVideo: false,
                cameraSending: false
            )
            super.init(conversation: conversation)
        }
    }

    @MainActor
    private func konfiguration(fuer fakten: NovaOneToOneVideoFacts, kamera: VideoState) -> Knopfentscheidung {
        let kanal = KanalMitVideoMerker(fakten: fakten)
        kanal.mockCallState = fakten.isEstablished
            ? .established
            : .outgoing(isVideo: fakten.startedAsVideo, degraded: false)
        kanal.mockIsVideoCall = fakten.startedAsVideo
        kanal.mockVideoState = kamera
        let configuration = CallInfoConfiguration(
            voiceChannel: kanal,
            preferedVideoPlaceholderState: .hidden,
            permissions: MockCallPermissions.videoAllowedForever,
            cameraType: .front,
            mediaManager: ZMMockAVSMediaManager(),
            userEnabledCBR: false,
            selfUser: MockUserType.createSelfUser(name: "Du")
        )
        return Knopfentscheidung(
            internalIsVideo: configuration.isVideoCall,
            behaeltReihe: configuration.novaKeepsOneToOneVideoButtonRow,
            sendet: kamera.novaSendsCamera,
            einsZuEins: fakten.isOneOnOne
        )
    }

    private func eingabeWieKonfiguration(
        _ entscheidung: Knopfentscheidung,
        behaeltReihe: Bool? = nil
    ) -> MockCallInfoViewControllerInput {
        let merker = behaeltReihe ?? (entscheidung.behaeltReihe ? true : nil)
        return videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: entscheidung.einsZuEins,
            sendetVideo: entscheidung.sendet,
            istVideo: entscheidung.internalIsVideo,
            behaeltVideoKnopfreihe: merker
        )
    }

    @MainActor
    private func leisteInFenster(_ leiste: UIView, breite: CGFloat) -> UIWindow {
        let fenster = UIWindow(frame: CGRect(x: 0, y: 0, width: breite, height: 240))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.backgroundColor = UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: 1)
        fenster.isHidden = false
        fenster.addSubview(leiste)
        leiste.frame = fenster.bounds
        return fenster
    }

    /// Nur iPhone 17, und nur wenn der Lauf den Ordner nennt. Keine Referenzbilder.
    private func fotoOrdner() -> URL? {
        guard let roh = ProcessInfo.processInfo.environment["NOVA_FOTO_KAMERAS_AUS"], !roh.isEmpty else { return nil }
        let breite = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
        guard abs(breite - 402) < 1 else { return nil }
        let url = URL(fileURLWithPath: roh, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            XCTFail("Fotoordner: \(error)")
            return nil
        }
        return url
    }

    @MainActor
    private func schreibeAnsicht(_ ansicht: UIView, name: String) {
        guard let ordner = fotoOrdner() else { return }
        ansicht.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        let bild = UIGraphicsImageRenderer(bounds: ansicht.bounds, format: format).image { _ in
            ansicht.drawHierarchy(in: ansicht.bounds, afterScreenUpdates: true)
        }
        let ziel = ordner.appendingPathComponent("\(name).png")
        do {
            try bild.pngData()?.write(to: ziel)
        } catch {
            XCTFail("\(name): \(error)")
        }
    }

    @MainActor
    private func schreibeLeistenFoto(_ leiste: UIView, name: String) {
        schreibeAnsicht(leiste, name: name)
    }

    /// Vorher ist die Reihe ohne Merker. Nachher dieselbe Ansicht mit dem Merker.
    @MainActor
    private func schreibeBildschirmFotos(aus entscheidung: Knopfentscheidung) {
        guard fotoOrdner() != nil else { return }
        let selbst = MockUserType.createSelfUser(name: "Du")
        let sarah = MockUserType.createUser(name: "Sarah Miller")
        let fixture = CallInfoTestFixture(otherUser: sarah, selfUser: selbst, mockUsers: SwiftMockLoader.mockUsers())
        guard var basis = fixture.oneToOneAudioEstablished as? MockCallInfoViewControllerInput else {
            XCTFail("Audio-Vorlage fehlt")
            return
        }
        basis.isOneOnOneConversation = entscheidung.einsZuEins
        basis.isVideoCall = entscheidung.internalIsVideo
        basis.permissions = MockCallPermissions.videoAllowedForever
        basis.canToggleMediaType = true
        basis.mediaState = .notSendingVideo(speakerState: .deselectedCanBeToggled)
        let geraet = Geraet(token: "iphone17", size: CGSize(width: 402, height: 874), regular: false)
        var ohneMerker = basis
        ohneMerker.novaKeepsOneToOneVideoButtonRowOverride = false
        var mitMerker = basis
        mitMerker.novaKeepsOneToOneVideoButtonRowOverride = true
        for (name, eingabe) in [("vorher-bildschirm", ohneMerker), ("nachher-bildschirm", mitMerker)] {
            do {
                let fenster = try aufbauen(Zustand(name: name, input: eingabe, kameraAn: false), geraet: geraet)
                fenster.makeKeyAndVisible()
                let inhalt = fenster.rootViewController?.view ?? fenster
                schreibeAnsicht(inhalt, name: name)
                fenster.resignKey()
                fenster.isHidden = true
                fenster.rootViewController = nil
            } catch {
                XCTFail("\(name): \(error)")
            }
        }
    }

    private func videoEingabe(
        roh: CallState,
        oberflaeche: CallStatusViewState,
        einsZuEins: Bool,
        praesentation: Bool = false,
        sendetVideo: Bool = true,
        darfVideo: Bool = true,
        istVideo: Bool = true,
        behaeltVideoKnopfreihe: Bool? = nil
    ) -> MockCallInfoViewControllerInput {
        MockCallInfoViewControllerInput(
            allowPresentationModeUpdates: praesentation,
            videoGridPresentationMode: .allVideoStreams,
            videoPlaceholderState: .hidden,
            permissions: darfVideo ? MockCallPermissions.videoAllowedForever : MockCallPermissions.videoDeniedForever,
            degradationState: .none,
            accessoryType: .none,
            canToggleMediaType: darfVideo,
            isMuted: false,
            callState: roh,
            mediaState: sendetVideo
                ? .sendingVideo(speakerState: .deselectedCanBeToggled)
                : .notSendingVideo(speakerState: .deselectedCanBeToggled),
            state: oberflaeche,
            isConstantBitRate: false,
            title: "Sarah Miller",
            isVideoCall: istVideo,
            novaKeepsOneToOneVideoButtonRowOverride: behaeltVideoKnopfreihe,
            disableIdleTimer: true,
            cameraType: .front,
            networkQuality: .normal,
            userEnabledCBR: false,
            isForcedCBR: false,
            classification: .none,
            isOneOnOneConversation: einsZuEins
        )
    }

    /// Anzahl, Kennung und X-Lage stammen vom selben sichtbaren Eintrag. Kein `compactMap` vor dem Index.
    @MainActor
    private func pruefeLeiste(
        _ leiste: UIView,
        name: String,
        eingabe: CallActionsViewInputType,
        erwartet: [String]
    ) {
        let fenster = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 240))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.isHidden = false
        fenster.addSubview(leiste)
        leiste.frame = fenster.bounds
        defer {
            fenster.isHidden = true
            leiste.removeFromSuperview()
        }
        if let overlay = leiste as? CallActionsView {
            overlay.update(with: eingabe)
        } else if let blatt = leiste as? CallingActionsView {
            blatt.update(with: eingabe)
        } else {
            XCTFail("\(name): unbekannte Leiste")
            return
        }
        pruefeKnopfstellen(leiste, name: name, erwartet: erwartet)
    }

    @MainActor
    private func aktualisiere(_ leiste: UIView, mit eingabe: CallActionsViewInputType) {
        if let overlay = leiste as? CallActionsView {
            overlay.update(with: eingabe)
        } else if let blatt = leiste as? CallingActionsView {
            blatt.update(with: eingabe)
        } else {
            XCTFail("unbekannte Leiste")
        }
    }

    /// Fünf sichtbare Knöpfe, Wechseln deaktiviert und für VoiceOver „nicht verfügbar“.
    @MainActor
    private func pruefeDeaktiviertesWechseln(_ leiste: UIView, name: String, kameraBedienbar: Bool) {
        pruefeKnopfstellen(leiste, name: name, erwartet: videoReihe)
        guard let wechseln = wechselknopf(in: leiste), let kamera = kameraknopf(in: leiste) else {
            XCTFail("\(name): Wechseln oder Kamera fehlt")
            return
        }
        XCTAssertFalse(wechseln.isHidden, "\(name): Wechseln sichtbar")
        XCTAssertFalse(wechseln.isEnabled, "\(name): Wechseln deaktiviert")
        XCTAssertEqual(wechseln.alpha, 1, accuracy: 0.01, "\(name): Wechseln nicht ausgeblendet")
        XCTAssertFalse(
            wechseln.point(inside: CGPoint(x: wechseln.bounds.midX, y: wechseln.bounds.midY), with: nil),
            "\(name): Wechseln nimmt keinen Tipp an"
        )
        XCTAssertTrue(wechseln.accessibilityTraits.contains(.notEnabled), "\(name): Bedienungshilfe nicht verfügbar")
        XCTAssertEqual(kamera.isEnabled, kameraBedienbar, "\(name): Kamera bedienbar")
        if !kameraBedienbar {
            XCTAssertTrue(kamera.accessibilityTraits.contains(.notEnabled), "\(name): Kamera ebenfalls nicht verfügbar")
        }
    }

    @MainActor
    private func wechselknopf(in leiste: UIView) -> UIButton? {
        alle(UIButton.self, in: leiste).first { $0.accessibilityIdentifier == "CallFlipCameraButton" }
    }

    @MainActor
    private func kameraknopf(in leiste: UIView) -> UIButton? {
        alle(UIButton.self, in: leiste).first { $0.accessibilityIdentifier == "CallVideoButton" }
    }

    @MainActor
    private func pruefeKnopfstellen(_ leiste: UIView, name: String, erwartet: [String]) {
        let stellen = sichtbareStellen(leiste)
        XCTAssertEqual(stellen.count, erwartet.count, "\(name): Anzahl sichtbarer Knöpfe")
        XCTAssertEqual(stellen.map(\.kennung), erwartet, "\(name): Kennungen")
        for index in stellen.indices.dropFirst() {
            XCTAssertGreaterThan(
                stellen[index].minX,
                stellen[index - 1].minX,
                "\(name): \(stellen[index].kennung) steht nicht rechts von \(stellen[index - 1].kennung)"
            )
        }
    }

    private func laufendesVideo(sendetVideo: Bool = true) -> MockCallInfoViewControllerInput {
        videoEingabe(
            roh: .established,
            oberflaeche: .established(duration: 10),
            einsZuEins: true,
            sendetVideo: sendetVideo
        )
    }

    /// Kartenrand 16 pt, dazu Innenabstand. Die Knöpfe bleiben im alten 14-pt-Streifen und überlappen sich nicht.
    @MainActor
    private func pruefeInnenrand(
        _ leiste: CallingActionsView,
        breite: CGFloat,
        reihe: [String],
        symbolBreite: CGFloat
    ) {
        let stellen = knopfRechtecke(leiste)
        XCTAssertEqual(stellen.map(\.kennung), reihe)
        let links: CGFloat = 14
        let rechts = breite - 14
        for stelle in stellen {
            let rahmen = stelle.rechteck
            XCTAssertGreaterThanOrEqual(rahmen.minX, links - 0.5, "\(stelle.kennung) links vom Innenrand")
            XCTAssertLessThanOrEqual(rahmen.maxX, rechts + 0.5, "\(stelle.kennung) rechts vom Innenrand")
            XCTAssertGreaterThanOrEqual(rahmen.minY, -0.5, "\(stelle.kennung) oben außerhalb")
            XCTAssertLessThanOrEqual(rahmen.maxY, leiste.bounds.height + 0.5, "\(stelle.kennung) unten außerhalb")
            XCTAssertEqual(stelle.symbol, symbolBreite, accuracy: 0.5, "\(stelle.kennung) Symbol")
        }
        for index in stellen.indices.dropFirst() {
            XCTAssertGreaterThanOrEqual(
                stellen[index].rechteck.minX,
                stellen[index - 1].rechteck.maxX - 0.5,
                "\(stellen[index].kennung) überlappt \(stellen[index - 1].kennung)"
            )
        }
        let treffer = trefferflaechen(leiste)
        XCTAssertEqual(treffer.count, stellen.count)
        for index in treffer.indices.dropFirst() {
            XCTAssertGreaterThanOrEqual(
                treffer[index].minX,
                treffer[index - 1].maxX - 0.5,
                "Trefferfläche \(index) überlappt die vorherige"
            )
        }
    }

    /// Fünf Knöpfe in der Karte, Kreis nicht unter 40 pt, Beschriftung eine Zeile.
    @MainActor
    private func pruefeSchmaleReihe(
        _ leiste: CallingActionsView,
        symbol: CGFloat,
        innen: CGFloat
    ) {
        let stellen = knopfRechtecke(leiste)
        XCTAssertEqual(stellen.map(\.kennung), videoReihe)
        guard let karte = leiste.subviews.first(where: { $0 is NovaGlassCardView }) else {
            XCTFail("Glas-Karte fehlt")
            return
        }
        let kartenRahmen = karte.convert(karte.bounds, to: leiste)
        XCTAssertGreaterThan(kartenRahmen.width, 1)
        for stelle in stellen {
            let rahmen = stelle.rechteck
            XCTAssertEqual(stelle.symbol, symbol, accuracy: 0.5, "\(stelle.kennung) Symbol")
            XCTAssertGreaterThanOrEqual(stelle.symbol, 40, "\(stelle.kennung) unter 40 pt")
            XCTAssertGreaterThanOrEqual(
                rahmen.minX,
                kartenRahmen.minX + innen - 0.5,
                "\(stelle.kennung) liegt nicht im Innenrand"
            )
            XCTAssertLessThanOrEqual(
                rahmen.maxX,
                kartenRahmen.maxX - innen + 0.5,
                "\(stelle.kennung) ragt aus der Karte"
            )
            XCTAssertGreaterThanOrEqual(rahmen.minY, kartenRahmen.minY - 0.5)
            XCTAssertLessThanOrEqual(rahmen.maxY, kartenRahmen.maxY + 0.5)
        }
        for index in stellen.indices.dropFirst() {
            XCTAssertGreaterThanOrEqual(
                stellen[index].rechteck.minX,
                stellen[index - 1].rechteck.maxX - 0.5,
                "\(stellen[index].kennung) überlappt \(stellen[index - 1].kennung)"
            )
        }
        let knoepfe = alle(IconLabelButton.self, in: leiste).filter(istSichtbar)
        XCTAssertEqual(knoepfe.count, videoReihe.count)
        for knopf in knoepfe {
            XCTAssertFalse(knopf.isHidden)
            XCTAssertGreaterThanOrEqual(knopf.bounds.width, 40)
            XCTAssertEqual(knopf.subtitleTransformLabel.numberOfLines, 1)
            XCTAssertTrue(knopf.subtitleTransformLabel.adjustsFontSizeToFitWidth)
            XCTAssertLessThanOrEqual(knopf.subtitleTransformLabel.minimumScaleFactor, 0.7)
        }
    }

    @MainActor
    private func ersteGlasKarte(in wurzel: UIView) -> NovaGlassCardView? {
        if let karte = wurzel as? NovaGlassCardView { return karte }
        for sub in wurzel.subviews {
            if let karte = ersteGlasKarte(in: sub) { return karte }
        }
        return nil
    }

    /// `drawHierarchy` lässt die deckende Kartenfarbe weg. Die Ebene zeichnet Farbe und Radius.
    @MainActor
    private func schreibeEbene(_ ansicht: UIView, nach datei: URL) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let bild = UIGraphicsImageRenderer(bounds: ansicht.bounds, format: format).image { context in
            ansicht.layer.render(in: context.cgContext)
        }
        try XCTUnwrap(bild.pngData()).write(to: datei)
    }

    @MainActor
    private func schreibeAnsicht(_ ansicht: UIView, nach datei: URL) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let bild = UIGraphicsImageRenderer(bounds: ansicht.bounds, format: format).image { context in
            ansicht.drawHierarchy(in: ansicht.bounds, afterScreenUpdates: true)
        }
        try XCTUnwrap(bild.pngData()).write(to: datei)
    }

    @MainActor
    private func setzeBreite(
        _ blatt: (fenster: UIWindow, leiste: CallingActionsView),
        breite: CGFloat
    ) {
        blatt.fenster.frame.size.width = breite
        blatt.leiste.frame.size.width = breite
        blatt.leiste.setNeedsLayout()
        blatt.leiste.layoutIfNeeded()
    }

    @MainActor
    private func trefferflaechen(_ leiste: UIView) -> [CGRect] {
        leiste.layoutIfNeeded()
        let stapel = alle(UIStackView.self, in: leiste).first { stack in
            stack.axis == .horizontal
                && stack.arrangedSubviews.contains { $0.accessibilityIdentifier == "CallMuteButton" }
        }
        return (stapel?.arrangedSubviews ?? []).filter(istSichtbar).map { knopf in
            let polster = (knopf as? IconLabelButton)?.hitAreaPadding ?? .zero
            let erweitert = knopf.bounds.insetBy(dx: -polster.width, dy: -polster.height)
            return knopf.convert(erweitert, to: leiste)
        }
    }

    /// Laufende 1:1-Video-Leiste über der Ersatzfarbe, unten wie die Klingel-Karte (25 pt über der Safe Area).
    @MainActor
    private func leistenFenster(eingabe: CallActionsViewInputType, geraet: Geraet) -> UIWindow {
        let host = UIViewController()
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: geraet.size))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.backgroundColor = UIColor(red: 58 / 255, green: 110 / 255, blue: 165 / 255, alpha: 1)
        fenster.rootViewController = host
        host.view.backgroundColor = fenster.backgroundColor
        host.overrideUserInterfaceStyle = .dark
        let leiste = CallActionsView()
        leiste.translatesAutoresizingMaskIntoConstraints = false
        host.view.addSubview(leiste)
        NSLayoutConstraint.activate([
            leiste.leadingAnchor.constraint(equalTo: host.view.leadingAnchor),
            leiste.trailingAnchor.constraint(equalTo: host.view.trailingAnchor),
            leiste.bottomAnchor.constraint(
                equalTo: host.view.safeAreaLayoutGuide.bottomAnchor,
                constant: -CallInfoViewController.stackBottomInset
            )
        ])
        fenster.isHidden = false
        leiste.update(with: eingabe)
        host.view.layoutIfNeeded()
        return fenster
    }

    /// Unteres Blatt über einer festen Farbe, damit das Glas in der Referenz sichtbar und stabil ist.
    @MainActor
    private func blattFenster(
        breite: CGSize,
        eingabe: MockCallInfoViewControllerInput,
        teilnehmer: CallParticipantsList,
        selfUser: UserType,
        aufgeklappt: Bool
    ) -> UIWindow {
        let host = UIViewController()
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: breite))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.backgroundColor = UIColor(red: 58 / 255, green: 110 / 255, blue: 165 / 255, alpha: 1)
        fenster.rootViewController = host
        host.view.backgroundColor = fenster.backgroundColor
        let info = CallingActionsInfoViewController(participants: teilnehmer, selfUser: selfUser)
        host.addChild(info)
        host.view.addSubview(info.view)
        info.didMove(toParent: host)
        fenster.isHidden = false
        info.view.frame = host.view.bounds
        info.view.layoutIfNeeded()
        func verstecke(_ ansicht: UIView) {
            if ansicht is SecurityLevelView { ansicht.isHidden = true }
            ansicht.subviews.forEach(verstecke)
        }
        verstecke(info.view)
        info.actionsView.update(with: eingabe)
        info.updateActionViewHeight()
        info.view.layoutIfNeeded()
        let streifen = max(info.actionsViewHeightConstraint.constant, 128)
        let liste = 42 + 56 * CGFloat(teilnehmer.count) + 24
        let hoehe = aufgeklappt ? min(breite.height * 0.7, streifen + liste) : streifen
        info.view.frame = CGRect(x: 0, y: breite.height - hoehe, width: breite.width, height: hoehe)
        info.view.layoutIfNeeded()
        return fenster
    }

    @MainActor
    private func legeBlatt(
        breite: CGFloat,
        eingabe: CallActionsViewInputType
    ) -> (fenster: UIWindow, leiste: CallingActionsView) {
        let fenster = UIWindow(frame: CGRect(x: 0, y: 0, width: breite, height: 240))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.isHidden = false
        let leiste = CallingActionsView()
        fenster.addSubview(leiste)
        leiste.frame = fenster.bounds
        leiste.update(with: eingabe)
        leiste.layoutIfNeeded()
        return (fenster, leiste)
    }

    @MainActor
    private func raeumeBlatt(_ blatt: (fenster: UIWindow, leiste: CallingActionsView)) {
        blatt.fenster.isHidden = true
        blatt.leiste.removeFromSuperview()
    }

    @MainActor
    private func punktAufBeschriftung(
        von knopf: IconLabelButton,
        in leiste: UIView
    ) -> (imKnopf: CGPoint, inLeiste: CGPoint) {
        let label = knopf.subtitleTransformLabel
        let imLabel = CGPoint(x: label.bounds.midX, y: label.bounds.midY)
        let imKnopf = knopf.convert(imLabel, from: label)
        return (imKnopf, knopf.convert(imKnopf, to: leiste))
    }

    @MainActor
    private func gehoertZu(_ knopf: UIView, treffer: UIView?) -> Bool {
        guard let treffer else { return false }
        return treffer === knopf || treffer.isDescendant(of: knopf)
    }

    /// Wie UIKit: nur ein bedienbarer Knopf, der den Punkt annimmt, löst die Aktion aus.
    @MainActor
    private func tippe(_ punkt: CGPoint, in leiste: UIView) {
        guard let treffer = leiste.hitTest(punkt, with: nil) else { return }
        var kandidat: UIView? = treffer
        while let sicht = kandidat {
            if let knopf = sicht as? UIControl {
                if knopf.isEnabled {
                    knopf.sendActions(for: .touchUpInside)
                }
                return
            }
            kandidat = sicht.superview
        }
    }

    @MainActor
    private func knopfRechtecke(_ leiste: UIView) -> [(kennung: String, rechteck: CGRect, symbol: CGFloat)] {
        leiste.layoutIfNeeded()
        let stapel = alle(UIStackView.self, in: leiste).first { stack in
            stack.axis == .horizontal
                && stack.arrangedSubviews.contains { $0.accessibilityIdentifier == "CallMuteButton" }
        }
        let sichtbar = (stapel?.arrangedSubviews ?? []).filter(istSichtbar)
        return sichtbar.map { knopf in
            let symbol = (knopf as? IconLabelButton)?.iconButton.bounds.width ?? 0
            return (
                kennung: knopf.accessibilityIdentifier ?? "",
                rechteck: knopf.convert(knopf.bounds, to: leiste),
                symbol: symbol
            )
        }
    }

    @MainActor
    private func sichtbareStellen(_ leiste: UIView) -> [(kennung: String, minX: CGFloat)] {
        leiste.layoutIfNeeded()
        let stapel = alle(UIStackView.self, in: leiste).first { stack in
            stack.axis == .horizontal
                && stack.arrangedSubviews.contains { $0.accessibilityIdentifier == "CallMuteButton" }
        }
        let sichtbar = (stapel?.arrangedSubviews ?? []).filter(istSichtbar)
        return sichtbar.map { knopf in
            (kennung: knopf.accessibilityIdentifier ?? "", minX: knopf.convert(knopf.bounds, to: leiste).minX)
        }
    }

    // MARK: - Aufbau

    @MainActor
    private func zustaende() throws -> [Zustand] {
        let selfUser = MockUserType.createSelfUser(name: "Du")
        let sarah = MockUserType.createUser(name: "Sarah Miller")
        let fixture = CallInfoTestFixture(otherUser: sarah, selfUser: selfUser, mockUsers: SwiftMockLoader.mockUsers())
        return [
            Zustand(name: "klingeln-audio", input: fixture.oneToOneIncomingAudioRinging, kameraAn: false),
            Zustand(name: "klingeln-video", input: fixture.oneToOneIncomingVideoRinging, kameraAn: false),
            Zustand(name: "ausgehend", input: fixture.oneToOneOutgoingAudioRinging, kameraAn: false),
            Zustand(name: "laufend-audio", input: fixture.oneToOneAudioEstablished, kameraAn: false),
            Zustand(name: "ausgehend-video-aus", input: ausgehendesVideo(kameraAn: false), kameraAn: false),
            Zustand(name: "ausgehend-video-an", input: fixture.oneToOneOutgoingVideoRinging, kameraAn: true)
        ]
    }

    /// Wie die Galerie, Kamera aus: Design-D-Hintergrund statt Vorschau.
    private func ausgehendesVideo(kameraAn: Bool) -> CallInfoViewControllerInput {
        MockCallInfoViewControllerInput(
            allowPresentationModeUpdates: false,
            videoGridPresentationMode: .allVideoStreams,
            videoPlaceholderState: .hidden,
            permissions: MockCallPermissions.videoAllowedForever,
            degradationState: .none,
            accessoryType: .none,
            canToggleMediaType: true,
            isMuted: false,
            callState: CallStateMock.outgoing,
            mediaState: kameraAn
                ? .sendingVideo(speakerState: .deselectedCanBeToggled)
                : .notSendingVideo(speakerState: .deselectedCanBeToggled),
            state: .ringingOutgoing,
            isConstantBitRate: false,
            title: "Sarah Miller",
            isVideoCall: true,
            disableIdleTimer: true,
            cameraType: .front,
            networkQuality: .normal,
            userEnabledCBR: false,
            isForcedCBR: false,
            classification: .none
        )
    }

    /// Das Gerät, auf dem der Test läuft. So überschreiben sich die Referenzen nicht.
    private func gastgeber() -> Geraet {
        if UIDevice.current.userInterfaceIdiom == .pad {
            return Geraet(token: "ipad", size: UIScreen.main.bounds.size, regular: true)
        }
        let breite = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
        let token = breite <= 375 ? "se" : (breite >= 420 ? "promax" : "iphone17")
        return Geraet(token: token, size: UIScreen.main.bounds.size, regular: false)
    }

    @MainActor
    private func aufbauen(_ zustand: Zustand, geraet: Geraet) throws -> UIWindow {
        let selfUser = MockUserType.createSelfUser(name: "Du")
        let controller = CallInfoRootViewController(
            configuration: zustand.input,
            selfUser: selfUser,
            userSession: UserSessionMock()
        )
        controller.overrideUserInterfaceStyle = .dark
        controller.traitOverrides.horizontalSizeClass = geraet.regular ? .regular : .compact
        controller.traitOverrides.verticalSizeClass = .regular
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: geraet.size))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.traitOverrides.horizontalSizeClass = geraet.regular ? .regular : .compact
        fenster.traitOverrides.verticalSizeClass = .regular
        fenster.rootViewController = controller
        fenster.isHidden = false
        controller.view.frame = fenster.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        controller.view.layoutIfNeeded()
        quallenAnhalten(controller.view)
        controller.view.layoutIfNeeded()
        return fenster
    }

    /// Die Quallen sind eine Webansicht und stehen in keinem Frame gleich. Der Schnappschuss hält den festen Aufbau fest.
    @MainActor
    private func quallenAnhalten(_ view: UIView) {
        view.layer.speed = 0
        if String(describing: type(of: view)) == "NovaWebJelliesView" {
            view.isHidden = true
        }
        view.subviews.forEach(quallenAnhalten)
    }

    // MARK: - Geometrie

    @MainActor
    private func pruefeGeometrie(_ fenster: UIWindow, name: String, kameraAn: Bool) {
        guard let controller = fenster.rootViewController,
              let info = kind(CallInfoViewController.self, in: controller) else {
            XCTFail("\(name): CallInfoViewController fehlt")
            return
        }
        let flaeche = info.view!
        guard let kreis = groesstes(UserImageView.self, in: flaeche), kreis.bounds.width > 40 else {
            XCTFail("\(name): Profilkreis fehlt")
            return
        }
        guard let status = erstes(CallStatusView.self, in: flaeche),
              let kartenAnsicht = erstes(UIVisualEffectView.self, in: flaeche, wo: istGlaskarte),
              let knopfleiste = erstes(CallActionsView.self, in: flaeche) else {
            XCTFail("\(name): Status, Glaskarte oder Knopfleiste fehlt")
            return
        }

        let mitte = kreis.convert(CGPoint(x: kreis.bounds.midX, y: kreis.bounds.midY), to: flaeche)
        let anteil = mitte.y / flaeche.bounds.height
        let statusRahmen = status.convert(status.bounds, to: flaeche)
        let kartenRahmen = kartenAnsicht.convert(kartenAnsicht.bounds, to: flaeche)
        let abstand = kartenRahmen.minY - statusRahmen.maxY
        XCTAssertGreaterThan(abstand, 0, "\(name): Status liegt auf der Karte")
        if abs(anteil - 0.36) > 0.01 {
            XCTAssertLessThan(anteil, 0.36, "\(name): Kreis sitzt unter 36 %")
            XCTAssertLessThanOrEqual(
                abstand,
                NovaCirclePlacement.minimumGap + 8,
                "\(name): Abweichung von 36 % ohne den Mindestabstand"
            )
        }

        XCTAssertEqual(kartenAnsicht.layer.borderWidth, 1, "\(name): Kartenrand")
        if !UIAccessibility.isReduceTransparencyEnabled {
            XCTAssertNotNil(kartenAnsicht.effect, "\(name): Glas-Effekt")
        }

        let knoepfe = alle(IconLabelButton.self, in: knopfleiste).filter(istSichtbar)
        XCTAssertFalse(knoepfe.isEmpty, "\(name): keine Knöpfe")
        let erwartete = erwarteteBreite(knoepfe.count, in: knopfleiste)
        let spec: Set<CGFloat> = [64, 72, 76, 84]
        XCTAssertTrue(spec.contains(erwartete.vorgabe), "\(name): Knopfgröße \(erwartete.vorgabe) steht nicht in der Vorgabe")
        for knopf in knoepfe {
            XCTAssertEqual(knopf.iconButton.bounds.width, erwartete.gelegt, accuracy: 1, "\(name): Knopfbreite")
            let rahmen = knopf.convert(knopf.bounds, to: flaeche)
            XCTAssertGreaterThanOrEqual(rahmen.minX, kartenRahmen.minX - 0.5, "\(name): Knopf links außerhalb")
            XCTAssertLessThanOrEqual(rahmen.maxX, kartenRahmen.maxX + 0.5, "\(name): Knopf rechts außerhalb")
        }

        let platzhalter = erstes(
            UIView.self,
            in: fenster,
            wo: { $0.accessibilityIdentifier == "NovaCameraPreviewPlaceholder" }
        )
        if kameraAn {
            XCTAssertNotNil(platzhalter, "\(name): Platzhalter-Vorschau")
        } else {
            XCTAssertNil(platzhalter, "\(name): keine Kamera-Vorschau")
        }
    }

    /// Dieselbe Rechnung wie `CallActionsView.updateToLayoutSize`. Die Vorgabe ist 72/84 bzw. kompakt 64/76.
    /// `fitted` verkleinert nur, wenn die Reihe sonst aus der Karte ragt.
    private func erwarteteBreite(_ anzahl: Int, in leiste: CallActionsView) -> (vorgabe: CGFloat, gelegt: CGFloat) {
        // Wie `CallActionsView.updateToLayoutSize`: iPad nur bei nicht-kompakter Breite 76/84, sonst iPhone.
        let padChrome = UIDevice.current.userInterfaceIdiom == .pad
            && leiste.traitCollection.horizontalSizeClass != .compact
        let schmal = UIScreen.main.bounds.width < 360
        let vorgabe: CGFloat = (anzahl >= 5 || schmal) ? (padChrome ? 76 : 64) : (padChrome ? 84 : 72)
        let abstand: CGFloat = schmal ? 10 : 18
        let breite = leiste.bounds.width > 1 ? leiste.bounds.width : UIScreen.main.bounds.width
        let kartenBreite = min(max(0, breite - 32), 560)
        let innen: CGFloat = leiste.traitCollection.horizontalSizeClass == .regular
            ? 120
            : CallActionsView.novaCardInnerInset * 2
        let gelegt = NovaCallButtonRow.fitted(
            visibleCount: anzahl,
            preferredWidth: vorgabe,
            preferredSpacing: abstand,
            availableWidth: max(0, kartenBreite - innen)
        ).width
        return (vorgabe, gelegt)
    }

    private func istGlaskarte(_ view: UIVisualEffectView) -> Bool {
        abs(view.layer.cornerRadius - CallActionsView.novaCardRadius) < 0.5 && view.bounds.width > 100
    }

    private func istSichtbar(_ view: UIView) -> Bool {
        var aktuell: UIView? = view
        while let kandidat = aktuell {
            if kandidat.isHidden || kandidat.alpha < 0.01 { return false }
            aktuell = kandidat.superview
        }
        return true
    }

    // MARK: - Baum

    private func kind<T: UIViewController>(_ type: T.Type, in root: UIViewController) -> T? {
        if let treffer = root as? T { return treffer }
        for child in root.children {
            if let treffer = kind(type, in: child) { return treffer }
        }
        return nil
    }

    private func erstes<T: UIView>(_ type: T.Type, in root: UIView, wo: (T) -> Bool = { _ in true }) -> T? {
        alle(type, in: root).first(where: wo)
    }

    private func groesstes<T: UIView>(_ type: T.Type, in root: UIView) -> T? {
        alle(type, in: root).filter(istSichtbar).max { $0.bounds.width < $1.bounds.width }
    }

    private func alle<T: UIView>(_ type: T.Type, in root: UIView) -> [T] {
        var treffer: [T] = []
        if let view = root as? T { treffer.append(view) }
        for subview in root.subviews {
            treffer.append(contentsOf: alle(type, in: subview))
        }
        return treffer
    }
}
