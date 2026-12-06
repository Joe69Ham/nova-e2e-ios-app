//
// Wire
// Copyright (C) 2026 Wire Swiss GmbH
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
import WireCommonComponents
import WireDesign

class CallingActionButton: IconLabelButton {

    override init(input: IconLabelButtonInput, iconSize: StyleKitIcon.Size = NovaCallGlyph.leistenGroesse) {
        super.init(input: input)

        subtitleTransformLabel.text = input.label
        subtitleTransformLabel.textTransform = .none // Variante D: Beschriftung wie geschrieben
        titleLabel?.font = UIFont.systemFont(ofSize: 12)
        subtitleTransformLabel.font = titleLabel?.font
        iconButton.setIcon(input.icon(forState: .normal), size: iconSize, for: .normal)
        iconButton.setIcon(input.icon(forState: .selected), size: iconSize, for: .selected)
        if let type = input as? CallActionIconType {
            NovaCallGlyph.apply(type, to: iconButton, pointSize: iconSize.rawValue)
        }
    }

    override func apply(_ configuration: CallActionAppearance) {
        // Variante D: gleiche Glasknöpfe wie der Audio-Bildschirm (aktiv = weiß), statt Wire-Grau.
        super.apply(configuration)
    }

}

final class EndCallButton: CallingActionButton {

    override init(input: IconLabelButtonInput, iconSize: StyleKitIcon.Size = NovaCallGlyph.leistenGroesse) {
        super.init(input: input, iconSize: iconSize)
        // Joe 03.12.: dasselbe Glas wie die übrigen Knöpfe, nur rot getönt.
        glassTone = .decline
    }
}

final class PickUpButton: CallingActionButton {

    override init(input: IconLabelButtonInput, iconSize: StyleKitIcon.Size = NovaCallGlyph.leistenGroesse) {
        super.init(input: input, iconSize: iconSize)
        glassTone = .accept
    }
}
