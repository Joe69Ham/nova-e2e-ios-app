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
import WireDesign

/// Eigene Nova-Symbole der Anrufleiste (Joe 06.12.). Die Knöpfe zeigen die SVG-Assets
/// `nova-…`. CoreSVG auf dem Simulator behält Kontur, runde Enden und die Aussparung
/// am Schrägstrich. Die Pfadzeichnung springt nur ein, wenn das Asset fehlt.
enum NovaCallGlyph {
    /// Joe 06.12.: Nova-Icons in den Anrufleisten und an den eingehenden Blatt-Knöpfen, 22 pt.
    static let leistenGroesse = StyleKitIcon.Size.custom(22)

    case mikrofon
    case mikrofonAus
    case kamera
    case kameraAus
    case lautsprecher
    case lautsprecherAus
    case kameraWechseln
    case auflegen
    case annehmen
    case nachricht
    case schliessen

    /// Dieselbe Zuordnung wie `CallActionIconType`: normal = aus, selected = an.
    /// Annehmen und Nachricht sind in beiden Zuständen dasselbe Bild.
    static func glyph(for type: CallActionIconType, selected: Bool) -> NovaCallGlyph? {
        switch type {
        case .microphone: selected ? .mikrofon : .mikrofonAus
        case .camera: selected ? .kamera : .kameraAus
        case .speaker: selected ? .lautsprecher : .lautsprecherAus
        case .flipCamera: .kameraWechseln
        case .endCall: .auflegen
        case .pickUp: .annehmen
        case .declineWithMessage: .nachricht
        }
    }

    static func apply(_ type: CallActionIconType, to button: IconButton, pointSize: CGFloat) {
        guard let normal = glyph(for: type, selected: false),
              let selected = glyph(for: type, selected: true) else { return }
        button.setImage(normal.image(pointSize: pointSize), for: .normal)
        button.setImage(selected.image(pointSize: pointSize), for: .selected)
    }

    /// Ein Symbol für beide Zustände, in der übergebenen Punktgröße.
    static func set(_ glyph: NovaCallGlyph, on button: IconButton, size: StyleKitIcon.Size) {
        let image = glyph.image(pointSize: size.rawValue)
        button.setImage(image, for: .normal)
        button.setImage(image, for: .selected)
    }

    func image(pointSize: CGFloat) -> UIImage {
        guard pointSize > 0 else { return UIImage() }
        if let asset = UIImage(named: assetName) {
            return raster(asset, pointSize: pointSize)
        }
        return zeichnung(pointSize: pointSize)
    }

    private var assetName: String {
        switch self {
        case .mikrofon: "nova-mikrofon"
        case .mikrofonAus: "nova-mikrofon-aus"
        case .kamera: "nova-kamera"
        case .kameraAus: "nova-kamera-aus"
        case .lautsprecher: "nova-lautsprecher"
        case .lautsprecherAus: "nova-lautsprecher-aus"
        case .kameraWechseln: "nova-kamera-wechseln"
        case .auflegen: "nova-auflegen"
        case .annehmen: "nova-annehmen"
        case .nachricht: "nova-nachricht"
        case .schliessen: "nova-schliessen"
        }
    }

    /// Raster in der bisherigen Punktgröße. Das Asset bleibt Vektor bis zu diesem Zeichnen.
    private func raster(_ asset: UIImage, pointSize: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: pointSize, height: pointSize),
            format: format
        )
        let bild = renderer.image { _ in
            asset.withTintColor(.black, renderingMode: .alwaysOriginal)
                .draw(in: CGRect(x: 0, y: 0, width: pointSize, height: pointSize))
        }
        return bild.withRenderingMode(.alwaysTemplate)
    }

    private func zeichnung(pointSize: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: pointSize, height: pointSize),
            format: format
        )
        let bild = renderer.image { context in
            let ctx = context.cgContext
            ctx.scaleBy(x: pointSize / 24, y: pointSize / 24)
            let linie: CGFloat = 2.2
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setLineWidth(linie)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.saveGState()
            if let clip = figur.clip {
                ctx.addPath(NovaCallPath.path(from: clip))
                ctx.clip(using: .evenOdd)
            }
            for rect in figur.rects {
                ctx.addPath(NovaCallPath.path(from: NovaCallPath.roundedRect(rect)))
            }
            for d in figur.paths {
                ctx.addPath(NovaCallPath.path(from: d))
            }
            ctx.strokePath()
            ctx.restoreGState()
            guard let slash = figur.slash else { return }
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setLineWidth(linie)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.addPath(NovaCallPath.path(from: slash))
            ctx.strokePath()
        }
        return bild.withRenderingMode(.alwaysTemplate)
    }

    private var figur: NovaCallFigur {
        switch self {
        case .mikrofon: .mikrofon
        case .mikrofonAus: .mikrofonAus
        case .kamera: .kamera
        case .kameraAus: .kameraAus
        case .lautsprecher: .lautsprecher
        case .lautsprecherAus: .lautsprecherAus
        case .kameraWechseln: .wechseln
        case .auflegen: .auflegen
        case .annehmen: .annehmen
        case .nachricht: .nachricht
        case .schliessen: .schliessen
        }
    }
}

