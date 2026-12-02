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
        do {
            try await mlsService.repairOutOfSyncConversations()
        } catch {
            WireLogger.sync.warn("Failed to repair out-of-sync MLS conversations: \(String(describing: error))")
        }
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
            await mlsService.fetchAndRepairGroup(with: mlsGroupID)
            journal.removeValue(groupID, for: .brokenMLSGroupIDs)
            WireLogger.sync.debug("Successfully repaired group: \(groupID)")
        }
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
