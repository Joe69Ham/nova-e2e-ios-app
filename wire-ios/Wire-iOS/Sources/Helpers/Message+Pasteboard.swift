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

import FLAnimatedImage
import UIKit
import WireDataModel

extension ZMConversationMessage {

    func copy(in pasteboard: UIPasteboard) {
        if isText {
            if let text = textMessageData?.messageText, !text.isEmpty {
                pasteboard.string = text
            }
        } else if isImage, let imageData = imageMessageData?.imageData {

            let mediaAsset: MediaAsset? = if imageMessageData?.isAnimatedGIF == true {
                FLAnimatedImage(animatedGIFData: imageData)
            } else {
                UIImage(data: imageData)
            }

            UIPasteboard.general.setMediaAsset(mediaAsset)
        } else if isLocation, let location = locationMessageData {
            // Nova E2E (Joe, Build-13-Test): Koordinaten als Text „48.137154, 11.576124“ – direkt in Karten-Suche
            // einfügbar. Standort-Nachrichten haben seit Build 13 keinen Ortsnamen mehr.
            pasteboard.string = NovaLocationText.coordinates(
                latitude: Double(location.latitude),
                longitude: Double(location.longitude)
            )
        }
    }

}

/// Nova E2E: einheitliches Koordinaten-Format (Punkt als Dezimaltrenner, 6 Nachkommastellen, unabhängig von der Sprache)
enum NovaLocationText {
    static func coordinates(latitude: Double, longitude: Double) -> String {
        let posix = Locale(identifier: "en_US_POSIX")
        return String(format: "%.6f, %.6f", locale: posix, latitude, longitude)
    }
}
