//
// Wire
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

@testable import Wire

/// Nova E2E: zwei Spalten nur auf einem aufgeklappten faltbaren iPhone, nie auf einem normalen iPhone im Querformat
final class NovaDuoLayoutTests: XCTestCase {

    func testNormalIPhonePortraitStaysSingleColumn() {
        XCTAssertFalse(ZClientViewController.novaWantsTwoColumns(windowWidth: 440, screenSize: CGSize(width: 440, height: 956)))
    }

    func testNormalIPhoneLandscapeStaysSingleColumn() {
        XCTAssertFalse(ZClientViewController.novaWantsTwoColumns(windowWidth: 956, screenSize: CGSize(width: 956, height: 440)))
        XCTAssertFalse(ZClientViewController.novaWantsTwoColumns(windowWidth: 667, screenSize: CGSize(width: 667, height: 375)))
    }

    func testUnfoldedFoldableShowsTwoColumns() {
        XCTAssertTrue(ZClientViewController.novaWantsTwoColumns(windowWidth: 720, screenSize: CGSize(width: 720, height: 860)))
        XCTAssertTrue(ZClientViewController.novaWantsTwoColumns(windowWidth: 860, screenSize: CGSize(width: 860, height: 720)))
    }

    func testFoldedFoldableShowsOneColumn() {
        XCTAssertFalse(ZClientViewController.novaWantsTwoColumns(windowWidth: 390, screenSize: CGSize(width: 390, height: 844)))
    }
}
