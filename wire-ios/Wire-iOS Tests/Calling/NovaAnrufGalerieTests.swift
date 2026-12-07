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
import WireTestingPackage
import XCTest
@testable import Wire

/// Nova E2E (01.12.2026): Galerie der Anrufbildschirme als PNG für Vorher-/Nachher-Fotos (CLAUDE.md Regel 7),
/// ohne Anmeldung und ohne echten Anruf. Kein Vergleichstest – schreibt nur Bilder.
/// Ausgabeordner: Umgebungsvariable NOVA_GALERIE (über TEST_RUNNER_NOVA_GALERIE), sonst NSTemporaryDirectory().
final class NovaAnrufGalerieTests: XCTestCase {

    private struct Geraet {
        let name: String
        let size: CGSize
        let scale: CGFloat
        let idiom: UIUserInterfaceIdiom
    }

    /// Fotografiert wird das Gerät, auf dem der Test läuft (iPhone- bzw. iPad-Simulator), in voller Bildschirmgröße.
    private var geraete: [Geraet] {
        let idiom = UIDevice.current.userInterfaceIdiom
        return [Geraet(
            name: idiom == .pad ? "ipad" : "iphone",
            size: UIScreen.main.bounds.size,
            scale: UIScreen.main.scale,
            idiom: idiom
        )]
    }

