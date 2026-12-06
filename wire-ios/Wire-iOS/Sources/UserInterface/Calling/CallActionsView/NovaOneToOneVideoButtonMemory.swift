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

/// Fakten eines Anrufs für die 1:1-Video-Knopfreihe. Nicht die Hauptansicht.
struct NovaOneToOneVideoFacts: Equatable {
    var conversationID: UUID?
    var instanceStartedAt: Date?
    var isOneOnOne: Bool
    var isEstablished: Bool
    var startedAsVideo: Bool
    var cameraSending: Bool
}

/// Tests und der Mock liefern die Fakten selbst. Produktion liest sie vom Anruf.
protocol NovaOneToOneVideoFactSource: AnyObject {
    var novaOneToOneVideoFacts: NovaOneToOneVideoFacts { get }
}

extension VoiceChannel {

    /// Snapshot-`isVideoCall` bleibt für die ganze Anrufinstanz stehen. Die Kamera zählt nur,
    /// wenn sie wirklich sendet, nicht bei Bildschirmfreigabe.
    func novaOneToOneVideoFacts() -> NovaOneToOneVideoFacts {
        if let source = self as? NovaOneToOneVideoFactSource {
            return source.novaOneToOneVideoFacts
        }
        let established: Bool
        if case .established = state {
            established = true
        } else {
            established = false
        }
        let remoteCamera = participants.contains { $0.state.videoState?.novaSendsCamera == true }
        let startedAt: Date? = {
            guard let conversation, let id = conversation.avsIdentifier else { return nil }
            return conversation.managedObjectContext?.zm_callCenter?.novaCreatedAt(for: id)
        }()
        return NovaOneToOneVideoFacts(
            conversationID: conversation?.remoteIdentifier,
            instanceStartedAt: startedAt,
            isOneOnOne: conversation?.conversationType == .oneOnOne,
            isEstablished: established,
            startedAsVideo: isVideoCall,
            cameraSending: videoState.novaSendsCamera || remoteCamera
        )
    }
}

/// Merker „dieser 1:1-Anruf hatte schon Video“, nur für die Knopfreihe.
/// Schlüssel ist Unterhaltung plus Startzeit der Anrufinstanz (`novaCreatedAt`, fällt mit dem Snapshot weg).
/// Eine neue Instanz liest den alten Merker nicht. Kein Wert gilt über den Anruf hinaus.
@MainActor
final class NovaOneToOneVideoButtonMemory {

    static let shared = NovaOneToOneVideoButtonMemory()

    private struct Key: Hashable {
        let conversation: UUID
        let startedAt: Date
    }

    private var hadVideo: [Key: Bool] = [:]

    func reset() {
        hadVideo.removeAll()
    }

    func keepsRow(_ facts: NovaOneToOneVideoFacts) -> Bool {
        guard facts.isOneOnOne, facts.isEstablished else { return false }
        if let id = facts.conversationID {
            if let startedAt = facts.instanceStartedAt {
                hadVideo = hadVideo.filter { $0.key.conversation != id || $0.key.startedAt == startedAt }
            } else {
                hadVideo = hadVideo.filter { $0.key.conversation != id }
            }
        }
        // Als Video begonnen: das steht schon am Snapshot und gilt für diese Instanz.
        if facts.startedAsVideo { return true }
        guard let id = facts.conversationID, let startedAt = facts.instanceStartedAt else { return false }
        let key = Key(conversation: id, startedAt: startedAt)
        var mark = hadVideo[key] ?? false
        if facts.cameraSending { mark = true }
        hadVideo[key] = mark
        return mark
    }
}
