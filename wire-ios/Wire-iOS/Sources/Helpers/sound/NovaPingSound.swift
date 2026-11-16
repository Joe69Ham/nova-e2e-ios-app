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

import AudioToolbox
import avs
import WireLogging
import WireSyncEngine

/// Nova E2E: Ping-Ton (Joe, Build-10-Feedback: „Ping wird angezeigt, macht aber keinen Ton“).
///
/// Spielt den Ping als System-Ton (Audio Toolbox) ab. Das fasst die Audio-Sitzung der App NICHT an: Build 11 stellte
/// sie für den Ping auf `.ambient` um, danach nahm die Sprachnachricht nichts mehr auf (flache Welle, Joe 16.11.2026).
/// System-Töne bleiben bei Lautlos stumm. Die Einstellung „Töne“ (Alle / Einige / Keine) gilt weiter.
/// Die Töne sind die Wire-Pings (`ping_from_me` / `ping_from_them`) als CAF (IMA4) neben dieser Datei.
enum NovaPingSound {

    static let isEnabled = true

    /// Ein eingehender Ping zählt als neu, wenn er höchstens so alt ist (Wire: 1 s – über den eigenen Server mit
    /// Entschlüsselung kommt er oft später an, dann blieb er stumm).
    static let incomingMaxAge: TimeInterval = 10

    private static var soundIDs: [String: SystemSoundID] = [:]

    static func play(fromSelf: Bool) {
        guard AVSMediaManager.sharedInstance()?.intensityLevel != AVSIntensityLevel.none else { return }
        let name = fromSelf ? "nova_ping_from_me" : "nova_ping_from_them"
        DispatchQueue.main.async {
            if let id = soundIDs[name] {
                AudioServicesPlaySystemSound(id)
                return
            }
            guard let url = Bundle.main.url(forResource: name, withExtension: "caf") else {
                WireLogger.avs.warn("NovaPingSound: \(name).caf fehlt")
                return
            }
            var id: SystemSoundID = 0
            let status = AudioServicesCreateSystemSoundID(url as CFURL, &id)
            guard status == kAudioServicesNoError else {
                WireLogger.avs.warn("NovaPingSound: Ton nicht ladbar (\(status))")
                return
            }
            soundIDs[name] = id
            AudioServicesPlaySystemSound(id)
        }
    }
}
