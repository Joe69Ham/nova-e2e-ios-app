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

    public static let pageTitle = adaptive(light: 0x24292E, dark: 0xF3F5F7)
    public static let foreground = adaptive(light: 0x24292E, dark: 0xEEF1F4)

    public static func secondaryForeground(darkAlpha: CGFloat) -> UIColor {
        adaptive(light: 0x424A52, dark: 0xDEE4EA, darkAlpha: darkAlpha)
    }

    public static func glass(alpha: CGFloat) -> UIColor {
        UIColor { traits in
            UIColor(white: traits.userInterfaceStyle == .dark ? 1 : 0, alpha: alpha)
        }
    }

    public static func adaptive(
        light: UInt32,
        dark: UInt32,
        lightAlpha: CGFloat = 1,
        darkAlpha: CGFloat = 1
    ) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(novaHex: dark, alpha: darkAlpha)
                : UIColor(novaHex: light, alpha: lightAlpha)
        }
    }

    /// `--accent-color` / `--novae2e-accent`
    public static let accent = adaptive(light: 0x485460, dark: 0xDFE4E9)
    /// `--accent-color-400`
    public static let accent400 = adaptive(light: 0x485460, dark: 0xA3ACB5)
    /// `--accent-color-800`
    public static let accent800 = adaptive(light: 0xDDE3E9, dark: 0x3D444B)
    /// `--accent-color-900`
    public static let accent900 = adaptive(light: 0xFFFFFF, dark: 0x24292E)
    static let ownBubbleSecondary = adaptive(light: 0xE4E9EE, dark: 0x24292E)
    /// `--accent-color-highlight: rgba(217, 222, 227, 0.14)`
    public static let accentHighlight = adaptive(light: 0x485460, dark: 0xD9DEE3, lightAlpha: 0.14, darkAlpha: 0.14)
    /// `--accent-color-self-mention: rgba(217, 222, 227, 0.16)`
    public static let accentSelfMention = adaptive(light: 0x485460, dark: 0xD9DEE3, lightAlpha: 0.16, darkAlpha: 0.16)

    /// Hinweis „immer Ende-zu-Ende verschlüsselt“: die Web-App zeigt ihn silbern statt grün
    /// (`--green-color`, `--green-background`). Mit `false` wieder Wire-Grün.
    public static let useWebSecurityColors = true
    /// `--green-color: #e6e9ec`
    public static let securityText = adaptive(light: 0x313940, dark: 0xE6E9EC)
    /// `--green-background: rgba(255, 255, 255, 0.035)`
    public static let securityBackground = glass(alpha: 0.035)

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

public extension UIView {

    /// Re-resolves colors stored as CGColor when the view's interface style changes.
    func updateNovaLayerColors(_ update: @escaping (UITraitCollection) -> Void) {
        update(traitCollection)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: UIView, _) in
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            update(view.traitCollection)
            CATransaction.commit()
        }
    }

}
