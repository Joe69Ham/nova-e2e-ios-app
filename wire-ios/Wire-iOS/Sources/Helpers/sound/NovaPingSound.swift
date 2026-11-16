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

import AVFoundation
import avs
import WireLogging
import WireSyncEngine

/// Nova E2E: Ping-Ton (Joe, Build-10-Feedback: „Ping wird angezeigt, macht aber keinen Ton“).
///
/// Spielt `ping_from_me` / `ping_from_them` selbst ab, unabhängig vom AVS-Medienmanager (dessen Wiedergabe am Gerät
/// stumm blieb). Kategorie `.ambient`: mischt mit anderer Wiedergabe und bleibt bei Lautlos stumm.
/// Die Einstellung „Töne“ (Alle / Einige / Keine) gilt weiter.
enum NovaPingSound {

    static let isEnabled = true

    /// Ein eingehender Ping zählt als neu, wenn er höchstens so alt ist (Wire: 1 s – über den eigenen Server mit
    /// Entschlüsselung kommt er oft später an, dann blieb er stumm).
    static let incomingMaxAge: TimeInterval = 10

    private static var player: AVAudioPlayer?

    static func play(fromSelf: Bool) {
        guard AVSMediaManager.sharedInstance()?.intensityLevel != AVSIntensityLevel.none else { return }
        let name = fromSelf ? "ping_from_me" : "ping_from_them"
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a", subdirectory: "audio-notifications")
        else {
            WireLogger.avs.warn("NovaPingSound: \(name).m4a fehlt")
            return
        }
        DispatchQueue.main.async {
            do {
                let session = AVAudioSession.sharedInstance()
                if session.category != .playAndRecord {
                    try session.setCategory(.ambient, options: [.mixWithOthers])
                    try session.setActive(true)
                }
                let neu = try AVAudioPlayer(contentsOf: url)
                neu.prepareToPlay()
                neu.play()
                player = neu
            } catch {
                WireLogger.avs.warn("NovaPingSound: \(error.localizedDescription)")
            }
        }
    }
}
