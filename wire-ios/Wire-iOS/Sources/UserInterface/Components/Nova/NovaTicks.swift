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

/// Nova E2E (Joe, 16.11.2026): Lesestatus wie WhatsApp statt Auge – 1 grauer Haken = gesendet, 2 graue = zugestellt,
/// 2 blaue = gelesen (Nova-Blau aus dem App-Icon D). Ist die Lesebestätigung beim Empfänger aus, bleibt es bei 2 grauen.
enum NovaTicks {

    static let isEnabled = true

    /// Nova-Blau: Mitte des Blau-Schimmers von Icon D (#22d3ee → #3b82f6)
    static let readColor = NovaWebColors.adaptive(light: 0x005B88, dark: 0x2EABF2)
    static let greyColor = NovaWebColors.adaptive(light: 0x424A52, dark: 0xFFFFFF, darkAlpha: 0.55)

    /// Ein oder zwei Haken (13 × 13 pt, passt in die bisherige Statusfläche)
    static func image(count: Int, color: UIColor) -> UIImage {
        let groesse = CGSize(width: 13, height: 13)
        return UIGraphicsImageRenderer(size: groesse).image { _ in
            color.setStroke()
            func haken(versatz: CGFloat) {
                let pfad = UIBezierPath()
                pfad.move(to: CGPoint(x: 0.8 + versatz, y: 7.2))
                pfad.addLine(to: CGPoint(x: 3.6 + versatz, y: 10.0))
                pfad.addLine(to: CGPoint(x: 9.0 + versatz, y: 3.4))
                pfad.lineWidth = 1.5
                pfad.lineCapStyle = .round
                pfad.lineJoinStyle = .round
                pfad.stroke()
            }
            if count >= 2 {
                haken(versatz: 0)
                haken(versatz: 3.4)
            } else {
                haken(versatz: 1.7)
            }
        }.withRenderingMode(.alwaysOriginal)
    }
}
