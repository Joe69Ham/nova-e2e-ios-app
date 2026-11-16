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

/// Container of information needed to encrypt a message
struct MessageInfo {
    typealias Domain = String
    typealias UserID = UUID
    typealias ClientList = [Domain: [UserID: [UserClientData]]]

    var genericMessage: GenericMessage
    /// list of clients divided per domain and userId
    var listClients: ClientList
    var missingClientsStrategy: MissingClientsStrategy
    var selfClientID: String

    var nativePush: Bool {
        // Nova E2E (Übergabe Push, Aufgabe 5; gleiche Regel wie Web `novaNativePush.ts`): nur echte Nachrichten und der
        // Beginn eines Anrufs wecken andere Geräte per Push. Reaktionen, Bearbeitungen, Löschungen, Lese-/Zustell-
        // bestätigungen, „gelesen“/„ausblenden“/„leeren“ für eigene Geräte, alle übrigen Anrufsignale, Knopf-Aktionen
        // usw. gehen ohne Push; offene Apps bekommen sie trotzdem sofort über ihre Verbindung. Nur Proteus kennt das Feld.
        switch genericMessage.content {
        case .text, .image, .asset, .knock, .location, .ephemeral, .composite, .external, .multipart:
            return true
        case let .calling(calling):
            return Self.isCallStart(calling.content)
        default:
            return false
        }
    }

    /// Anrufsignal der Anruf-Bibliothek (JSON): Beginn ist das Angebot, nicht die Antwort (`resp`).
    /// Unlesbares Signal: Push behalten – ein Anruf darf nie still bleiben.
    static func isCallStart(_ content: String) -> Bool {
        guard
            let data = content.data(using: .utf8),
            let signal = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return true
        }
        guard let typ = signal["type"] as? String else { return false }
        let istAntwort = (signal["resp"] as? Bool) == true
        return ["SETUP", "GROUPSTART", "CONFSTART"].contains(typ) && !istAntwort
    }

    func allSessionIds() -> [ProteusSessionID] {
        var result = [ProteusSessionID]()
        for (_, userClientIdAndSessionIds) in listClients {
            for (_, userClientDatas) in userClientIdAndSessionIds {
                let sessionIds = userClientDatas.compactMap(\.sessionID)
                result.append(contentsOf: sessionIds)
            }
        }
        return result
    }
}

struct UserClientData: Equatable {
    var sessionID: ProteusSessionID
    var data: Data?
}