private struct NovaCallRect {
    var x: CGFloat
    var y: CGFloat
    var w: CGFloat
    var h: CGFloat
    var rx: CGFloat
}

private struct NovaCallFigur {
    var paths: [String]
    var rects: [NovaCallRect]
    var clip: String?
    var slash: String?

    static let clipAus = "M0 0H24V24H0Z M4.64 0.96 L0.96 4.64 L19.36 23.04 L23.04 19.36 Z"
    static let slashAus = "M3.5 3.5L20.5 20.5"

    static let mikrofon = NovaCallFigur(
        paths: ["M5.5 11.5a6.5 6.5 0 0 0 13 0", "M12 18v3"],
        rects: [NovaCallRect(x: 9, y: 3, w: 6, h: 11, rx: 3)],
        clip: nil,
        slash: nil
    )
    static let mikrofonAus = NovaCallFigur(
        paths: mikrofon.paths,
        rects: mikrofon.rects,
        clip: clipAus,
        slash: slashAus
    )
    static let kamera = NovaCallFigur(
        paths: ["M15.5 10.5l4.2-2.6a.8.8 0 0 1 1.3.7v6.8a.8.8 0 0 1-1.3.7l-4.2-2.6"],
        rects: [NovaCallRect(x: 2.5, y: 6.5, w: 13, h: 11, rx: 3)],
        clip: nil,
        slash: nil
    )
    static let kameraAus = NovaCallFigur(
        paths: kamera.paths,
        rects: kamera.rects,
        clip: clipAus,
        slash: slashAus
    )
    static let lautsprecher = NovaCallFigur(
        paths: [
            "M4 9.5h3.2L12 5.6v12.8l-4.8-3.9H4a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1z",
            "M15.5 9.2a4 4 0 0 1 0 5.6",
            "M18.2 6.6a7.6 7.6 0 0 1 0 10.8"
        ],
        rects: [],
        clip: nil,
        slash: nil
    )
    static let lautsprecherAus = NovaCallFigur(
        paths: lautsprecher.paths,
        rects: lautsprecher.rects,
        clip: clipAus,
        slash: slashAus
    )
    static let wechseln = NovaCallFigur(
        paths: [
            "M5.5 7.5h2l1.4-2h6.2l1.4 2h2a2.5 2.5 0 0 1 2.5 2.5v7a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17v-7a2.5 2.5 0 0 1 2.5-2.5z",
            "M8.6 12.6a3.4 3.4 0 0 1 6-1.6",
            "M14.9 9.4v1.8h-1.8",
            "M15.4 14.4a3.4 3.4 0 0 1-6 1.6",
            "M9.1 17.6v-1.8h1.8"
        ],
        rects: [],
        clip: nil,
        slash: nil
    )
    static let auflegen = NovaCallFigur(
        paths: ["M3.2 14.6c-.5-1.1-.2-2.3.8-3C6.3 10 9 9.2 12 9.2s5.7.8 8 2.4c1 .7 1.3 1.9.8 3l-.5 1a1.5 1.5 0 0 1-1.9.7l-2.6-1a1.5 1.5 0 0 1-.9-1.4v-1.2a13 13 0 0 0-5.8 0v1.2a1.5 1.5 0 0 1-.9 1.4l-2.6 1a1.5 1.5 0 0 1-1.9-.7z"],
        rects: [],
        clip: nil,
        slash: nil
    )
    static let annehmen = NovaCallFigur(
        paths: ["M6.4 3.6l2.2-.4a1.4 1.4 0 0 1 1.5.9l1 2.6a1.4 1.4 0 0 1-.4 1.6L9.3 9.5a11.5 11.5 0 0 0 5.2 5.2l1.2-1.4a1.4 1.4 0 0 1 1.6-.4l2.6 1a1.4 1.4 0 0 1 .9 1.5l-.4 2.2a2 2 0 0 1-2.1 1.7C10.2 18.9 5.1 13.8 4.7 5.7a2 2 0 0 1 1.7-2.1z"],
        rects: [],
        clip: nil,
        slash: nil
    )
    static let nachricht = NovaCallFigur(
        paths: ["M12 4c4.7 0 8.5 3.1 8.5 7s-3.8 7-8.5 7c-1 0-2-.1-2.9-.4L5 19.5l1.2-3.6C4.6 14.6 3.5 12.9 3.5 11c0-3.9 3.8-7 8.5-7z"],
        rects: [],
        clip: nil,
        slash: nil
    )
    static let schliessen = NovaCallFigur(
        paths: ["M6 9l6 6 6-6"],
        rects: [],
        clip: nil,
        slash: nil
    )
}