    private var ausgabe: URL {
        let pfad = ProcessInfo.processInfo.environment["NOVA_GALERIE"] ?? NSTemporaryDirectory()
        let url = URL(fileURLWithPath: pfad, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @MainActor
    func testGalerieAudio() throws {
        let selfUser = MockUserType.createSelfUser(name: "Du")
        let sarah = MockUserType.createUser(name: "Sarah Miller")
        let fixture = CallInfoTestFixture(otherUser: sarah, selfUser: selfUser, mockUsers: SwiftMockLoader.mockUsers())
        let zustaende: [(String, CallInfoViewControllerInput)] = [
            ("in-audio", fixture.oneToOneIncomingAudioRinging),
            ("out", fixture.oneToOneOutgoingAudioRinging),
            ("connecting", fixture.oneToOneAudioConnecting),
            ("active", fixture.oneToOneAudioEstablished),
            ("in-video", fixture.oneToOneIncomingVideoRinging),
            ("out-video", fixture.oneToOneOutgoingVideoRinging),
            ("active-video", fixture.oneToOneVideoEstablished),
            ("group", fixture.groupAudioEstablished(mockUsers: SwiftMockLoader.mockUsers()))
        ]
        for geraet in geraete {
            for (name, konfiguration) in zustaende {
                let controller = CallInfoRootViewController(
                    configuration: konfiguration,
                    selfUser: selfUser,
                    userSession: UserSessionMock()
                )
                try speichere(controller, geraet: geraet, name: name)
            }
        }
    }

    /// Diagnose iPad-Mitte: Rahmen der Stapel-Elemente und Höhen-Regeln der Abstandhalter.
    @MainActor
    private func diagnoseStapel(_ view: UIView, name: String) {
        if let stack = view as? UIStackView, stack.axis == .vertical, stack.arrangedSubviews.count == 5 {
            let rahmen = stack.arrangedSubviews.map { "\(type(of: $0)) y=\(Int($0.frame.minY)) h=\(Int($0.frame.height))" }
            print("NOVA-STAPEL \(name) \(rahmen.joined(separator: " | "))")
            if let oben = stack.arrangedSubviews.first {
                for regel in oben.constraintsAffectingLayout(for: .vertical) {
                    print("NOVA-REGEL \(name) \(regel.debugDescription) aktiv=\(regel.isActive)")
                }
            }
        }
        view.subviews.forEach { diagnoseStapel($0, name: name) }
    }

    @MainActor
    private func speichere(_ controller: UIViewController, geraet: Geraet, name: String) throws {
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: geraet.size))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.rootViewController = controller
        fenster.isHidden = false
        controller.view.frame = fenster.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        controller.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = geraet.scale
        fenster.makeKeyAndVisible()
        // drawHierarchy liefert im Test-Host leere Bilder – die Ebenen direkt zeichnen.
        let bild = UIGraphicsImageRenderer(size: geraet.size, format: format).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: geraet.size))
            fenster.layer.render(in: context.cgContext)
        }
        diagnoseStapel(controller.view, name: "\(geraet.name)-\(name)")
        let datei = ausgabe.appendingPathComponent("\(geraet.name)-\(name).png")
        try XCTUnwrap(bild.pngData()).write(to: datei)
        print("NOVA-GALERIE \(datei.path)")
        fenster.isHidden = true
    }

    /// Vorher-/Nachher-Fotos der Anrufleiste (Joe 06.12.), nur iPhone 17, nur mit NOVA_ICON_FOTOS=1.
    /// Präfix über NOVA_ICON_FOTO_PREFIX (`vorher` oder `nachher`). Keine Referenzbilder.
    @MainActor
    func testIconLeisteFotos() throws {
        guard ProcessInfo.processInfo.environment["NOVA_ICON_FOTOS"] == "1" else {
            throw XCTSkip("Nur mit NOVA_ICON_FOTOS=1")
        }
        let breite = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
        let iphone17 = abs(breite - 402) < 1
        let se = abs(breite - 375) < 1
        try XCTSkipUnless(iphone17 || se, "Fotos nur auf iPhone 17 (402 pt) oder SE (375 pt), ist \(breite)")
        UIView.setAnimationsEnabled(false)
        defer { UIView.setAnimationsEnabled(true) }
        let prefix = ProcessInfo.processInfo.environment["NOVA_ICON_FOTO_PREFIX"] ?? "icon"
        let selfUser = MockUserType.createSelfUser(name: "Du")
        let sarah = MockUserType.createUser(name: "Sarah Miller")
        let fixture = CallInfoTestFixture(otherUser: sarah, selfUser: selfUser, mockUsers: SwiftMockLoader.mockUsers())
        let nah = true

        func eingabe(_ basis: CallInfoViewControllerInput) -> MockCallInfoViewControllerInput {
            guard let wert = basis as? MockCallInfoViewControllerInput else {
                XCTFail("Vorlage ist kein Mock")
                return MockCallInfoViewControllerInput(
                    allowPresentationModeUpdates: false,
                    videoGridPresentationMode: .allVideoStreams,
                    videoPlaceholderState: .hidden,
                    permissions: CallPermissions(),
                    degradationState: .none,
                    accessoryType: .none,
                    canToggleMediaType: true,
                    isMuted: false,
                    callState: CallStateMock.ongoing,
                    mediaState: .notSendingVideo(speakerState: .deselectedCanBeToggled),
                    state: .established(duration: 10),
                    isConstantBitRate: false,
                    title: "Sarah Miller",
                    isVideoCall: false,
                    disableIdleTimer: false,
                    cameraType: .front,
                    networkQuality: .normal,
                    userEnabledCBR: false,
                    isForcedCBR: false,
                    classification: .none
                )
            }
            return wert
        }

        var stumm = eingabe(fixture.oneToOneAudioEstablished)
        stumm.isMuted = true
        var lautsprecher = eingabe(fixture.oneToOneAudioEstablished)
        lautsprecher.mediaState = .notSendingVideo(speakerState: .selectedCanBeToggled)
        var kameraAus = eingabe(fixture.oneToOneVideoEstablished)
        kameraAus.mediaState = .notSendingVideo(speakerState: .deselectedCanBeToggled)
        kameraAus.isOneOnOneConversation = true
        kameraAus.isVideoCall = true

        let bildschirme: [(String, CallInfoViewControllerInput)] = se
            ? [
                ("se-eingehend-audio", fixture.oneToOneIncomingAudioRinging),
                ("se-verbunden-video", fixture.oneToOneVideoEstablished)
            ]
            : [
                ("ausgehend-audio", fixture.oneToOneOutgoingAudioRinging),
                ("ausgehend-video", fixture.oneToOneOutgoingVideoRinging),
                ("verbunden-audio", fixture.oneToOneAudioEstablished),
                ("verbunden-video", fixture.oneToOneVideoEstablished),
                ("eingehend-audio", fixture.oneToOneIncomingAudioRinging),
                ("eingehend-video", fixture.oneToOneIncomingVideoRinging),
                ("mikrofon-stumm", stumm),
                ("lautsprecher-an", lautsprecher),
                ("kamera-aus", kameraAus)
            ]
        for (name, konfiguration) in bildschirme {
            let controller = CallInfoRootViewController(
                configuration: konfiguration,
                selfUser: selfUser,
                userSession: UserSessionMock()
            )
            let fenster = try speichereBildschirm(controller, name: "\(prefix)-\(name)")
            if nah, let leiste = ersteAnsicht(CallActionsView.self, in: controller.view) {
                try speichereAnsicht(leiste, name: "\(prefix)-leiste-nah-\(name)", scale: 3)
            }
            fenster.isHidden = true
            fenster.rootViewController = nil
        }

        if iphone17 {
            try speichereBlatt(
                eingabe(fixture.oneToOneVideoEstablished),
                name: "\(prefix)-blatt-offen",
                nah: nah,
                nahName: "\(prefix)-leiste-nah-blatt-offen"
            )
        }
        if prefix == "nachher" {
            for name in ["nova-mikrofon", "nova-mikrofon-aus", "nova-kamera-aus", "nova-lautsprecher-aus", "nova-nachricht"] {
                try speichereCoreSVG(name)
            }
        }
    }

    /// Asset-Katalog durch CoreSVG, 240 pt, um die Aussparung am Schrägstrich zu prüfen.
    @MainActor
    private func speichereCoreSVG(_ name: String) throws {
        guard let bild = UIImage(named: name) else {
            print("NOVA-CORESVG fehlt \(name)")
            return
        }
        let kante: CGFloat = 240
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let gerendert = UIGraphicsImageRenderer(size: CGSize(width: kante, height: kante), format: format).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: kante, height: kante))
            bild.withTintColor(.black, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 0, y: 0, width: kante, height: kante))
        }
        let datei = ausgabe.appendingPathComponent("coresvg-\(name).png")
        try XCTUnwrap(gerendert.pngData()).write(to: datei)
        print("NOVA-CORESVG \(datei.path) punkt=\(bild.size)")
    }

    @MainActor
    private func speichereBildschirm(_ controller: UIViewController, name: String) throws -> UIWindow {
        let size = UIScreen.main.bounds.size
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: size))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.rootViewController = controller
        fenster.isHidden = false
        controller.view.frame = fenster.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        controller.view.layoutIfNeeded()
        quallenAnhalten(controller.view)
        controller.view.layoutIfNeeded()
        fenster.makeKeyAndVisible()
        try speichereAnsicht(fenster, name: name, scale: UIScreen.main.scale)
        return fenster
    }

    /// Unteres Blatt: dieselbe `CallingActionsView` wie im Videoanruf, unten im iPhone-17-Fenster.
    @MainActor
    private func speichereBlatt(
        _ eingabe: MockCallInfoViewControllerInput,
        name: String,
        nah: Bool,
        nahName: String
    ) throws {
        let size = UIScreen.main.bounds.size
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: size))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.backgroundColor = UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: 1)
        let leiste = CallingActionsView()
        leiste.backgroundColor = UIColor(white: 0.12, alpha: 1)
        fenster.addSubview(leiste)
        let hoehe: CGFloat = 180
        leiste.frame = CGRect(x: 0, y: size.height - hoehe - 20, width: size.width, height: hoehe)
        fenster.isHidden = false
        fenster.makeKeyAndVisible()
        leiste.update(with: eingabe)
        leiste.setNeedsLayout()
        leiste.layoutIfNeeded()
        try speichereAnsicht(fenster, name: name, scale: UIScreen.main.scale)
        if nah {
            try speichereAnsicht(leiste, name: nahName, scale: 3)
        }
        fenster.isHidden = true
    }

    @MainActor
    private func speichereAnsicht(_ ansicht: UIView, name: String, scale: CGFloat) throws {
        guard ansicht.bounds.width > 1, ansicht.bounds.height > 1 else {
            XCTFail("\(name): leere Ansicht")
            return
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let bild = UIGraphicsImageRenderer(bounds: ansicht.bounds, format: format).image { context in
            ansicht.layer.render(in: context.cgContext)
        }
        let datei = ausgabe.appendingPathComponent("\(name).png")
        try XCTUnwrap(bild.pngData()).write(to: datei)
        print("NOVA-GALERIE \(datei.path)")
    }

    @MainActor
    private func quallenAnhalten(_ view: UIView) {
        view.layer.speed = 0
        if String(describing: type(of: view)) == "NovaWebJelliesView" {
            view.isHidden = true
        }
        view.subviews.forEach { quallenAnhalten($0) }
    }

    @MainActor
    private func ersteAnsicht<T: UIView>(_ typ: T.Type, in view: UIView) -> T? {
        if let treffer = view as? T { return treffer }
        for sub in view.subviews {
            if let treffer = ersteAnsicht(typ, in: sub) { return treffer }
        }
        return nil
    }

    /// Vorher-/Nachher-Fotos der Glasleiste (Joe 07.12.). Nur mit NOVA_GLASLEISTE_FOTOS=1.
    /// Präfix über NOVA_GLASLEISTE_PREFIX (`vorher` oder `nachher`). Keine Referenzbilder.
    @MainActor
    func testGlasleisteFotos() throws {
        guard ProcessInfo.processInfo.environment["NOVA_GLASLEISTE_FOTOS"] == "1" else {
            throw XCTSkip("Nur mit NOVA_GLASLEISTE_FOTOS=1")
        }
        UIView.setAnimationsEnabled(false)
        defer { UIView.setAnimationsEnabled(true) }
        let prefix = ProcessInfo.processInfo.environment["NOVA_GLASLEISTE_PREFIX"] ?? "glas"
        let geraet = glasleisteGeraet()
        let selfUser = MockUserType.createSelfUser(name: "Du")
        let sarah = MockUserType.createUser(name: "Sarah Miller")
        let fixture = CallInfoTestFixture(otherUser: sarah, selfUser: selfUser, mockUsers: SwiftMockLoader.mockUsers())

        func eingabe(_ basis: CallInfoViewControllerInput) -> MockCallInfoViewControllerInput {
            guard let wert = basis as? MockCallInfoViewControllerInput else {
                XCTFail("Vorlage ist kein Mock")
                return MockCallInfoViewControllerInput(
                    allowPresentationModeUpdates: false,
                    videoGridPresentationMode: .allVideoStreams,
                    videoPlaceholderState: .hidden,
                    permissions: CallPermissions(),
                    degradationState: .none,
                    accessoryType: .none,
                    canToggleMediaType: true,
                    isMuted: false,
                    callState: CallStateMock.ongoing,
                    mediaState: .notSendingVideo(speakerState: .deselectedCanBeToggled),
                    state: .established(duration: 10),
                    isConstantBitRate: false,
                    title: "Sarah Miller",
                    isVideoCall: false,
                    disableIdleTimer: false,
                    cameraType: .front,
                    networkQuality: .normal,
                    userEnabledCBR: false,
                    isForcedCBR: false,
                    classification: .none
                )
            }
            return wert
        }

        var kamerasAus = eingabe(fixture.oneToOneVideoEstablished)
        kamerasAus.mediaState = .notSendingVideo(speakerState: .deselectedCanBeToggled)
        kamerasAus.isVideoCall = true
        kamerasAus.isOneOnOneConversation = true
        var stumm = eingabe(fixture.oneToOneVideoEstablished)
        stumm.isMuted = true
        var lautsprecher = eingabe(fixture.oneToOneVideoEstablished)
        lautsprecher.mediaState = .sendingVideo(speakerState: .selectedCanBeToggled)

        let overlay: [(String, CallInfoViewControllerInput)] = [
            ("video-an", fixture.oneToOneVideoEstablished),
            ("video-kameras-aus", kamerasAus),
            ("stumm", stumm),
            ("lautsprecher", lautsprecher),
            ("kontrolle-klingeln", fixture.oneToOneIncomingAudioRinging),
            ("kontrolle-ausgehend", fixture.oneToOneOutgoingAudioRinging),
            ("kontrolle-audio", fixture.oneToOneAudioEstablished)
        ]
        for (name, konfiguration) in overlay {
            let controller = CallInfoRootViewController(
                configuration: konfiguration,
                selfUser: selfUser,
                userSession: UserSessionMock()
            )
            let fenster = try speichereGlasBildschirm(controller, name: "\(prefix)-\(geraet)-\(name)")
            if let leiste = ersteAnsicht(CallActionsView.self, in: controller.view) {
                try speichereAnsicht(leiste, name: "\(prefix)-\(geraet)-nah-\(name)", scale: 3)
            }
            fenster.isHidden = true
            fenster.rootViewController = nil
        }

        let dreier = CallParticipantsListHelper.participants(
            count: 3,
            videoState: .started,
            microphoneState: .unmuted,
            mockUsers: SwiftMockLoader.mockUsers()
        )
        var gruppeAus = eingabe(fixture.oneToOneVideoEstablished)
        gruppeAus.isOneOnOneConversation = false
        gruppeAus.isVideoCall = true
        gruppeAus.mediaState = .notSendingVideo(speakerState: .deselectedCanBeToggled)
        gruppeAus.title = "Gruppe"
        var gruppeAn = gruppeAus
        gruppeAn.mediaState = .sendingVideo(speakerState: .deselectedCanBeToggled)

        let blaetter: [(String, MockCallInfoViewControllerInput, Bool)] = [
            ("blatt-video-an", eingabe(fixture.oneToOneVideoEstablished), false),
            ("blatt-video-kameras-aus", kamerasAus, false),
            ("blatt-stumm", stumm, false),
            ("blatt-lautsprecher", lautsprecher, false),
            ("gruppe-zu", gruppeAus, false),
            ("gruppe-auf", gruppeAus, true),
            ("gruppe-kamera", gruppeAn, false)
        ]
        for (name, konfiguration, offen) in blaetter {
            try speichereGlasBlatt(
                konfiguration,
                teilnehmer: dreier,
                selfUser: selfUser,
                name: "\(prefix)-\(geraet)-\(name)",
                nahName: "\(prefix)-\(geraet)-nah-\(name)",
                aufgeklappt: offen
            )
        }
    }

    /// SE 375, iPhone 17 402, Pro Max 440, sonst iPad.
    private func glasleisteGeraet() -> String {
        if UIDevice.current.userInterfaceIdiom == .pad { return "ipad" }
        let breite = min(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
        if abs(breite - 375) < 1 { return "se" }
        if abs(breite - 402) < 1 { return "iphone17" }
        if abs(breite - 440) < 1 { return "promax" }
        return "w\(Int(breite))"
    }

    /// Video-Ersatzfarbe, damit die Leiste über einem Bild liegt und kein Test-Schwarz aufmalt.
    private var videoErsatz: UIColor {
        UIColor(red: 58 / 255, green: 110 / 255, blue: 165 / 255, alpha: 1)
    }

    @MainActor
    private func speichereGlasBildschirm(_ controller: UIViewController, name: String) throws -> UIWindow {
        let size = UIScreen.main.bounds.size
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: size))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.backgroundColor = videoErsatz
        fenster.rootViewController = controller
        fenster.isHidden = false
        controller.view.frame = fenster.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        controller.view.layoutIfNeeded()
        quallenAnhalten(controller.view)
        controller.view.layoutIfNeeded()
        fenster.makeKeyAndVisible()
        try speichereAnsicht(fenster, name: name, scale: UIScreen.main.scale)
        return fenster
    }

    /// Unteres Blatt wie in der App: `CallingActionsInfoViewController` über dem Video-Ersatz, ohne aufgemalten Balken.
    @MainActor
    private func speichereGlasBlatt(
        _ eingabe: MockCallInfoViewControllerInput,
        teilnehmer: CallParticipantsList,
        selfUser: UserType,
        name: String,
        nahName: String,
        aufgeklappt: Bool
    ) throws {
        let size = UIScreen.main.bounds.size
        let host = UIViewController()
        let fenster = UIWindow(frame: CGRect(origin: .zero, size: size))
        fenster.overrideUserInterfaceStyle = .dark
        fenster.backgroundColor = videoErsatz
        fenster.rootViewController = host
        host.view.backgroundColor = videoErsatz
        let info = CallingActionsInfoViewController(participants: teilnehmer, selfUser: selfUser)
        host.addChild(info)
        host.view.addSubview(info.view)
        info.didMove(toParent: host)
        fenster.isHidden = false
        fenster.makeKeyAndVisible()
        info.view.frame = host.view.bounds
        info.view.setNeedsLayout()
        info.view.layoutIfNeeded()
        info.view.subviews.forEach { versteckeSicherheitsbanner($0) }
        info.actionsView.update(with: eingabe)
        info.updateActionViewHeight()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        info.view.layoutIfNeeded()
        let streifen = max(info.actionsViewHeightConstraint.constant, 128)
        let liste = 42 + 56 * CGFloat(teilnehmer.count) + 24
        let hoehe = aufgeklappt ? min(size.height * 0.7, streifen + liste) : streifen
        info.view.frame = CGRect(x: 0, y: size.height - hoehe, width: size.width, height: hoehe)
        info.view.setNeedsLayout()
        info.view.layoutIfNeeded()
        try speichereAnsicht(fenster, name: name, scale: UIScreen.main.scale)
        try speichereAnsicht(info.actionsView, name: nahName, scale: 3)
        fenster.isHidden = true
        fenster.rootViewController = nil
    }

    private func versteckeSicherheitsbanner(_ view: UIView) {
        if view is SecurityLevelView { view.isHidden = true }
        view.subviews.forEach { versteckeSicherheitsbanner($0) }
    }
}
