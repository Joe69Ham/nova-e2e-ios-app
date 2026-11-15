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
