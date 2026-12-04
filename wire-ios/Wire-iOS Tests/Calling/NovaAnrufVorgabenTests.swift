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
/// Bildvergleich nur gegen vorhandene Referenzen. Aufnahme nur mit NOVA_SNAPSHOT_RECORD=1.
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
        let aufnahme = ProcessInfo.processInfo.environment["NOVA_SNAPSHOT_RECORD"] == "1"
        let helfer = SnapshotHelper()
        for zustand in try zustaende() {
            let fenster = try aufbauen(zustand, geraet: host)
            helfer.verify(
                matching: fenster,
                named: "\(zustand.name)-\(host.token)",
                record: aufnahme
            )
            fenster.isHidden = true
            fenster.rootViewController = nil
        }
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

    private func videoEingabe(
        roh: CallState,
        oberflaeche: CallStatusViewState,
        einsZuEins: Bool,
        praesentation: Bool = false
    ) -> MockCallInfoViewControllerInput {
        MockCallInfoViewControllerInput(
            allowPresentationModeUpdates: praesentation,
            videoGridPresentationMode: .allVideoStreams,
            videoPlaceholderState: .hidden,
            permissions: MockCallPermissions.videoAllowedForever,
            degradationState: .none,
            accessoryType: .none,
            canToggleMediaType: true,
            isMuted: false,
            callState: roh,
            mediaState: .sendingVideo(speakerState: .deselectedCanBeToggled),
            state: oberflaeche,
            isConstantBitRate: false,
            title: "Sarah Miller",
            isVideoCall: true,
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
    private func pruefeKnopfstellen(_ leiste: UIView, name: String, erwartet: [String]) {
        leiste.layoutIfNeeded()
        let stapel = alle(UIStackView.self, in: leiste).first { stack in
            stack.axis == .horizontal
                && stack.arrangedSubviews.contains { $0.accessibilityIdentifier == "CallMuteButton" }
        }
        let sichtbar = (stapel?.arrangedSubviews ?? []).filter(istSichtbar)
        XCTAssertEqual(sichtbar.count, erwartet.count, "\(name): Anzahl sichtbarer Knöpfe")
        let stellen = sichtbar.map { knopf in
            (kennung: knopf.accessibilityIdentifier ?? "", minX: knopf.convert(knopf.bounds, to: leiste).minX)
        }
        XCTAssertEqual(stellen.map(\.kennung), erwartet, "\(name): Kennungen")
        for index in stellen.indices.dropFirst() {
            XCTAssertGreaterThan(
                stellen[index].minX,
                stellen[index - 1].minX,
                "\(name): \(stellen[index].kennung) steht nicht rechts von \(stellen[index - 1].kennung)"
            )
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
        let istPad = UIDevice.current.userInterfaceIdiom == .pad
        let schmal = UIScreen.main.bounds.width < 360
        let vorgabe: CGFloat = (anzahl >= 5 || schmal) ? (istPad ? 76 : 64) : (istPad ? 84 : 72)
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
