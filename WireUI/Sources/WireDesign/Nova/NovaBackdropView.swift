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

import SwiftUI

/// Sign-in backdrop of Nova E2E: a few jellyfish drifting slowly on a dark background.
///
/// Each jellyfish is a soft silver bell with thin trailing tentacles. The bell closes quickly and opens slowly;
/// every closing pushes the jellyfish a little forward, then it glides and sinks back. Jellyfish further back are
/// smaller, dimmer and slower.
///
/// The drawing is a pure function of time (no stored state), runs at no more than 24 frames per second, pauses while
/// the scene is not active and shows one static frame when "Reduce Motion" is switched on. It uses no assets and no
/// network.
public struct NovaBackdropView: View {

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public var body: some View {
        let paused = scenePhase != .active || reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: paused)) { timeline in
            Canvas(opaque: true) { context, size in
                NovaBackdropDrawing.draw(
                    in: context,
                    size: size,
                    time: reduceMotion ? NovaBackdropDrawing.stillTime : timeline.date.timeIntervalSinceReferenceDate
                )
            }
        }
        .background(NovaBackdropDrawing.background)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Drawing

private enum NovaBackdropDrawing {

    struct Jelly {
        /// Home point, relative to the canvas (0...1).
        let homeX: Double
        let homeY: Double
        /// Bell radius relative to the canvas height.
        let size: Double
        /// 1 = front, smaller = further back (smaller, dimmer, slower).
        let depth: Double
        let seed: Double
        /// Number of thin tentacles.
        let strands: Int

        /// Seconds for one pulse: front about 4 s, far back about 6 s.
        var period: Double {
            3.8 + (1 - depth) * 3.2 + (seed * 0.37).truncatingRemainder(dividingBy: 1) * 0.5
        }
    }

    /// #05070A
    static let background = Color(red: 5.0 / 255.0, green: 7.0 / 255.0, blue: 10.0 / 255.0)
    /// #DFE4E9
    static let silver = Color(red: 223.0 / 255.0, green: 228.0 / 255.0, blue: 233.0 / 255.0)

    /// Moment shown when "Reduce Motion" is on.
    static let stillTime: Double = 40

    static let jellies: [Jelly] = [
        Jelly(homeX: 0.80, homeY: 0.15, size: 0.040, depth: 0.34, seed: 5.2, strands: 4),
        Jelly(homeX: 0.26, homeY: 0.90, size: 0.050, depth: 0.42, seed: 4.1, strands: 4),
        Jelly(homeX: 0.20, homeY: 0.27, size: 0.060, depth: 0.52, seed: 2.2, strands: 5),
        Jelly(homeX: 0.72, homeY: 0.68, size: 0.105, depth: 0.90, seed: 0.0, strands: 7)
    ]

    /// Share of a pulse used for closing the bell; the rest is opening and gliding.
    private static let stroke = 0.26
    /// Pulse cycles the closing needs to travel one bell radius down the tentacles.
    private static let waveDelay = 0.06
    private static let tentacleSteps = 8

