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
import WireDataModel
import WireLogging

// sourcery: AutoMockable
public protocol MLSGroupRepairAgentProtocol {

    func repairConversations() async

    /// Nova E2E (02.12.2026, Epochen-Fix): lokale Epoche gegen gespeicherte Server-Epoche; nur beim Sync-Start.
    func repairOutOfSyncConversations() async

}

public extension MLSGroupRepairAgentProtocol {

    func repairOutOfSyncConversations() async {}

}

final class MLSGroupRepairAgent: MLSGroupRepairAgentProtocol {

    private let journal: Journal
    private let mlsService: MLSServiceInterface

    // MARK: - Life cycle

    public init(
        journal: Journal,
        mlsService: MLSServiceInterface
    ) {
        self.journal = journal
        self.mlsService = mlsService
    }

    /// Nova E2E (02.12.2026, Epochen-Fix): lokale Epoche (CoreCrypto) gegen die gespeicherte Server-Epoche abgleichen;
    /// liegt das Gerät zurück, neu beitreten. Hatte bisher keinen Aufrufer. Nur beim Sync-Start nach den gespeicherten
    /// Ereignissen (nicht im Live-Betrieb, wo ein Commit noch unterwegs sein kann).
    public func repairOutOfSyncConversations() async {
        // Mitte/Joe: Gruppen-Cache nachladen – die Mitteilungs-Erweiterung kann Commits schon verarbeitet haben.
        // Grok B33 Runde 2 HOCH: KEIN Epochen-Abgleich gegen die gespeicherte Server-Epoche beim Sync-Start – der fehlende
        // Commit kann noch im Live-Strom kommen; ein External Commit wäre dann unnötig (Lücke). Rückstand wird über
        // Zukunfts-Epochen erkannt und verzögert repariert.
        await mlsService.novaReloadConversationCache()
    }

    public func repairConversations() async {
        let brokenGroupIDs = journal[.brokenMLSGroupIDs]
        guard !brokenGroupIDs.isEmpty else {
            WireLogger.sync.debug("No broken MLS groups to repair")
            return
        }

        WireLogger.sync.debug("Repairing \(brokenGroupIDs.count) MLS groups")

        let mlsGroups: [(String, MLSGroupID)] = brokenGroupIDs.compactMap { groupIDString in
            guard let mlsGroupID = MLSGroupID(base64Encoded: groupIDString) else {
                WireLogger.sync.warn("Invalid MLS group ID: \(groupIDString)")
                return nil
            }
            return (groupIDString, mlsGroupID)
        }

        for (groupID, mlsGroupID) in mlsGroups {
            // Nova E2E (02.12.2026, Mitte/Joe): nur nach Erfolg aus dem Journal streichen; nach wiederholtem Fehlschlag
            // trotzdem streichen, damit eine dauerhaft kaputte Gruppe nicht ewig Proposal-Commits blockiert.
            let repaired = await mlsService.novaFetchAndRepairGroup(with: mlsGroupID)
            if repaired || novaRegisterFailure(groupID) >= Self.novaMaxRepairAttempts {
                novaClearFailures(groupID)
                journal.removeValue(groupID, for: .brokenMLSGroupIDs)
                WireLogger.sync.debug(repaired ? "Successfully repaired group: \(groupID)" : "Giving up repairing group: \(groupID)")
            } else {
                WireLogger.sync.warn("Repair of group failed, will retry: \(groupID)")
            }
        }
    }

    static let novaMaxRepairAttempts = 3
    private let novaLock = NSLock()
    private var novaFailedAttempts: [String: Int] = [:]

    private func novaRegisterFailure(_ groupID: String) -> Int {
        novaLock.lock()
        defer { novaLock.unlock() }
        let attempts = (novaFailedAttempts[groupID] ?? 0) + 1
        novaFailedAttempts[groupID] = attempts
        return attempts
    }

    private func novaClearFailures(_ groupID: String) {
        novaLock.lock()
        defer { novaLock.unlock() }
        novaFailedAttempts[groupID] = nil
    }

}

/// Nova E2E (02.12.2026, Epochen-Fix): je MLS-Gruppe höchstens eine ausstehende verzögerte Epochenprüfung.
final class NovaFutureEpochCheckDebounce: @unchecked Sendable {

    static let shared = NovaFutureEpochCheckDebounce()

    private let lock = NSLock()
    private var pending = Set<String>()

    /// Liefert die Gruppen, für die noch keine Prüfung aussteht, und merkt sie vor.
    func claim(_ groupIDs: Set<String>) -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        let fresh = groupIDs.subtracting(pending)
        pending.formUnion(fresh)
        return fresh
    }

    func release(_ groupIDs: Set<String>) {
        lock.lock()
        defer { lock.unlock() }
        pending.subtract(groupIDs)
    }
}
