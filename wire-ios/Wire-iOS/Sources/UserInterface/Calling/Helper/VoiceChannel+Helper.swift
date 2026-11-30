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

extension VoiceChannel {

    func toggleMuteState(userSession: ZMUserSession) {
        let toggled = !muted
        mute(toggled, userSession: userSession)
    }

    func getSecondParticipant() -> ZMUser? {
        guard let participants = conversation?.participants as? [ZMUser] else { return nil }
        if case .incoming = state, let initiator = initiator as? ZMUser {
            return initiator
        }
        let selfUserID = ZMUser.selfUser()?.remoteIdentifier
        return participants.first(where: { $0.remoteIdentifier != selfUserID })
    }

    var isGroupCall: Bool {
        conversation?.conversationType == .group
    }

    /// Other person of a 1:1 audio call. Nil for groups, video, and when the conversation has no counterpart.
    /// Outgoing calls often have no call-center initiator yet (`accessoryType == .none`); the conversation still knows who was called.
    var audioOneOnOneCounterpart: UserType? {
        guard !internalIsVideoCall else { return nil }
        guard conversation?.conversationType == .oneOnOne else { return nil }
        if let connected = conversation?.connectedUser, !connected.isSelfUser {
            return connected
        }
        return conversation?.localParticipants.first { !$0.isSelfUser }
    }

    /// Nova E2E (30.11., Joe): Gegenüber im 1:1-Videoanruf, solange die Verbindung nicht steht oder vom Gegenüber kein
    /// Video kommt. Dann zeigt der Anrufbildschirm den großen Profilbild-Kreis wie beim Audioanruf; die Kamera bleibt
    /// bis zur Verbindung aus.
    var novaVideoHeroUser: UserType? {
        guard internalIsVideoCall else { return nil }
        // Kreis, solange die Verbindung nicht steht oder das Gegenüber kein Video sendet (Joe 30.11.).
        let selfID = ZMUser.selfUser()?.remoteIdentifier
        let remoteSendsVideo = participants.any { $0.user.remoteIdentifier != selfID && $0.state.isSendingVideo }
        guard isNovaVideoNotYetConnected || !remoteSendsVideo else { return nil }
        guard conversation?.conversationType == .oneOnOne else { return nil }
        if let connected = conversation?.connectedUser, !connected.isSelfUser {
            return connected
        }
        return conversation?.localParticipants.first { !$0.isSelfUser }
    }

    /// In-app audio screen (photo, encryption line, glass buttons). Groups and video stay on the bottom sheet.
    var usesAudioOneOnOneCallScreen: Bool {
        guard conversation?.conversationType == .oneOnOne else { return false }
        return !internalIsVideoCall
    }
}
