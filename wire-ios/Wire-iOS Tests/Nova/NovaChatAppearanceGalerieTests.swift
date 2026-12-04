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

/// Nova E2E: Galerie „Chat-Darstellung“ als PNG für Vorher-/Nachher-Fotos (CLAUDE.md Regel 7).
/// Kein Vergleichstest – schreibt nur Bilder, ohne Snapshot-Referenzen.
/// Ausgabeordner: Umgebungsvariable NOVA_GALERIE (über TEST_RUNNER_NOVA_GALERIE), sonst NSTemporaryDirectory().
///
/// Fester Zustand, damit beide Läufe dieselbe Schalterstellung zeigen: Blasen an
/// (sonst fehlt die Farbliste), Farbe Silber, Quallen an.
/// Die Optionen-Zeile mit der Abschnittsüberschrift „Darstellung“ hängt am ganzen
/// Einstellungen-Stapel und wird hier nicht fotografiert. Ihr Zeilentitel ist derselbe
/// Schlüssel wie der Titel in der Navigationsleiste (`nova.settings.chat_appearance.title`).
final class NovaChatAppearanceGalerieTests: XCTestCase {

    private var ausgabe: URL {
        let pfad = ProcessInfo.processInfo.environment["NOVA_GALERIE"] ?? NSTemporaryDirectory()
        let url = URL(fileURLWithPath: pfad, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @MainActor
    func testGalerieChatDarstellung() throws {
        UIView.setAnimationsEnabled(false)
        NovaBubbleColor.bubblesOn = true
        NovaBubbleColor.current = .silber
        NovaChatListJellies.isOn = true
        try speichere(stil: .light, name: "chat-darstellung-hell.png")
        try speichere(stil: .dark, name: "chat-darstellung-dunkel.png")
    }

    /// Gerät, auf dem der Test läuft, in voller Bildschirmgröße, hell oder dunkel.
    @MainActor
    private func speichere(stil: UIUserInterfaceStyle, name: String) throws {
        let size = UIScreen.main.bounds.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale

        let bildschirm = NovaChatAppearanceViewController()
        bildschirm.overrideUserInterfaceStyle = stil
        let navigation = UINavigationController(rootViewController: bildschirm)
        navigation.overrideUserInterfaceStyle = stil

        let fenster = UIWindow(frame: CGRect(origin: .zero, size: size))
        fenster.overrideUserInterfaceStyle = stil
        fenster.rootViewController = navigation
        fenster.isHidden = false
        fenster.makeKeyAndVisible()

        navigation.view.frame = fenster.bounds
        navigation.view.setNeedsLayout()
        navigation.view.layoutIfNeeded()
        bildschirm.view.setNeedsLayout()
        bildschirm.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        bildschirm.tableView.reloadData()
        bildschirm.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        // drawHierarchy liefert im Test-Host leere Bilder – die Ebenen direkt zeichnen.
        let bild = UIGraphicsImageRenderer(size: size, format: format).image { context in
            fenster.layer.render(in: context.cgContext)
        }
        let datei = ausgabe.appendingPathComponent(name)
        try XCTUnwrap(bild.pngData()).write(to: datei)
        print("NOVA-GALERIE \(datei.path)")
        fenster.isHidden = true
        fenster.rootViewController = nil
    }
}
