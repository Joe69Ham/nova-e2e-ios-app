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
import WireLogging

extension WireCallCenterV3 {

    func novaWithBook<T>(_ body: (inout NovaRejectBook) -> T) -> T {
        novaRejectLock.lock()
        defer { novaRejectLock.unlock() }
        return body(&novaBook)
    }

    func novaBeginOutgoingAttempt(_ conversation: AVSIdentifier) {
        novaWithBook { $0.beginOutgoingAttempt(conversation) }
    }

    func novaNoteOutgoingOffer(_ conversation: AVSIdentifier, sessid: String) {
        novaWithBook { $0.noteOutgoingOffer(conversation, sessid: sessid) }
    }

    @discardableResult
    func novaNoteRemoteAnswered(_ conversation: AVSIdentifier) -> Bool {
        novaWithBook { $0.noteRemoteAnswered(conversation) }
    }

    func novaNoteCallerFinished(_ conversation: AVSIdentifier) {
        novaWithBook { $0.noteCallerFinished(conversation) }
    }

    func novaSuppressesMissed(_ conversation: AVSIdentifier) -> Bool {
        novaWithBook { $0.suppressesMissed(conversation) }
    }

    func novaBindIncomingRing(
        _ conversation: AVSIdentifier,
        user: AVSIdentifier,
        clientId: String,
        second: Int
    ) {
        novaWithBook {
            $0.bindIncomingRing(
                conversation,
                binding: NovaRejectBook.RingBinding(user: user, clientId: clientId, second: second)
            )
        }
    }

    /// `nil`: kein verfolgter eingehender Anruf, die Annahme läuft wie bisher.
    /// `true`: dieser Aufruf hat INCOMING auf angenommen gestellt.
    /// `false`: die Ablehnung hat den Versuch schon.
    func novaClaimCalleeAnswer(_ conversation: AVSIdentifier) -> Bool? {
        novaWithBook { $0.claimCalleeAnswer(conversation) }
    }

    func novaClaimCalleeDecline(_ conversation: AVSIdentifier, explicit: Bool) -> NovaRejectBook.CalleeDecline {
        novaWithBook { $0.claimCalleeDecline(conversation, explicit: explicit) }
    }

    func novaRememberIncomingOffer(_ callEvent: CallEvent) {
        guard callEvent.userId != selfUserId,
              let sessid = NovaRejectSignal.offerSessid(in: callEvent.data)
        else {
            return
        }
        let offer = NovaRejectBook.IncomingOffer(
            conversation: callEvent.conversationId,
            user: callEvent.userId,
            clientId: callEvent.clientId,
            second: Int(callEvent.serverTimestamp.timeIntervalSince1970),
            sessid: sessid
        )
        novaWithBook { $0.rememberIncomingOffer(offer) }
    }

    /// `true`: die Nachricht ist `NOVA_REJECT` und wurde nicht an AVS gegeben.
    func novaConsumeReject(_ callEvent: CallEvent) -> Bool {
        switch NovaRejectSignal.classify(callEvent.data) {
        case .other:
            return false
        case .reject(nil):
            WireLogger.calling.info("Nova signal: ignored, version", attributes: .safePublic)
            return true
        case let .reject(signal?):
            novaApplyCallerDecline(callEvent, signal: signal)
            return true
        }
    }

    private func novaApplyCallerDecline(_ callEvent: CallEvent, signal: NovaRejectSignal) {
        let senderMatches = novaSenderIsOtherMember(
            conversationId: callEvent.conversationId,
            sender: callEvent.userId
        )
        // Prüfung, Grund und geschlossen unter derselben Sperre wie Annahme und neuer Versuch.
        // Die Kamera folgt unmittelbar danach, noch vor `wcall_end`. Die Sperre bleibt dabei frei:
        // ein gleichzeitiger Schreibzugriff auf den Snapshot neben dem ausgeliehenen Buch ist in Swift nicht erlaubt,
        // und `wcall_end` darf die Sperre nicht halten (AVS ruft auf demselben Thread zurück).
        let decline = novaWithBook { book in
            book.claimCallerDecline(
                conversation: callEvent.conversationId,
                sessid: signal.sessid,
                senderMatches: senderMatches
            )
        }
        if case .won = decline, let snapshot = callSnapshots[callEvent.conversationId] {
            callSnapshots[callEvent.conversationId] = snapshot.updateVideoState(.stopped)
        }
        switch decline {
        case .won:
            // Zustand ist zu. Kamera und `wcall_end` folgen hier, ohne die Sperre zu halten.
            WireLogger.calling.info("Nova signal: ending", attributes: .safePublic)
            setVideoState(conversationId: callEvent.conversationId, videoState: .stopped)
            closeCall(conversationId: callEvent.conversationId)
        case let .ignored(reason):
            WireLogger.calling.info("Nova signal: ignored, \(reason)", attributes: .safePublic)
        }
    }

    func novaSendReject(conversationId: AVSIdentifier, offer: NovaRejectBook.IncomingOffer) {
        WireLogger.calling.info("Nova signal: queued", attributes: .safePublic)
        let payload = Data(NovaRejectSignal.encode(offer.sessid).utf8)
        guard let transport else {
            WireLogger.calling.info("not sent: no transport", attributes: .safePublic)
            return
        }
        let targets: [AVSClient]?
        if callSnapshots[conversationId]?.messageProtocol == .mls {
            targets = nil
        } else {
            targets = [AVSClient(userId: offer.user, clientId: offer.clientId)]
        }
        WireLogger.calling.info("Nova signal: sending", attributes: .safePublic)
        transport.send(
            data: payload,
            conversationId: conversationId,
            targets: targets,
            overMLSSelfConversation: false
        ) { status in
            if (200 ..< 300).contains(status) {
                WireLogger.calling.info("Nova signal: sent", attributes: .safePublic)
            } else {
                WireLogger.calling.info("not sent: send failed", attributes: .safePublic)
            }
        }
    }

    func novaConversationIsOneToOne(_ conversationId: AVSIdentifier) -> Bool {
        if let snapshot = callSnapshots[conversationId] {
            return !snapshot.isGroup
        }
        guard let context = uiMOC else { return false }
        var oneToOne = false
        context.performAndWait {
            oneToOne = ZMConversation.fetch(
                with: conversationId.identifier,
                domain: conversationId.domain,
                in: context
            )?.conversationType == .oneOnOne
        }
        return oneToOne
    }

    private func novaSenderIsOtherMember(conversationId: AVSIdentifier, sender: AVSIdentifier) -> Bool {
        guard sender != selfUserId, let context = uiMOC else { return false }
        var matches = false
        context.performAndWait {
            guard
                let conversation = ZMConversation.fetch(
                    with: conversationId.identifier,
                    domain: conversationId.domain,
                    in: context
                ),
                conversation.conversationType == .oneOnOne
            else {
                return
            }
            let others = conversation.localParticipantsExcludingSelf
            matches = others.count == 1 && others.first?.avsIdentifier == sender
        }
        return matches
    }

}
