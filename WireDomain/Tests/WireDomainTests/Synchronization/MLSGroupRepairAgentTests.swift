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

import Combine
import XCTest
@testable import WireDataModelSupport
@testable import WireDomain

class MLSGroupRepairAgentTests: XCTestCase {

    var sut: MLSGroupRepairAgent!
    var journal: Journal!
    var mockMLSService: MockMLSServiceInterface!
    var syncStateSubject: CurrentValueSubject<SyncState, Never>!

    override func setUp() {
        journal = Journal(
            userID: UUID(),
            storage: UserDefaults.temporary()
        )
        journal[.isSyncV2Enabled] = true
        mockMLSService = MockMLSServiceInterface()
        syncStateSubject = CurrentValueSubject(.idle)
        sut = MLSGroupRepairAgent(
            journal: journal,
            mlsService: mockMLSService
        )
    }

    override func tearDown() {
        sut = nil
        journal = nil
        mockMLSService = nil
        syncStateSubject = nil
    }

    func test_itInvokesMLSService_Fetch_And_Repair_Group() async throws {
        // Given
        let validGroupID = Data("valid-group".utf8).base64EncodedString()
        journal[.brokenMLSGroupIDs] = [validGroupID]

        mockMLSService.novaFetchAndRepairGroupWith_MockValue = true // Nova: Reparatur mit Erfolgsmeldung

        // When
        await sut.repairConversations()

        // Then
        XCTAssertEqual(
            mockMLSService.novaFetchAndRepairGroupWith_Invocations.count,
            1
        )

        XCTAssertEqual(journal[.brokenMLSGroupIDs], [])
    }

    // Nova E2E (02.12.2026, Epochen-Fix): Live-Reparatur gleicht NICHT alle Epochen ab (Commit kann unterwegs sein).
    func test_repairConversations_DoesNotCheckAllConversationsForOutOfSync() async throws {
        // Given
        journal[.brokenMLSGroupIDs] = []
        mockMLSService.repairOutOfSyncConversations_MockMethod = {}

        // When
        await sut.repairConversations()

        // Then
        XCTAssertTrue(mockMLSService.repairOutOfSyncConversations_Invocations.isEmpty)
    }

    // Nova E2E (02.12.2026, Epochen-Fix)
    func test_repairOutOfSyncConversations_InvokesMLSService() async throws {
        // Given
        mockMLSService.repairOutOfSyncConversations_MockMethod = {}
        mockMLSService.novaReloadConversationCache_MockMethod = {}

        // When
        await sut.repairOutOfSyncConversations()

        // Then
        XCTAssertEqual(mockMLSService.repairOutOfSyncConversations_Invocations.count, 1)
    }

    // Nova E2E (02.12.2026, Epochen-Fix)
    func test_repairOutOfSyncConversations_SwallowsErrors() async throws {
        // Given
        mockMLSService.repairOutOfSyncConversations_MockMethod = { throw TestError.failed }
        mockMLSService.novaReloadConversationCache_MockMethod = {}

        // When / Then (kein Absturz, kein Fehler nach außen)
        await sut.repairOutOfSyncConversations()
        XCTAssertEqual(mockMLSService.repairOutOfSyncConversations_Invocations.count, 1)
    }

    // Nova E2E (02.12.2026, Epochen-Fix): je Gruppe nur eine ausstehende verzögerte Prüfung.
    func test_futureEpochCheckDebounce_ClaimsEachGroupOnce() {
        let debounce = NovaFutureEpochCheckDebounce()
        XCTAssertEqual(debounce.claim(["a", "b"]), ["a", "b"])
        XCTAssertEqual(debounce.claim(["b", "c"]), ["c"])
        debounce.release(["a", "b", "c"])
        XCTAssertEqual(debounce.claim(["a"]), ["a"])
    }

    // Nova E2E (02.12.2026, Mitte/Joe): fehlgeschlagene Reparatur bleibt im Journal, nach 3 Fehlschlägen aufgeben.
    func test_failedRepair_StaysInJournal_UntilMaxAttempts() async throws {
        // Given
        let groupID = Data("broken-group".utf8).base64EncodedString()
        journal[.brokenMLSGroupIDs] = [groupID]
        mockMLSService.novaFetchAndRepairGroupWith_MockMethod = { _ in false }

        // When / Then
        await sut.repairConversations()
        XCTAssertEqual(journal[.brokenMLSGroupIDs], [groupID])
        await sut.repairConversations()
        XCTAssertEqual(journal[.brokenMLSGroupIDs], [groupID])
        await sut.repairConversations()
        XCTAssertEqual(journal[.brokenMLSGroupIDs], [])
        XCTAssertEqual(mockMLSService.novaFetchAndRepairGroupWith_Invocations.count, 3)
    }

    // Nova E2E (02.12.2026): beim Sync-Start erst den Gruppen-Cache nachladen.
    func test_repairOutOfSyncConversations_ReloadsConversationCacheFirst() async throws {
        mockMLSService.repairOutOfSyncConversations_MockMethod = {}
        mockMLSService.novaReloadConversationCache_MockMethod = {}
        await sut.repairOutOfSyncConversations()
        XCTAssertEqual(mockMLSService.novaReloadConversationCache_Invocations.count, 1)
    }

    private enum TestError: Error { case failed }

}
