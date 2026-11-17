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
import GenericMessageProtocol
import WireLogging

extension ZMOTRMessage {

    private static let deliveryConfirmationDayThreshold = 7

    @NSManaged public dynamic var expectsReadConfirmation: Bool

    @objc var needsDeliveryConfirmation: Bool {
        needsDeliveryConfirmationAtCurrentDate()
    }

    func needsDeliveryConfirmationAtCurrentDate(_ currentDate: Date = Date()) -> Bool {
        guard let conversation, conversation.conversationType == .oneOnOne,
              let sender, !sender.isSelfUser,
              let serverTimestamp,
              let daysElapsed = Calendar.current.dateComponents([.day], from: serverTimestamp, to: currentDate).day,
              deliveryState != .delivered,
              deliveryState != .read
        else { return false }

        return daysElapsed <= ZMOTRMessage.deliveryConfirmationDayThreshold
    }

    /// Nova E2E (17.11.2026): Zustell-Bestätigung („2 graue Haken“). Die Wire-Bereinigung „remove legacy sync“
    /// (Upstream 75b25999a8) hat den alten Sender (DeliveryReceiptRequestStrategy) entfernt; seitdem schickte iOS keine
    /// Zustell-Bestätigungen mehr. Hängt – wie die Lese-Bestätigung – eine versteckte Bestätigung ohne Inhalt an, die nur
    /// an den Absender geht. Nur 1:1, nie für eigene Nachrichten, höchstens 7 Tage alt, nur für sichtbare Inhalte.
    @discardableResult
    public func novaAppendDeliveryConfirmationIfNeeded(for genericMessage: GenericMessage) -> Bool {
        guard Self.novaContentNeedsDeliveryConfirmation(genericMessage),
              needsDeliveryConfirmation,
              let nonce,
              let conversation,
              let confirmation = Confirmation(messageIds: [nonce], type: .delivered)
        else { return false }
        do {
            try conversation.appendClientMessage(with: GenericMessage(content: confirmation), expires: false, hidden: true)
            return true
        } catch {
            WireLogger.messaging.warn("Failed to append delivery confirmation: \(error.localizedDescription)")
            return false
        }
    }

    static func novaContentNeedsDeliveryConfirmation(_ genericMessage: GenericMessage) -> Bool {
        switch genericMessage.content {
        case .text, .knock, .location, .asset, .image, .ephemeral, .composite, .multipart:
            true
        default:
            false
        }
    }

    func needsReadConfirmation(_ genericMessage: GenericMessage) -> Bool {
        guard let conversation, let managedObjectContext else { return false }

        if conversation.conversationType == .oneOnOne {
            var expectsReadConfirmation: Bool {
                switch genericMessage.content {
                case let .ephemeral(data)?:
                    data.expectsReadConfirmation
                case let .knock(data)?:
                    data.expectsReadConfirmation
                case let .text(data)?:
                    data.expectsReadConfirmation
                case let .location(data)?:
                    data.expectsReadConfirmation
                case let .asset(data)?:
                    data.expectsReadConfirmation
                case let .composite(data):
                    data.expectsReadConfirmation
                default:
                    false
                }
            }

            let readReceiptsEnabled = ZMUser.selfUser(in: managedObjectContext).readReceiptsEnabled
            return expectsReadConfirmation && readReceiptsEnabled

        } else if conversation.conversationType == .group {
            return conversation.messageProtocol != .mls && expectsReadConfirmation
        }

        return false
    }
}
