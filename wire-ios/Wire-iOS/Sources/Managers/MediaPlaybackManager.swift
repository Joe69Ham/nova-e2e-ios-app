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

import avs
import Foundation
import WireLogging
import WireSyncEngine
import WireSystem

/// An object that observes changes in the media playback manager.
protocol MediaPlaybackManagerChangeObserver: AnyObject {
    /// The state of the active media player changes.
    func activeMediaPlayerStateDidChange()
}

extension Notification.Name {
    static let mediaPlaybackManagerPlayerStateChanged = Notification
        .Name("MediaPlaybackManagerPlayerStateChangedNotification")
    static let activeMediaPlayerChanged = Notification.Name("activeMediaPlayerChanged")
}

/// This object is an interface for AVS to control conversation media playback
final class MediaPlaybackManager: NSObject, AVSMedia {

    private let userSession: UserSession
    var audioTrackPlayer: AudioTrackPlayer

    private(set) weak var activeMediaPlayer: MediaPlayer? {
        didSet {
            NotificationCenter.default.post(name: .activeMediaPlayerChanged, object: activeMediaPlayer)
        }
    }

    weak var changeObserver: MediaPlaybackManagerChangeObserver?
    var name: String!

    weak var delegate: AVSMediaDelegate?
    /// Anruf in irgendeiner Unterhaltung. Die Zelle und der offene Chat sehen ihn nicht immer.
    private var anrufZustandToken: AnyObject?

    var volume: Float = 0

    var looping: Bool {
        get {
            false
        }

        set {
            /// no-op
        }
    }

    var playbackMuted: Bool {
        get {
            false
        }

        set {
            /// no-op
        }
    }

    var recordingMuted: Bool = false

    init(
        name: String?,
        userSession: UserSession
    ) {
        self.userSession = userSession
        self.audioTrackPlayer = AudioTrackPlayer(userSession: userSession)
        super.init()

        self.name = name
        audioTrackPlayer.mediaPlayerDelegate = self
        if let session = userSession as? ZMUserSession {
            anrufZustandToken = WireCallCenterV3.addCallStateObserver(
                observer: self,
                contextProvider: session
            )
        }
    }

    // MARK: - AVSMedia

    func play() {
        // AUDIO-557 workaround for AVSMediaManager calling play after we say we started to play.
        if activeMediaPlayer?.state != .playing {
            activeMediaPlayer?.play()
        }
    }

    func pause() {
        // AUDIO-557 workaround for AVSMediaManager calling pause after we say we are paused.
        if activeMediaPlayer?.state == .playing {
            activeMediaPlayer?.pause()
        }
    }

    func stop() {
        // AUDIO-557 workaround for AVSMediaManager calling stop after we say we are stopped.
        if activeMediaPlayer?.state != .completed {
            activeMediaPlayer?.stop()
        }
    }

    func resume() {
        activeMediaPlayer?.play()
    }

    func reset() {
        audioTrackPlayer.stop()

        audioTrackPlayer = AudioTrackPlayer(userSession: userSession)
        audioTrackPlayer.mediaPlayerDelegate = self
    }

    /// Unterhaltung ist wirklich weg oder ein Anruf übernimmt den Ton (Joe 03.12., 07.12.).
    /// `stop()` allein lässt den aktiven Player stehen, solange Pause kein `.completed` meldet.
    /// Der Track-Player wird zusätzlich geleert, auch wenn er noch nicht als aktiv gemeldet ist.
    /// Danach ist er leer, die Liste zeigt `.playingMedia` nicht mehr, und nichts setzt fort.
    func beendeWeilUnterhaltungVerlassenWird() {
        stop()
        audioTrackPlayer.stop()
        activeMediaPlayer = nil
    }
}

extension MediaPlaybackManager: WireCallCenterCallStateObserver {

    func callCenterDidChange(
        callState: CallState,
        conversation: ZMConversation,
        caller: UserType,
        timestamp: Date?,
        previousCallState: CallState?
    ) {
        // Chat der Wiedergabe spielt keine Rolle: ein Anruf in einer anderen Unterhaltung stoppt genauso.
        guard NovaSprachabbruch.sollWegenAnrufStoppen(callState) else { return }
        let laeuft = activeMediaPlayer != nil || audioTrackPlayer.sourceMessage != nil
        guard laeuft else { return }
        beendeWeilUnterhaltungVerlassenWird()
    }
}

extension MediaPlaybackManager: MediaPlayerDelegate {
    func mediaPlayer(_ mediaPlayer: MediaPlayer, didChangeTo state: MediaPlayerState) {
        WireLogger.ui.debug("mediaPlayer changed state: \(state)")

        changeObserver?.activeMediaPlayerStateDidChange()

        switch state {
        case .playing:
            if activeMediaPlayer !== mediaPlayer {
                activeMediaPlayer?.pause()
            }
            delegate?.didStartPlaying(self)
            activeMediaPlayer = mediaPlayer
        case .paused:
            delegate?.didPausePlaying(self)
        case .completed:
            if activeMediaPlayer === mediaPlayer {
                activeMediaPlayer = nil
            }
            delegate?.didFinishPlaying(self) // this interfers with the audio session
        case .error:
            delegate?.didFinishPlaying(self) // this interfers with the audio session
        default:
            break
        }

        NotificationCenter.default.post(name: .mediaPlaybackManagerPlayerStateChanged, object: mediaPlayer)

    }
}