    static func draw(in context: GraphicsContext, size: CGSize, time: Double) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(background))
        guard size.width > 40, size.height > 40 else { return }
        for jelly in jellies {
            draw(jelly, in: context, size: size, time: time)
        }
    }

    // MARK: Motion

    private static func fraction(_ value: Double) -> Double {
        value - value.rounded(.down)
    }

    private static func smooth(_ from: Double, _ to: Double, _ value: Double) -> Double {
        let t = min(1, max(0, (value - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    /// How far the bell is closed (0 = open, 1 = closed) at a point of the pulse: quick closing, slower opening.
    private static func squeeze(at cycle: Double) -> Double {
        let c = fraction(cycle)
        if c < stroke {
            return 0.5 - 0.5 * cos(.pi * c / stroke)
        }
        let open = min(1, (c - stroke) / 0.62)
        return pow(1 - open, 3)
    }

    /// The bell fills with water while it opens and becomes a little wider than at rest for a moment.
    private static func refill(at cycle: Double) -> Double {
        let c = fraction(cycle)
        guard c >= stroke else { return 0 }
        let s = sin(.pi * min(1, (c - stroke) / 0.62))
        return s * s
    }

    // MARK: One jellyfish

    private static func draw(_ jelly: Jelly, in context: GraphicsContext, size: CGSize, time: Double) {
        let radius = jelly.size * min(size.height, size.width * 2)
        let cycle = fraction(time / jelly.period + jelly.seed * 0.29)
        let closed = squeeze(at: cycle)
        let filled = refill(at: cycle)

        // slow wandering around the home point (less for the ones further back)
        let reach = 0.5 + 0.5 * jelly.depth
        let wanderX = (0.08 * sin(time * 0.09 + jelly.seed) + 0.03 * sin(time * 0.041 + jelly.seed * 2.3)) * reach
        let wanderY = (0.07 * sin(time * 0.067 + jelly.seed * 1.7) + 0.03 * sin(time * 0.029 + jelly.seed)) * reach
        // leaning into the sideways drift, plus a slow wobble of its own
        let heading = 0.30 * cos(time * 0.09 + jelly.seed) * reach + 0.12 * sin(time * 0.21 + jelly.seed * 2.9)
        // every closing pushes it forward, then it glides and sinks back (no net movement over one pulse)
        let surge = (smooth(0, 0.7, cycle) - cycle) * 0.55 * radius

        let centreX = (jelly.homeX + wanderX) * size.width + sin(heading) * surge
        let centreY = (jelly.homeY + wanderY) * size.height - cos(heading) * surge

        var local = context
        local.translateBy(x: centreX, y: centreY)
        local.rotate(by: .radians(heading))

        let alpha = 0.08 + 0.17 * jelly.depth
        let width = (1 - 0.15 * closed + 0.035 * filled) * radius
        let height = (1 + 0.08 * closed - 0.02 * filled) * radius

        // tentacles first, so the bell covers their roots
        var thin = Path()
        for index in 0 ..< jelly.strands {
            let spread = jelly.strands == 1 ? 0 : Double(index) / Double(jelly.strands - 1) * 2 - 1
            addTentacle(
                to: &thin,
                start: spread * 0.82,
                length: 2.3 + Double((index * 7) % 5) * 0.32,
                phase: Double(index) * 1.37 + jelly.seed,
                cycle: cycle,
                time: time,
                radius: radius
            )
        }
        local.stroke(
            thin,
            with: .color(silver.opacity(alpha * 0.6)),
            style: StrokeStyle(lineWidth: max(0.75, radius * 0.03), lineCap: .round, lineJoin: .round)
        )

        // three wider, shorter arms in the middle
        var arms = Path()
        for index in 0 ..< 3 {
            addTentacle(
                to: &arms,
                start: Double(index - 1) * 0.26,
                length: 1.25 + Double(index) * 0.18,
                phase: Double(index) * 2.1 + jelly.seed + 0.7,
                cycle: cycle,
                time: time,
                radius: radius
            )
        }
        local.stroke(
            arms,
            with: .color(silver.opacity(alpha * 0.45)),
            style: StrokeStyle(lineWidth: max(1.5, radius * 0.09), lineCap: .round, lineJoin: .round)
        )

        // bell: a dome that becomes narrower and taller while it closes; soft rim, a glow inside
        let bell = dome(width: width, height: height, radius: radius)
        local.fill(bell, with: .color(silver.opacity(alpha * 0.5)))
        local.fill(
            dome(width: width * 0.62, height: height * 0.7, radius: radius * 0.62),
            with: .color(silver.opacity(alpha * (0.3 + 0.16 * closed)))
        )
        local.stroke(
            bell,
            with: .color(silver.opacity(alpha)),
            style: StrokeStyle(lineWidth: max(1, radius * 0.045), lineCap: .round, lineJoin: .round)
        )
    }

    private static func dome(width: Double, height: Double, radius: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: -width, y: 0))
        path.addCurve(
            to: CGPoint(x: width, y: 0),
            control1: CGPoint(x: -width, y: -1.25 * height),
            control2: CGPoint(x: width, y: -1.25 * height)
        )
        path.addCurve(
            to: CGPoint(x: -width, y: 0),
            control1: CGPoint(x: width * 0.5, y: 0.18 * radius),
            control2: CGPoint(x: -width * 0.5, y: 0.18 * radius)
        )
        path.closeSubpath()
        return path
    }

    /// Adds one tentacle. `start` and `length` are given in bell radii.
    private static func addTentacle(
        to path: inout Path,
        start: Double,
        length: Double,
        phase: Double,
        cycle: Double,
        time: Double,
        radius: Double
    ) {
        for step in 0 ... tentacleSteps {
            let along = Double(step) / Double(tentacleSteps)
            let below = along * length
            // the closing of the bell arrives later further down and pulls the tentacles together
            let pull = squeeze(at: cycle - below * waveDelay)
            let wobble = sin(below * 2.1 - time * 0.75 + phase) * (0.04 + 0.11 * along)
                + sin(below * 0.9 + time * 0.4 + phase) * 0.05 * along
            let point = CGPoint(
                x: (start * (1 - 0.3 * along) * (1 - 0.22 * pull) + wobble) * radius,
                y: (0.05 + below) * radius
            )
            if step == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
    }
}

#Preview {
    NovaBackdropView()
}
