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

/// Nova E2E: runde Glas-Knöpfe der Chat-Kopfzeile wie in der Web-Vorschau (Glas wie `.nova-pearl`:
/// Rand Weiß .16, radial Weiß .24 → .03, Symbol #eef1f4). Schalter `isEnabled` (false = Wire-Anrufknopf).
enum NovaChatHeader {

    static let isEnabled = true
    static let size: CGFloat = 36

    static func makeButton(symbol: String, label: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .custom)
        NovaGlass.stylePearl(button, size: size)
        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        button.setImage(UIImage(systemName: symbol, withConfiguration: config), for: .normal)
        button.accessibilityLabel = label
        button.showsLargeContentViewer = true
        button.largeContentTitle = label
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }
}
