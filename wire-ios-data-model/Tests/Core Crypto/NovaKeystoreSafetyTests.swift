//
// Nova E2E
// Copyright (C) 2026 Avegando AI Labs LLC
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

import XCTest
@testable import WireDataModel

/// Nova E2E: Sperre beim Öffnen des Schlüsselspeichers und Reparatur nur für nie geöffnete Speicher.
final class NovaKeystoreSafetyTests: XCTestCase {

    private var ordner: URL!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() {
        super.setUp()
        ordner = FileManager.default.temporaryDirectory.appendingPathComponent("nova-keystore-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        suite = "nova-keystore-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    private actor Protokoll {
        var eintraege: [String] = []
        func add(_ eintrag: String) { eintraege.append(eintrag) }
    }

    private struct SQLiteFehler: Error, CustomStringConvertible {
        let description: String
    }

    // MARK: - Sperre

    func test_lock_secondOpenerGivesUpWhileFirstHoldsLock() async throws {
        let pfad = ordner.appendingPathComponent("corecrypto").path
        let ersterHatSperre = expectation(description: "erster hält die Sperre")

        let erster = Task {
            try await NovaKeystoreOpenLock.withLock(databasePath: pfad, timeout: 5) {
                ersterHatSperre.fulfill()
                try await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        await fulfillment(of: [ersterHatSperre], timeout: 5)

        do {
            try await NovaKeystoreOpenLock.withLock(databasePath: pfad, timeout: 0.3) {}
            XCTFail("zweiter Öffner darf die Sperre nicht bekommen")
        } catch let fehler as NovaKeystoreOpenLock.Failure {
            XCTAssertEqual(fehler, .busy)
        }
        try await erster.value
    }

    func test_lock_secondOpenerWaitsAndRunsAfterFirst() async throws {
        let pfad = ordner.appendingPathComponent("corecrypto").path
        let reihenfolge = Protokoll()
        let ersterHatSperre = expectation(description: "erster hält die Sperre")

        let erster = Task {
            try await NovaKeystoreOpenLock.withLock(databasePath: pfad, timeout: 5) {
                ersterHatSperre.fulfill()
                try await Task.sleep(nanoseconds: 500_000_000)
                await reihenfolge.add("erster fertig")
            }
        }
        await fulfillment(of: [ersterHatSperre], timeout: 5)
        try await NovaKeystoreOpenLock.withLock(databasePath: pfad, timeout: 5) {
            await reihenfolge.add("zweiter")
        }
        try await erster.value

        let eintraege = await reihenfolge.eintraege
        XCTAssertEqual(eintraege, ["erster fertig", "zweiter"])
    }

    func test_lock_isReleasedWhenBodyThrows() async throws {
        let pfad = ordner.appendingPathComponent("corecrypto").path
        _ = try? await NovaKeystoreOpenLock.withLock(databasePath: pfad, timeout: 1) {
            throw SQLiteFehler(description: "Absturz beim Öffnen")
        }
        let lief = try await NovaKeystoreOpenLock.withLock(databasePath: pfad, timeout: 0.3) { true }
        XCTAssertTrue(lief)
    }

    // MARK: - Zustand

    func test_health_halfAppliedMigrationOfNeverOpenedStoreCanBeRecovered() {
        let konto = UUID()
        let fehler = SQLiteFehler(description: "error applying update, duplicate column name: created_at")

        NovaKeystoreHealth.recordOpenFailure(fehler, userID: konto, in: defaults)

        XCTAssertTrue(NovaKeystoreHealth.canOfferRecovery(userID: konto, in: defaults))
    }

    func test_health_storeThatWasOpenedBeforeIsNeverOfferedForRecovery() {
        let konto = UUID()
        NovaKeystoreHealth.markOpened(userID: konto, in: defaults)

        NovaKeystoreHealth.recordOpenFailure(
            SQLiteFehler(description: "duplicate column name: created_at"), userID: konto, in: defaults
        )

        XCTAssertFalse(NovaKeystoreHealth.canOfferRecovery(userID: konto, in: defaults))
    }

    func test_health_otherErrorsAreNotTreatedAsStuck() {
        let konto = UUID()

        NovaKeystoreHealth.recordOpenFailure(SQLiteFehler(description: "file is not a database"), userID: konto, in: defaults)

        XCTAssertFalse(NovaKeystoreHealth.canOfferRecovery(userID: konto, in: defaults))
    }

    // MARK: - Quarantäne

    func test_quarantine_renamesFilesAndDeletesNothing() throws {
        let konto = UUID()
        let kontoOrdner = CoreDataStack.accountDataFolder(accountIdentifier: konto, applicationContainer: ordner)
        try FileManager.default.createDirectory(at: kontoOrdner, withIntermediateDirectories: true)
        let inhalt = Data("unfertiger Speicher".utf8)
        try inhalt.write(to: kontoOrdner.appendingPathComponent("corecrypto"))
        try inhalt.write(to: kontoOrdner.appendingPathComponent("corecrypto-wal"))
        NovaKeystoreHealth.recordOpenFailure(
            SQLiteFehler(description: "duplicate column name: created_at"), userID: konto, in: defaults
        )

        let neu = try NovaKeystoreHealth.quarantine(userID: konto, sharedContainerURL: ordner, in: defaults)

        XCTAssertEqual(neu.count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: kontoOrdner.appendingPathComponent("corecrypto").path))
        for datei in neu {
            XCTAssertTrue(datei.lastPathComponent.hasPrefix("corecrypto.quarantine-"))
            XCTAssertEqual(try Data(contentsOf: datei), inhalt, "Inhalt muss unverändert erhalten bleiben")
        }
        XCTAssertFalse(NovaKeystoreHealth.canOfferRecovery(userID: konto, in: defaults))
    }

    func test_quarantine_refusesWithoutStuckMarkerAndLeavesFilesUntouched() throws {
        let konto = UUID()
        let kontoOrdner = CoreDataStack.accountDataFolder(accountIdentifier: konto, applicationContainer: ordner)
        try FileManager.default.createDirectory(at: kontoOrdner, withIntermediateDirectories: true)
        let speicher = kontoOrdner.appendingPathComponent("corecrypto")
        try Data("Schlüssel".utf8).write(to: speicher)
        NovaKeystoreHealth.markOpened(userID: konto, in: defaults)

        XCTAssertThrowsError(try NovaKeystoreHealth.quarantine(userID: konto, sharedContainerURL: ordner, in: defaults)) {
            XCTAssertEqual($0 as? NovaKeystoreHealth.QuarantineError, .notAllowed)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: speicher.path))
    }
}
