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

import WireSyncEngine

// The ouput actions a `CallInfoViewController` can perform.
enum CallAction {
    case toggleMuteState
    case toggleVideoState
    case alertVideoUnavailable
    case toggleSpeakerState
    case continueDegradedCall
    case acceptCall
    /// Nova E2E (Variante D): eingehenden Videoanruf „Nur Audio“ annehmen – Kamera bleibt aus
    case acceptCallAudioOnly
    case acceptDegradedCall
    case terminateCall
    /// Nova E2E (Variante D, Joe 01.12.2026): eingehenden Anruf ablehnen und eine Schnellantwort senden
    case declineWithMessage
    case terminateDegradedCall
    case flipCamera
    case minimizeOverlay
    case showParticipantsList
    case updateVideoGridPresentationMode(_ mode: VideoGridPresentationMode)
}
