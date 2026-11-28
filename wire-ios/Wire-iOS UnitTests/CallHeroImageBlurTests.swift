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

import UIKit
import XCTest

@testable import Wire

final class CallHeroImageBlurTests: XCTestCase {

    private func image(width: Int, height: Int) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    func testThatLargePhotosAreBlurredAtReducedSizeKeepingTheAspectRatio() {
        // given
        let large = image(width: 2048, height: 1024)

        // when
        let blurred = CallHeroImageBlur.blurred(large)

        // then
        XCTAssertEqual(blurred.cgImage?.width, 512)
        XCTAssertEqual(blurred.cgImage?.height, 256)
    }

    func testThatSmallPhotosKeepTheirSize() {
        // given
        let small = image(width: 300, height: 200)

        // when
        let blurred = CallHeroImageBlur.blurred(small)

        // then
        XCTAssertEqual(blurred.cgImage?.width, 300)
        XCTAssertEqual(blurred.cgImage?.height, 200)
    }

    func testThatBlurringWorksOffTheMainThread() {
        let done = expectation(description: "blurred in background")
        DispatchQueue.global(qos: .userInitiated).async {
            let result = CallHeroImageBlur.blurred(self.image(width: 1000, height: 1000))
            XCTAssertNotNil(result.cgImage)
            done.fulfill()
        }
        wait(for: [done], timeout: 10)
    }
}
