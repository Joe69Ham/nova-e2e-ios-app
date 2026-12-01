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

extension IconLabelButton {

    convenience init(callActionIcon: CallActionIconType, iconSize: StyleKitIcon.Size = .tiny) {
        self.init(input: callActionIcon, iconSize: iconSize)
    }

    static func speaker() -> IconLabelButton {
        .init(callActionIcon: .speaker)
    }

    static func microphone() -> IconLabelButton {
        .init(callActionIcon: .microphone)
    }

    static func camera() -> IconLabelButton {
        .init(callActionIcon: .camera)
    }

    static func flipCamera() -> IconLabelButton {
        .init(callActionIcon: .flipCamera)
    }

    static func endCall() -> IconLabelButton {
        let button = IconLabelButton(callActionIcon: .endCall, iconSize: .small)
        button.glassTone = .decline
        return button
    }

    /// Variante D: „Nachricht“ – Sprechblase (SF Symbol), Glas wie die übrigen Knöpfe.
    static func declineWithMessage() -> IconLabelButton {
        let button = IconLabelButton(callActionIcon: .declineWithMessage, iconSize: .small)
        let bubble = UIImage(systemName: "message", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium))
        button.iconButton.setImage(bubble?.withTintColor(.white, renderingMode: .alwaysOriginal), for: .normal)
        button.iconButton.setImage(bubble?.withTintColor(.white, renderingMode: .alwaysOriginal), for: .highlighted)
        return button
    }

    static func acceptCall() -> IconLabelButton {
        let button = IconLabelButton(callActionIcon: .pickUp, iconSize: .small)
        button.iconButton.setIcon(.phone, size: .small, for: .normal)
        button.iconButton.setIcon(.phone, size: .small, for: .selected)
        button.glassTone = .accept
        return button
    }

}

extension CallingActionButton {

    convenience init(callingActionIcon: CallActionIconType) {
        self.init(input: callingActionIcon)
    }

    static func speakerButton() -> CallingActionButton {
        .init(callActionIcon: .speaker)
    }

    static func microphoneButton() -> CallingActionButton {
        .init(callActionIcon: .microphone)
    }

    static func cameraButton() -> CallingActionButton {
        .init(callActionIcon: .camera)
    }

    static func flipCameraButton() -> CallingActionButton {
        .init(callActionIcon: .flipCamera)
    }

}

extension EndCallButton {
    static func endCallButton() -> EndCallButton {
        .init(callActionIcon: .endCall)
    }

    static func bigEndCallButton() -> EndCallButton {
        .init(callActionIcon: .endCall, iconSize: .medium)
    }
}

extension PickUpButton {
    static func bigPickUpButton() -> PickUpButton {
        .init(callActionIcon: .pickUp, iconSize: .medium)
    }
}
