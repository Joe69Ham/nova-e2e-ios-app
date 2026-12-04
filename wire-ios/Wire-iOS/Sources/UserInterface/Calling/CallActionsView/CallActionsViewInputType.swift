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

import Foundation
import WireSyncEngine

// This protocol describes the input for a `CallActionsView`.
protocol CallActionsViewInputType: CallTypeProvider {
    var canToggleMediaType: Bool { get }
    var isMuted: Bool { get }
    var mediaState: MediaState { get }
    var permissions: CallPermissionsConfiguration { get }
    var cameraType: CaptureDevice { get }
    var callState: CallStateExtending { get }
    var videoGridPresentationMode: VideoGridPresentationMode { get }
    var allowPresentationModeUpdates: Bool { get }
    /// Konversationstyp `.oneOnOne`. Eine Gruppe bleibt falsch, auch mit nur zwei Teilnehmern.
    var isOneOnOneConversation: Bool { get }
}

extension CallActionsViewInputType {
    /// Ohne eigene Angabe keine 1:1-Unterhaltung. Die Video-Reihenfolge hängt nicht an der Teilnehmerzahl.
    var isOneOnOneConversation: Bool { false }

    /// Stumm · Kamera · Wechseln · Lautsprecher · Auflegen.
    /// Nur 1:1-Unterhaltung, Video und Oberfläche `.established`.
    /// `.establishedDataChannel` ist `callState.isConnected`, die Oberfläche zeigt dann aber „verbindet“ (`.connecting`).
    var novaUsesOngoingOneToOneVideoOrder: Bool {
        guard isVideoCall, isOneOnOneConversation else { return false }
        guard let configuration = self as? CallInfoViewControllerInput else { return false }
        if case .established = configuration.state { return true }
        return false
    }

    var appearance: CallActionAppearance {
        guard CallingConfiguration.config.isAudioCallColorSchemable else {
            return .dark(blurred: true)
        }

        switch isVideoCall {
        case true: return .dark(blurred: true)
        case false: return .light
        }
    }
}
