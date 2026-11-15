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

/// Nova E2E: Abzeichen neben dem Namen eines Kontos, das die Konfiguration als Admin markiert – wie in der Web-App
/// (`components/NovaAdminBadge/NovaAdminBadge.tsx`, `brand/source/badge/nova-admin-badge.svg`): Rosette `#dfe4e9`,
/// darin ein Haken `#05070a`, Strichstärke 1,5, Ansichtsfeld 16 × 16. Text: „Nova E²E Admin“.
public enum NovaAdminBadge {

    /// Rosette (SVG-Pfad aus der Web-App in absolute Punkte umgerechnet)
    private static let rosette: [CGPoint] = [
        (8, 1.1), (9.75, 2.35), (11.9, 2.25), (12.5, 4.3), (14.25, 5.55), (13.5, 7.6), (14.25, 9.65), (12.5, 10.9),
        (11.9, 12.95), (9.75, 12.85), (8, 14.1), (6.25, 12.85), (4.1, 12.95), (3.5, 10.9), (1.75, 9.65), (2.5, 7.6),
        (1.75, 5.55), (3.5, 4.3), (4.1, 2.25), (6.25, 2.35)
    ].map { CGPoint(x: $0.0, y: $0.1) }

    /// Haken `M5.5 7.8 l1.7 1.7 3.3-3.5`
    private static let haken: [CGPoint] = [CGPoint(x: 5.5, y: 7.8), CGPoint(x: 7.2, y: 9.5), CGPoint(x: 10.5, y: 6.0)]

    /// Das Abzeichen als Bild in der gewünschten Kantenlänge (Web: 16 pt).
    public static func image(size: CGFloat = 16) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { context in
            let cg = context.cgContext
            cg.scaleBy(x: size / 16, y: size / 16)

            let form = UIBezierPath()
            form.move(to: rosette[0])
            rosette.dropFirst().forEach { form.addLine(to: $0) }
            form.close()
            UIColor(novaHex: 0xDFE4E9).setFill()
            form.fill()

            let strich = UIBezierPath()
            strich.move(to: haken[0])
            haken.dropFirst().forEach { strich.addLine(to: $0) }
            strich.lineWidth = 1.5
            strich.lineCapStyle = .round
            strich.lineJoinStyle = .round
            UIColor(novaHex: 0x05070A).setStroke()
            strich.stroke()
        }
    }

    /// Als einzelner Anhang (für Titel, die Symbole als `NSTextAttachment` sammeln)
    public static func textAttachment(for font: UIFont, size: CGFloat = 16) -> NSTextAttachment {
        let anhang = NSTextAttachment()
        anhang.image = image(size: size)
        anhang.bounds = CGRect(x: 0, y: (font.capHeight - size) / 2, width: size, height: size)
        return anhang
    }

    /// Als Textanhang hinter einem Namen, vertikal auf die Schrift zentriert (Web: `margin-left: 6px`).
    public static func attachment(for font: UIFont, size: CGFloat = 16) -> NSAttributedString {
        let anhang = NSTextAttachment()
        anhang.image = image(size: size)
        anhang.bounds = CGRect(x: 0, y: (font.capHeight - size) / 2, width: size, height: size)
        let ergebnis = NSMutableAttributedString(string: " ")
        ergebnis.addAttribute(.kern, value: 2, range: NSRange(location: 0, length: 1))
        ergebnis.append(NSAttributedString(attachment: anhang))
        return ergebnis
    }

}
