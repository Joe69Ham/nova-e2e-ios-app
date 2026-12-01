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
}
