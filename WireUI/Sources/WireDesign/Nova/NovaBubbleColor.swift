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

/// Nova E2E: Sprechblasen als dezentes, halbdurchsichtiges Glas (Joe, Build-10-Feedback: „Blasen viel leichter …
/// Quallen-Hintergrund scheint durch. Blasenfarbe in den Einstellungen wählbar“).
///
/// Andere: Weiß 8 % mit Rand Weiß 11 % (wie die Web-Blasen, `novae2e-bubbles.less`). Eigene: die gewählte Farbe als
/// Tönung mit Rand. Standard „Silber“ entspricht der Web-Blase (rgba(236,240,244,.28 → .12)).
/// Die Wahl gilt nur auf diesem Gerät (`UserDefaults`), nichts verlässt das Gerät.
public enum NovaBubbleColor: String, CaseIterable {

    case silber
    case blau
    case tuerkis
    case violett
    case gruen
    case rose
    case gold

    public static let isEnabled = true
    public static let defaultsKey = "nova.chat.bubbleColor"
    public static let bubblesKey = "nova.chat.bubbles"

    /// Schalter „Blasen“ in Chat-Darstellung (Joe, 16.11.2026): Standard AUS. Aus = Nachrichten ohne Blasen wie im Web
    /// (eigene rechts, andere links, kein Hintergrund, kein Rand); an = Glas-Blasen in der gewählten Farbe.
    public static var bubblesOn: Bool {
        get { UserDefaults.standard.object(forKey: bubblesKey) as? Bool ?? false }
        set {
            UserDefaults.standard.set(newValue, forKey: bubblesKey)
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }
    /// wird gesendet, wenn die Farbe gewechselt wurde
    public static let didChange = Notification.Name("NovaBubbleColorDidChange")

    public static var current: NovaBubbleColor {
        get {
            UserDefaults.standard.string(forKey: defaultsKey).flatMap(NovaBubbleColor.init(rawValue:)) ?? .silber
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }

    public var title: String {
        switch self {
        case .silber: "Silber"
        case .blau: "Blau"
        case .tuerkis: "Türkis"
        case .violett: "Violett"
        case .gruen: "Grün"
        case .rose: "Rosé"
        case .gold: "Gold"
        }
    }

    /// volle Farbe (für die Auswahl in den Einstellungen)
    public var swatch: UIColor {
        switch self {
        case .silber: UIColor(red: 236 / 255, green: 240 / 255, blue: 244 / 255, alpha: 1)
        case .blau: UIColor(red: 56 / 255, green: 189 / 255, blue: 248 / 255, alpha: 1)
        case .tuerkis: UIColor(red: 45 / 255, green: 212 / 255, blue: 191 / 255, alpha: 1)
        case .violett: UIColor(red: 167 / 255, green: 139 / 255, blue: 250 / 255, alpha: 1)
        case .gruen: UIColor(red: 74 / 255, green: 222 / 255, blue: 128 / 255, alpha: 1)
        case .rose: UIColor(red: 244 / 255, green: 114 / 255, blue: 182 / 255, alpha: 1)
        case .gold: UIColor(red: 251 / 255, green: 191 / 255, blue: 36 / 255, alpha: 1)
        }
    }

    /// Füllung der eigenen Blase (halbdurchsichtig; ohne Blasen durchsichtig)
    public var ownFill: UIColor {
        guard Self.bubblesOn else { return .clear }
        return swatch.withAlphaComponent(self == .silber ? 0.2 : 0.24)
    }

    /// Rand der eigenen Blase
    public var ownBorder: UIColor {
        guard Self.bubblesOn else { return .clear }
        return swatch.withAlphaComponent(self == .silber ? 0.22 : 0.4)
    }

    /// Vorschau-Farbe in der Auswahl (immer sichtbar)
    public var swatchFill: UIColor { swatch.withAlphaComponent(self == .silber ? 0.2 : 0.24) }
    public var swatchBorder: UIColor { swatch.withAlphaComponent(self == .silber ? 0.22 : 0.4) }

    public static var othersFill: UIColor { bubblesOn ? NovaWebColors.glass(alpha: 0.08) : .clear }
    public static var othersBorder: UIColor { bubblesOn ? NovaWebColors.glass(alpha: 0.11) : .clear }
}