private enum NovaCallPath {
    static func roundedRect(_ rect: NovaCallRect) -> String {
        var rx = rect.rx
        var ry = rect.rx
        if rx > rect.w / 2 { rx = rect.w / 2 }
        if ry > rect.h / 2 { ry = rect.h / 2 }
        let x = rect.x
        let y = rect.y
        let x2 = x + rect.w
        let y2 = y + rect.h
        return "M\(x + rx) \(y)H\(x2 - rx)A\(rx) \(ry) 0 0 1 \(x2) \(y + ry)V\(y2 - ry)A\(rx) \(ry) 0 0 1 \(x2 - rx) \(y2)H\(x + rx)A\(rx) \(ry) 0 0 1 \(x) \(y2 - ry)V\(y + ry)A\(rx) \(ry) 0 0 1 \(x + rx) \(y)Z"
    }

    static func path(from d: String) -> CGPath {
        var parser = Parser(d)
        return parser.parse()
    }

    struct Parser {
        let chars: [Character]
        var index = 0
        var current = CGPoint.zero
        var start = CGPoint.zero
        var lastCubic: CGPoint?
        let path = CGMutablePath()

        init(_ d: String) { chars = Array(d) }

        mutating func parse() -> CGPath {
            skipSeparators()
            var command: Character = "M"
            while index < chars.count {
                skipSeparators()
                if index >= chars.count { break }
                if chars[index].isLetter {
                    command = chars[index]
                    index += 1
                }
                let relative = command.isLowercase
                guard let kind = command.uppercased().first else { return path }
                switch kind {
                case "M":
                    guard let point = readPoint(relative: relative) else { return path }
                    path.move(to: point)
                    current = point
                    start = point
                    lastCubic = nil
                    command = relative ? "l" : "L"
                case "L":
                    guard let point = readPoint(relative: relative) else { return path }
                    path.addLine(to: point)
                    current = point
                    lastCubic = nil
                case "H":
                    guard let x = readNumber() else { return path }
                    let point = CGPoint(x: relative ? current.x + x : x, y: current.y)
                    path.addLine(to: point)
                    current = point
                    lastCubic = nil
                case "V":
                    guard let y = readNumber() else { return path }
                    let point = CGPoint(x: current.x, y: relative ? current.y + y : y)
                    path.addLine(to: point)
                    current = point
                    lastCubic = nil
                case "C":
                    guard let c1 = readPoint(relative: relative),
                          let c2 = readPoint(relative: relative),
                          let end = readPoint(relative: relative) else { return path }
                    path.addCurve(to: end, control1: c1, control2: c2)
                    current = end
                    lastCubic = c2
                case "S":
                    guard let c2 = readPoint(relative: relative),
                          let end = readPoint(relative: relative) else { return path }
                    let c1 = reflectedControl()
                    path.addCurve(to: end, control1: c1, control2: c2)
                    current = end
                    lastCubic = c2
                case "A":
                    guard let rx = readNumber(), let ry = readNumber(), let rot = readNumber(),
                          let large = readFlag(), let sweep = readFlag(),
                          let end = readPoint(relative: relative) else { return path }
                    addArc(rx: rx, ry: ry, rotation: rot, large: large, sweep: sweep, end: end)
                    current = end
                    lastCubic = nil
                case "Z":
                    path.closeSubpath()
                    current = start
                    lastCubic = nil
                default:
                    return path
                }
            }
            return path
        }

        func reflectedControl() -> CGPoint {
            guard let last = lastCubic else { return current }
            return CGPoint(x: 2 * current.x - last.x, y: 2 * current.y - last.y)
        }

