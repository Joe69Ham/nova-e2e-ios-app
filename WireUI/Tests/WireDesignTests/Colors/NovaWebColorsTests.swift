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

import UIKit
import WireFoundation
import XCTest

@testable import WireDesign

final class NovaWebColorsTests: XCTestCase {

    func testPageTitleRetainsExactDarkColorAndUsesDarkInkInLightMode() {
        assertColor(NovaWebColors.pageTitle, style: .dark, hex: 0xF3F5F7)
        assertColor(NovaWebColors.pageTitle, style: .light, hex: 0x24292E)
    }

    func testPageTitleMeetsAAOnNavigationSurfaceInBothModes() {
        for style: UIUserInterfaceStyle in [.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            XCTAssertGreaterThanOrEqual(
                contrast(NovaWebColors.pageTitle, ColorTheme.Backgrounds.surface, traits: traits),
                4.5
            )
        }
    }

    func testOpaqueForegroundsMeetAAOnPageAndMenuSurfacesInLightMode() {
        let traits = UITraitCollection(userInterfaceStyle: .light)
        for background: UInt32 in [0xFFFFFF, 0xF4F6F8, 0xE4E9EE] {
            let surface = UIColor(novaHex: background)
            for foreground in [NovaWebColors.foreground, NovaWebColors.secondaryForeground(darkAlpha: 0.64)] {
                XCTAssertGreaterThanOrEqual(contrast(foreground, surface, traits: traits), 4.5)
            }
        }
    }

    func testSecondaryForegroundAndGlassRetainDarkAlpha() {
        let hint = NovaWebColors.secondaryForeground(darkAlpha: 0.62)
        assertColor(hint, style: .dark, hex: 0xDEE4EA, alpha: 0.62)
        assertColor(hint, style: .light, hex: 0x424A52)
        assertColor(NovaWebColors.glass(alpha: 0.14), style: .dark, hex: 0xFFFFFF, alpha: 0.14)
        assertColor(NovaWebColors.glass(alpha: 0.14), style: .light, hex: 0x000000, alpha: 0.14)
    }

    func testAccentInitializerPreservesDynamicResolution() {
        let accent = UIColor(WireAccentColor.blue)
        assertColor(accent, style: .dark, hex: 0xDFE4E9)
        assertColor(accent, style: .light, hex: 0x485460)
    }

    private func assertColor(
        _ color: UIColor,
        style: UIUserInterfaceStyle,
        hex: UInt32,
        alpha: CGFloat = 1,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let traits = UITraitCollection(userInterfaceStyle: style)
        let actual = components(color.resolvedColor(with: traits))
        let expected = components(UIColor(novaHex: hex, alpha: alpha))
        for (actualChannel, expectedChannel) in zip(actual, expected) {
            XCTAssertEqual(actualChannel, expectedChannel, accuracy: 0.000_001, file: file, line: line)
        }
    }

    private func components(_ color: UIColor) -> [CGFloat] {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        XCTAssertTrue(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        return [red, green, blue, alpha]
    }

    private func contrast(_ foreground: UIColor, _ background: UIColor, traits: UITraitCollection) -> CGFloat {
        func luminance(_ color: UIColor) -> CGFloat {
            let channels = components(color.resolvedColor(with: traits)).prefix(3)
            let weights: [CGFloat] = [0.2126, 0.7152, 0.0722]
            return zip(channels, weights).reduce(0) { result, pair in
                let (channel, weight) = pair
                let linear = channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
                return result + linear * weight
            }
        }

        let first = luminance(foreground)
        let second = luminance(background)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

}
