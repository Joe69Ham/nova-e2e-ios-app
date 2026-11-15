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
import WireFoundation

/// Nova E2E: Farben aus der Web-App (`src/style/foundation/novae2e.less`, Block „nova-silber“, Joe 14.11.2026).
///
/// In der Web-App ist der Akzent der App und jeder Profilfarbe Silber; Rot bleibt nur für Auflegen und Warnungen.
/// Mit `useWebAccent = false` gelten wieder die Wire-Akzentfarben (abgeschaltet, nicht gelöscht).
public enum NovaWebColors {

    public static let useWebAccent = true

    /// `--accent-color` / `--novae2e-accent`
    public static let accent = UIColor(novaHex: 0xDFE4E9)
    /// `--accent-color-400`
    public static let accent400 = UIColor(novaHex: 0xA3ACB5)
    /// `--accent-color-800`
    public static let accent800 = UIColor(novaHex: 0x3D444B)
    /// `--accent-color-900`
    public static let accent900 = UIColor(novaHex: 0x24292E)
    /// `--accent-color-highlight: rgba(217, 222, 227, 0.14)`
    public static let accentHighlight = UIColor(novaHex: 0xD9DEE3, alpha: 0.14)
    /// `--accent-color-self-mention: rgba(217, 222, 227, 0.16)`
    public static let accentSelfMention = UIColor(novaHex: 0xD9DEE3, alpha: 0.16)

    /// Hinweis „immer Ende-zu-Ende verschlüsselt“: die Web-App zeigt ihn silbern statt grün
    /// (`--green-color`, `--green-background`). Mit `false` wieder Wire-Grün.
    public static let useWebSecurityColors = true
    /// `--green-color: #e6e9ec`
    public static let securityText = UIColor(novaHex: 0xE6E9EC)
    /// `--green-background: rgba(255, 255, 255, 0.035)`
    public static let securityBackground = UIColor(novaHex: 0xFFFFFF, alpha: 0.035)

    /// Profilfarben der Web-App (Joe, 14.11.2026; novae2e.less `--nova-profile-*`, User.ts `ACCENT_COLOR`):
    /// fünf Töne der Silberwelt statt der Wire-Farben. Reihenfolge wie im Web-Auswahlfeld. Lila bietet das Web nicht an.
    /// Mit `false` wieder die Wire-Profilfarben (abgeschaltet, nicht gelöscht).
    public static let useWebProfileColors = true

    /// Platin, Silber, Champagner, Titan, Graphit
    public static let profileColorOrder: [WireAccentColor] = [.turquoise, .blue, .amber, .red, .green]

    public static func profileColor(_ accentColor: WireAccentColor) -> UIColor? {
        switch accentColor {
        case .turquoise: UIColor(novaHex: 0xEEF1F4) // --nova-profile-platin
        case .blue: UIColor(novaHex: 0xC4CBD2) // --nova-profile-silber
        case .amber: UIColor(novaHex: 0xDCCAA6) // --nova-profile-champagner
        case .red: UIColor(novaHex: 0x9C9A94) // --nova-profile-titan
        case .green: UIColor(novaHex: 0x6F777F) // --nova-profile-graphit
        case .purple: nil
        }
    }

}

extension UIColor {

    convenience init(novaHex hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

}