        mutating func addArc(
            rx: CGFloat,
            ry: CGFloat,
            rotation: CGFloat,
            large: Int,
            sweep: Int,
            end: CGPoint
        ) {
            if rx == 0 || ry == 0 || current == end {
                path.addLine(to: end)
                return
            }
            let phi = rotation * .pi / 180
            let cosPhi = cos(phi)
            let sinPhi = sin(phi)
            let dx = (current.x - end.x) / 2
            let dy = (current.y - end.y) / 2
            let x1p = cosPhi * dx + sinPhi * dy
            let y1p = -sinPhi * dx + cosPhi * dy
            var rx = abs(rx)
            var ry = abs(ry)
            let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
            if lambda > 1 {
                let factor = sqrt(lambda)
                rx *= factor
                ry *= factor
            }
            let sign: CGFloat = (large == sweep) ? -1 : 1
            let numer = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
            let denom = rx * rx * y1p * y1p + ry * ry * x1p * x1p
            let coef = sign * sqrt(max(0, numer / denom))
            let cxp = coef * rx * y1p / ry
            let cyp = coef * -ry * x1p / rx
            let cx = cosPhi * cxp - sinPhi * cyp + (current.x + end.x) / 2
            let cy = sinPhi * cxp + cosPhi * cyp + (current.y + end.y) / 2
            let theta1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
            var dtheta = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
            if sweep == 0, dtheta > 0 { dtheta -= 2 * .pi }
            if sweep == 1, dtheta < 0 { dtheta += 2 * .pi }
            var remaining = dtheta
            var theta = theta1
            while abs(remaining) > 1e-6 {
                let delta = min(max(remaining, -.pi / 2), .pi / 2)
                addArcSegment(cx: cx, cy: cy, rx: rx, ry: ry, phi: phi, theta: theta, delta: delta)
                theta += delta
                remaining -= delta
            }
        }

        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let len = sqrt(ux * ux + uy * uy) * sqrt(vx * vx + vy * vy)
            let clamped = min(1, max(-1, dot / len))
            let ang = acos(clamped)
            if ux * vy - uy * vx < 0 { return -ang }
            return ang
        }

        mutating func addArcSegment(
            cx: CGFloat,
            cy: CGFloat,
            rx: CGFloat,
            ry: CGFloat,
            phi: CGFloat,
            theta: CGFloat,
            delta: CGFloat
        ) {
            let t = tan(delta / 2)
            let alpha = sin(delta) * (sqrt(4 + 3 * t * t) - 1) / 3
            func point(_ th: CGFloat) -> CGPoint {
                let x = cos(th) * rx
                let y = sin(th) * ry
                return CGPoint(
                    x: cx + cos(phi) * x - sin(phi) * y,
                    y: cy + sin(phi) * x + cos(phi) * y
                )
            }
            func deriv(_ th: CGFloat) -> CGPoint {
                let x = -sin(th) * rx
                let y = cos(th) * ry
                return CGPoint(
                    x: cos(phi) * x - sin(phi) * y,
                    y: sin(phi) * x + cos(phi) * y
                )
            }
            let p1 = point(theta)
            let p2 = point(theta + delta)
            let d1 = deriv(theta)
            let d2 = deriv(theta + delta)
            path.addCurve(
                to: p2,
                control1: CGPoint(x: p1.x + alpha * d1.x, y: p1.y + alpha * d1.y),
                control2: CGPoint(x: p2.x - alpha * d2.x, y: p2.y - alpha * d2.y)
            )
        }

        mutating func readPoint(relative: Bool) -> CGPoint? {
            guard let x = readNumber(), let y = readNumber() else { return nil }
            if relative { return CGPoint(x: current.x + x, y: current.y + y) }
            return CGPoint(x: x, y: y)
        }

        mutating func readFlag() -> Int? {
            skipSeparators()
            guard index < chars.count else { return nil }
            let ch = chars[index]
            guard ch == "0" || ch == "1" else { return nil }
            index += 1
            return ch == "1" ? 1 : 0
        }

        mutating func readNumber() -> CGFloat? {
            skipSeparators()
            guard index < chars.count else { return nil }
            let startIndex = index
            if chars[index] == "+" || chars[index] == "-" { index += 1 }
            var sawDigit = false
            var sawDot = false
            while index < chars.count {
                let ch = chars[index]
                if ch.isNumber {
                    sawDigit = true
                    index += 1
                } else if ch == ".", !sawDot {
                    sawDot = true
                    index += 1
                } else {
                    break
                }
            }
            if index < chars.count, chars[index] == "e" || chars[index] == "E" {
                let exp = index
                index += 1
                if index < chars.count, chars[index] == "+" || chars[index] == "-" { index += 1 }
                var expDigit = false
                while index < chars.count, chars[index].isNumber {
                    expDigit = true
                    index += 1
                }
                if !expDigit { index = exp }
            }
            guard sawDigit, index > startIndex else {
                index = startIndex
                return nil
            }
            return CGFloat(Double(String(chars[startIndex..<index])) ?? .nan)
        }

        mutating func skipSeparators() {
            while index < chars.count {
                let ch = chars[index]
                if ch == " " || ch == "," || ch == "\n" || ch == "\t" || ch == "\r" {
                    index += 1
                } else {
                    break
                }
            }
        }
    }
}
