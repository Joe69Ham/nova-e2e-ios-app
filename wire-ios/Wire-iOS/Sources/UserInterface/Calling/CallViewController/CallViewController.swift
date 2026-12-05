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
import UIKit
import WireCommonComponents
import WireLogging
import WireSyncEngine

protocol CallViewControllerDelegate: AnyObject {
    func callViewControllerDidDisappear(
        _ callController: CallViewController,
        for conversation: ZMConversation?
    )
    /// 1:1-Video ist verbunden. Das Design-D-Blatt schließt, das laufende Vollbild kommt darüber.
    func callViewControllerNeedsEstablishedVideoLayout(_ callController: CallViewController)
}

extension CallViewControllerDelegate {
    func callViewControllerNeedsEstablishedVideoLayout(_ callController: CallViewController) {}
}

final class CallViewController: UIViewController {

    weak var delegate: CallViewControllerDelegate?
    private var tapRecognizer: UITapGestureRecognizer!
    private let mediaManager: AVSMediaManagerInterface
    private let voiceChannel: VoiceChannel
    private var callInfoConfiguration: CallInfoConfiguration
    private var preferedVideoPlaceholderState: CallVideoPlaceholderState = .statusTextHidden
    private let callInfoRootViewController: CallInfoRootViewController
    private weak var overlayTimer: Timer?
    private let hapticsController = CallHapticsController()
    private let isOverlayEnabled: Bool

    private var classification: SecurityClassification? = .none {
        didSet { updateConfiguration() }
    }

    private var voiceChannelObserverTokens: [Any] = []
    private var conversationObserverToken: Any?
    /// Nachtest 02.12. (Mitte: „L“ statt Profilbild): Foto nachladen, sobald es heruntergeladen ist.
    private var novaHeroImageObserver: NovaHeroImageObserver?
    private var callGridConfiguration: CallGridConfiguration
    private let callGridViewController: CallGridViewController
    private var cameraType: CaptureDevice = .front
    /// Nova E2E (Fehler 7): iOS-Kameraabfrage aus dem Kameraknopf ist offen.
    private var isAwaitingCameraPermission = false
    private var singleTapRecognizer: UITapGestureRecognizer!
    private var doubleTapRecognizer: UITapGestureRecognizer!

    private var isInteractiveDismissal = false
    /// One settings hint per accepted call when the microphone is already denied.
    private var didOfferMicrophoneSettingsHint = false
    /// Wechsel auf das laufende Video-Layout ist schon angestoßen.
    private var novaDidRequestEstablishedVideoLayout = false
    /// Dieses Blatt wird nur ersetzt. Die Kamera nicht nebenbei auf Pause stellen.
    private var novaSuppressVideoPause = false

    let userSession: UserSession

    var conversation: ZMConversation? {
        voiceChannel.conversation
    }

    private var proximityMonitorManager: ProximityMonitorManager?

    private var permissions: CallPermissionsConfiguration {
        callInfoConfiguration.permissions
    }

    private static var userEnabledCBR: Bool {
        Settings.shared[.callingConstantBitRate] == true
    }

    weak var configurationObserver: CallInfoConfigurationObserver?

    init(
        voiceChannel: VoiceChannel,
        selfUser: UserType,
        proximityMonitorManager: ProximityMonitorManager? = ZClientViewController.shared?.proximityMonitorManager,
        mediaManager: AVSMediaManagerInterface = AVSMediaManager.sharedInstance(),
        permissionsConfiguration: CallPermissionsConfiguration = CallPermissions(),
        isOverlayEnabled: Bool = true,
        userSession: UserSession
    ) {
        self.voiceChannel = voiceChannel
        self.mediaManager = mediaManager
        self.proximityMonitorManager = proximityMonitorManager
        self.callGridConfiguration = CallGridConfiguration(voiceChannel: voiceChannel)
        self.isOverlayEnabled = isOverlayEnabled
        self.userSession = userSession

        if let participants = voiceChannel.conversation?.participants {
            self.classification = userSession.classification(users: participants, conversationDomain: nil)
        }

        self.callInfoConfiguration = CallInfoConfiguration(
            voiceChannel: voiceChannel,
            preferedVideoPlaceholderState: preferedVideoPlaceholderState,
            permissions: permissionsConfiguration,
            cameraType: cameraType,
            mediaManager: mediaManager,
            userEnabledCBR: CallViewController.userEnabledCBR,
            classification: classification,
            selfUser: selfUser
        )

        self.callInfoRootViewController = CallInfoRootViewController(
            configuration: callInfoConfiguration,
            selfUser: userSession.selfUser,
            userSession: userSession
        )

        self.callGridViewController = CallGridViewController(
            voiceChannel: voiceChannel,
            configuration: callGridConfiguration,
            isFederationEnabled: userSession.resolvedBackendMetadata.isFederationEnabled,
            userSession: userSession
        )

        super.init(nibName: nil, bundle: nil)
        callInfoRootViewController.delegate = self
        callGridViewController.delegate = self

        setupObservers()

        proximityMonitorManager?.stateChanged = { [weak self] raisedToEar in
            self?.proximityStateDidChange(raisedToEar)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActiveWhileInCall),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        disableVideoIfNeeded()

        setupViews()
        createConstraints()

        updateConfiguration()

        self.singleTapRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTapRecognizer.numberOfTapsRequired = 1
        if isOverlayEnabled {
            view.addGestureRecognizer(singleTapRecognizer)
        } else {
            callInfoRootViewController.view.alpha = 0
        }

        self.doubleTapRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTapRecognizer.numberOfTapsRequired = 2
        view.addGestureRecognizer(doubleTapRecognizer)

        singleTapRecognizer.require(toFail: doubleTapRecognizer)
    }

    @objc
    private func handleSingleTap(_ sender: UITapGestureRecognizer) {

        guard canHideOverlay else { return }

        if let overlay = callGridViewController.previewOverlay,
           overlay.point(inside: sender.location(in: overlay), with: nil), !isOverlayVisible {
            return
        }
        toggleOverlayVisibility()
    }

    @objc
    func handleDoubleTap(_ sender: UITapGestureRecognizer) {
        guard !isOverlayVisible else { return }

        callGridViewController.handleDoubleTap(gesture: sender)
    }

    deinit {
        AVSMediaManagerClientChangeNotification.remove(self)
        NotificationCenter.default.removeObserver(self)
        stopOverlayTimer()
    }

    private func setupApplicationStateObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(
                resumeVideoIfNeeded
            ),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(
                pauseVideoIfNeeded
            ),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateVideoStatusPlaceholder()
        AVSMediaManagerClientChangeNotification.add(self)
        proximityMonitorManager?.startListening()
        resumeVideoIfNeeded()
        setupApplicationStateObservers()
        updateIdleTimer()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        offerMicrophoneSettingsHintAfterAcceptIfNeeded()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        proximityMonitorManager?.stopListening()
        if !novaSuppressVideoPause {
            pauseVideoIfNeeded()
        }
        isInteractiveDismissal = transitionCoordinator?.isInteractive == true
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        UIApplication.shared.isIdleTimerDisabled = false

        if isInteractiveDismissal {
            delegate?.callViewControllerDidDisappear(self, for: conversation)
        }
    }

    func reloadGrid() {
        callGridViewController.reloadGridData()
    }

    override func accessibilityPerformEscape() -> Bool {
        guard let delegate else { return false }
        delegate.callViewControllerDidDisappear(self, for: conversation)
        return true
    }

    override var prefersStatusBarHidden: Bool {
        !isOverlayVisible
    }

    @objc
    private func resumeVideoIfNeeded() {
        guard voiceChannel.videoState.isPaused else { return }
        // Nova E2E (Fehler 7): ohne Kamera-Erlaubnis nie auf „gestartet“ setzen.
        guard permissions.canAcceptVideoCalls else { return }
        voiceChannel.videoState = .started
        updateConfiguration()
    }

    @objc
    private func pauseVideoIfNeeded() {
        guard voiceChannel.videoState.isSending else { return }
        // Nova E2E (Fehler 7, Grok 30.11.): Ohne Kamera-Erlaubnis läuft keine Kamera – nicht auf `.paused` setzen, sonst
        // bleibt der Zustand nach „Erlauben“ in `.paused` hängen (Fortsetzen prüft die Erlaubnis).
        guard permissions.canAcceptVideoCalls else { return }
        voiceChannel.videoState = .paused
        updateConfiguration()
    }

    private func setupViews() {
        if isOverlayEnabled {
            [callGridViewController, callInfoRootViewController].forEach(addToSelf)
        } else {
            addToSelf(callGridViewController)
        }

        view.backgroundColor = .clear
    }

    private func createConstraints() {
        NSLayoutConstraint.activate([
            callGridViewController.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            callGridViewController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            callGridViewController.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            callGridViewController.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)
        ])
        if isOverlayEnabled {
            callInfoRootViewController.view.fitIn(view: view)
        }
    }

    private func setupObservers() {
        voiceChannelObserverTokens += [
            voiceChannel.addCallStateObserver(self),
            voiceChannel.addParticipantObserver(self),
            voiceChannel.addConstantBitRateObserver(self),
            voiceChannel.addMuteStateObserver(self),
            voiceChannel.addActiveSpeakersObserver(self)
        ]

        guard
            let conversation,
            conversation.managedObjectContext != nil
        else {
            return
        }

        conversationObserverToken = ConversationChangeInfo.add(observer: self, for: conversation)
    }

    private func minimizeOverlay() {
        delegate?.callViewControllerDidDisappear(self, for: conversation)
    }

    private lazy var establishingCallStatusView = EstablishingCallStatusView()
    /// Höhe der Navigationsleiste über dem Audio-Anrufbildschirm (UINavigationBar: iPhone 44 pt, iPad 50 pt).
    private var novaAudioNavigationBarHeight: CGFloat {
        traitCollection.userInterfaceIdiom == .pad ? 50 : 44
    }
    /// Nova E2E (01.12.): unsichtbarer Nachbau des Audio-Stapels (CallInfoViewController), damit der Video-Kreis vor dem
    /// Verbinden genau dort sitzt, wo der Audio-Kreis säße (gleiche Schrift-/Knopfhöhen, gleiche Größe).
    private var phoneHeroReference: (
        stack: UIStackView, status: CallStatusViewController, actions: CallActionsView, large: Bool
    )?
    private var phoneHeroReferenceSize: CGFloat?

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let large = NovaCallLayout.prefersLarge(traitCollection)
        // Nicht `isVideoCall`: vor dem Verbinden meldet die Konfiguration „kein Video“ (Kamera bleibt aus, Datenschutz-Fix),
        // der Nachbau wurde dadurch nie gebaut (Messung 01.12.). Maßgeblich ist der Video-Bildschirm (kein Audio-Overlay).
        if traitCollection.verticalSizeClass == .compact || isOverlayEnabled {
            removePhoneHeroReference()
        }
        guard establishingCallStatusView.superview != nil,
              voiceChannel.conversation?.conversationType == .oneOnOne,
              !isOverlayEnabled,
              traitCollection.verticalSizeClass != .compact,
              let container = parent as? CallingBottomSheetViewController else { return }

        // Größe wie der Audio-Kreis: Telefon und schmales iPad-Fenster 40 % der kürzeren Seite,
        // groß (iPad, aufgeklapptes Faltgerät) 40 % der Breite, höchstens 420 pt.
        let width = container.view.bounds.width > 0 ? container.view.bounds.width : UIScreen.main.bounds.width
        let heroSize = large
            ? min(width * UserImageViewContainer.novaPadHeroFraction, UserImageViewContainer.novaPadMaxSize)
            : UserImageViewContainer.phoneHeroDiameter(fitting: container.view)
        if let reference = phoneHeroReference,
           reference.large != large || abs((phoneHeroReferenceSize ?? -1) - heroSize) > 0.5 {
            removePhoneHeroReference()
        }
        guard phoneHeroReference == nil else { return }

        // Wie Audio aussähe: ohne Video und ohne „Sprecher/Alle“-Umschalter (den gibt es nur im Video, eine Zeile mehr).
        let audioConfiguration = NovaAudioReferenceConfiguration(base: callInfoConfiguration)
        let status = CallStatusViewController(configuration: audioConfiguration)
        let actions = CallActionsView()
        let top = UIView()
        let hero = UIView()
        let bottom = UIView()
        addChild(status)
        // Grok R2 HOCH 2: iPad wie CallInfoViewController.updateArrangement – Block senkrecht mittig.
        let centered = CallInfoViewController.novaCentersBlock(traitCollection)
        let stack = UIStackView(arrangedSubviews: centered
            ? [top, hero, status.view, actions, bottom]
            : [top, hero, status.view, bottom, actions])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = CallInfoViewController.stackSpacing
        if centered { stack.setCustomSpacing(CallInfoViewController.novaCenteredActionsSpacing, after: status.view) }
        stack.isHidden = true
        stack.isUserInteractionEnabled = false
        stack.accessibilityElementsHidden = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        status.didMove(toParent: self)
        status.view.setContentHuggingPriority(.required, for: .vertical)
        // Wie im echten Audio-Stapel: nur die Abstandhalter wachsen/schrumpfen, Status und Knöpfe behalten ihre Höhe.
        // (Gerätetest 01.12.: ohne das dehnte sich die Knopfleiste mit, der Video-Kreis saß 112 pt zu hoch.)
        [top, bottom].forEach {
            $0.setContentHuggingPriority(.defaultLow, for: .vertical)
            $0.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        }
        actions.setContentHuggingPriority(.required, for: .vertical)
        actions.setContentCompressionResistancePriority(.required, for: .vertical)
        status.view.setContentCompressionResistancePriority(.required, for: .vertical)
        status.applyLargeLayout(large)
        // Referenz zuerst merken: `actions.update` löst ein Layout aus, das sonst einen zweiten Stapel bauen würde.
        phoneHeroReferenceSize = heroSize
        phoneHeroReference = (stack, status, actions, large)
        let safeArea = container.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            // Audio liegt in einem Navigation-Controller: dessen sicherer Bereich beginnt unter der Leiste (Pfeil).
            stack.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: novaAudioNavigationBarHeight),
            stack.bottomAnchor.constraint(
                equalTo: safeArea.bottomAnchor, constant: -CallInfoViewController.stackBottomInset
            ),
            stack.leadingAnchor.constraint(equalTo: container.view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.view.trailingAnchor),
            // Gemessen im echten Audio-Stapel (01.12.): der untere Abstandhalter bleibt 0, der obere nimmt den ganzen Rest –
            // der Kreis hängt also von unten an Status und Knöpfen.
            hero.heightAnchor.constraint(equalToConstant: heroSize + 16)
        ])
        NSLayoutConstraint.activate(centered
            ? [
                top.heightAnchor.constraint(equalTo: bottom.heightAnchor),
                top.heightAnchor.constraint(greaterThanOrEqualToConstant: CallInfoViewController.novaLogoClearance)
            ]
            : [bottom.heightAnchor.constraint(equalToConstant: 0)])
        status.configuration = audioConfiguration
        UIView.performWithoutAnimation {
            actions.update(with: audioConfiguration)
        }
        // Status und Knöpfe auf ihre kompakte Höhe festlegen (ohne Eigengröße dehnt der Stapel sonst die Knopfleiste statt
        // der Abstandhalter); im echten Audio-Stapel sitzen beide kompakt, nur die Abstandhalter wachsen.
        let statusHeight = status.view.heightAnchor.constraint(equalToConstant: 0).withPriority(.required - 1)
        let actionsHeight = actions.heightAnchor.constraint(equalToConstant: 0).withPriority(.required - 1)
        NSLayoutConstraint.activate([statusHeight, actionsHeight])
        phoneHeroReferenceHeights = (statusHeight, actionsHeight, width)
        updatePhoneHeroReferenceHeights()
        establishingCallStatusView.alignPhoneHero(to: hero, size: heroSize)
    }

    private var phoneHeroReferenceHeights: (status: NSLayoutConstraint, actions: NSLayoutConstraint, width: CGFloat)?

    /// Kompakte Höhe von Status und Knöpfen des Nachbaus (ändert sich mit dem Anrufzustand, z. B. „Annehmen“).
    private func updatePhoneHeroReferenceHeights() {
        guard let reference = phoneHeroReference, let heights = phoneHeroReferenceHeights else { return }
        let fit = { (v: UIView) -> CGFloat in
            v.systemLayoutSizeFitting(
                CGSize(width: heights.width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            ).height
        }
        // Eigene Höhenvorgabe beim Messen abschalten, sonst drückt sie das Ergebnis (gemessen 01.12.: 46 pt zu tief).
        NSLayoutConstraint.deactivate([heights.status, heights.actions])
        let statusHeight = fit(reference.status.view)
        let actionsHeight = fit(reference.actions)
        heights.status.constant = statusHeight
        heights.actions.constant = actionsHeight
        NSLayoutConstraint.activate([heights.status, heights.actions])
    }

    private func removePhoneHeroReference() {
        guard let reference = phoneHeroReference else { return }
        phoneHeroReferenceHeights = nil
        phoneHeroReferenceSize = nil
        establishingCallStatusView.restoreHeroPlacement()
        reference.status.willMove(toParent: nil)
        reference.stack.removeFromSuperview()
        reference.status.removeFromParent()
        phoneHeroReference = nil
    }

    private func acceptDegradedCall() {
        guard let userSession = userSession as? ZMUserSession else { return }

        userSession.enqueue {
            self.voiceChannel.continueByDecreasingConversationSecurity(userSession: userSession)
        } completionHandler: {
            self.conversation?.joinCall()
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateConfiguration() {
        if novaShouldLeaveForEstablishedVideo() {
            novaSwapToEstablishedVideoLayoutIfNeeded()
            return
        }
        callInfoConfiguration = CallInfoConfiguration(
            voiceChannel: voiceChannel,
            preferedVideoPlaceholderState: preferedVideoPlaceholderState,
            permissions: permissions,
            cameraType: cameraType,
            mediaManager: mediaManager,
            userEnabledCBR: CallViewController.userEnabledCBR,
            classification: classification,
            selfUser: userSession.selfUser
        )

        callInfoRootViewController.configuration = callInfoConfiguration
        // Testrunde 2 (Joe): Knöpfe blenden nie aus → das Raster gilt als „bedeckt“, sonst bleibt das Namensschild
        // unter der Karte sichtbar. Die Warnung vor schlechter Verbindung folgt diesem Zustand nicht mehr:
        // ohne Ausblenden der Knöpfe käme sie sonst nie zurück.
        if isOverlayEnabled, Self.novaKeepsControlsVisible {
            callGridViewController.showsNetworkQualityWhenCovered = true
            callGridViewController.isCovered = isOverlayVisible && callInfoConfiguration.isVideoCall
        } else if !isOverlayEnabled, voiceChannel.conversation?.conversationType == .oneOnOne {
            // 1:1-Video im unteren Blatt: Name/Zeit/E2E stehen in der Kopfzeile, daher keine Namensschilder
            // auf den Kacheln. Die Verbindungsqualität bleibt sichtbar. Gruppen bleiben unverändert.
            var established = false
            if case .established = callInfoConfiguration.state { established = true }
            callGridViewController.showsNetworkQualityWhenCovered = true
            callGridViewController.isCovered = established && callInfoConfiguration.isVideoCall
        } else {
            callGridViewController.showsNetworkQualityWhenCovered = false
        }
        callGridConfiguration = CallGridConfiguration(voiceChannel: voiceChannel)
        callGridViewController.configuration = callGridConfiguration
        updateOverlayAfterStateChanged()
        updateIdleTimer()
        configurationObserver?.didUpdateConfiguration(configuration: callInfoConfiguration)
        showIncomingCallStatusViewIfNeeded(forConfiguration: callInfoConfiguration)
    }

    private func showIncomingCallStatusViewIfNeeded(forConfiguration configuration: CallInfoConfiguration) {
        let state = configuration.state
        // The in-app call screen already shows the name, photo and status. This overlay would cover that screen.
        guard !isOverlayEnabled, state.requiresShowingStatusView else {
            removePhoneHeroReference()
            establishingCallStatusView.removeFromSuperview()
            return
        }
        // Nova E2E (30.11.): Das Profilbild wurde ausgeblendet, weil dahinter die eigene Kamera-Vorschau lief. Vor stehender
        // Verbindung gibt es diese Vorschau nicht mehr (Datenschutz) – dann den Kreis zeigen statt schwarzem Bildschirm.
        // Nur im 1:1-Anruf: In Gruppen war der Kreis bisher (Layoutfehler, 0×0) nie sichtbar – so lassen (Regel 7).
        let isOneOnOneCall = voiceChannel.conversation?.conversationType == .oneOnOne
        establishingCallStatusView.setProfileImage(
            hidden: !isOneOnOneCall
                || (configuration.mediaState.isSendingVideo && !voiceChannel.isNovaVideoNotYetConnected)
        )
        phoneHeroReference?.status.configuration = NovaAudioReferenceConfiguration(base: configuration)
        UIView.performWithoutAnimation {
            phoneHeroReference?.actions.update(with: NovaAudioReferenceConfiguration(base: configuration))
        }
        updatePhoneHeroReferenceHeights()
        establishingCallStatusView.updateState(state: state)
        establishingCallStatusView.setTitle(title: configuration.title)
        guard establishingCallStatusView.superview == nil else { return }
        // Nova E2E (30.11.): Platzhalter-Initialen aus dem angezeigten Namen (wie im Chat-Kopf, z. B. „N3“), unabhängig
        // davon, ob das Gegenüber-Objekt schon aufgelöst ist; ein geladenes Foto ersetzt sie.
        establishingCallStatusView.setInitials(Self.novaInitials(from: configuration.title), color: nil)
        establishingCallStatusView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(establishingCallStatusView)
        NSLayoutConstraint.activate(
            NSLayoutConstraint.forView(view: establishingCallStatusView, inContainer: view, withInsets: .zero)
        )
        // Nova E2E (30.11.): Bei ausgehenden Anrufen liefert getSecondParticipant() oft nichts (participants ist keine
        // Liste) – dann das Gegenüber aus dem 1:1-Chat nehmen, sonst bliebe der Kreis leer.
        let isOneOnOne = voiceChannel.conversation?.conversationType == .oneOnOne
        // Fallback nur im 1:1-Chat (in Gruppen wäre „irgendein anderes Mitglied“ falsch, Codex 30.11.).
        let counterpart = voiceChannel.getSecondParticipant()
            ?? (isOneOnOne ? voiceChannel.conversation?.connectedUser : nil)
            ?? (isOneOnOne ? voiceChannel.conversation?.localParticipants.first { !$0.isSelfUser } : nil)
        guard let user = counterpart,
              let session = userSession as? ZMUserSession else { return }
        // Nova E2E (30.11.): Initialen als Platzhalter, bis (falls vorhanden) das Foto geladen ist.
        if let initials = user.initials, !initials.isEmpty {
            establishingCallStatusView.setInitials(initials, color: user.accentColor)
        }
        let loadPhoto = { [weak self, weak session] in
            guard let session else { return }
            user.fetchProfileImage(
                session: session,
                imageCache: UIImage.defaultUserImageCache,
                sizeLimit: UserImageView.Size.big.rawValue, // wie der Audio-Kreis (208 pt)
                isDesaturated: false,
                completion: { [weak self] image, _ in
                    guard let image else { return }
                    self?.establishingCallStatusView.setProfileImage(image: image)
                    self?.novaHeroImageObserver = nil
                }
            )
        }
        // Beim Klingeln ist das große Foto oft noch nicht geladen: fetchProfileImage stößt den Download nur an und
        // liefert nil – wie `UserImageView` auf die Benutzeränderung warten und dann erneut laden.
        if !ProcessInfo.processInfo.isRunningTests {
            novaHeroImageObserver = NovaHeroImageObserver(user: user, session: session, onImage: loadPhoto)
        }
        loadPhoto()
    }

    /// Erste Buchstaben des ersten und letzten Wortes (wie Wire-Initialen).
    private static func novaInitials(from name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace })
        guard let first = words.first?.first else { return "" }
        guard words.count > 1, let last = words.last?.first else { return String(first) }
        return String([first, last])
    }

    private func updateIdleTimer() {
        let disabled = callInfoConfiguration.disableIdleTimer
        UIApplication.shared.isIdleTimerDisabled = disabled
        WireLogger.calling.debug("Updated idle timer: \(disabled ? "disabled" : "enabled")")
    }

    private func alertVideoUnavailable() {
        guard voiceChannel.videoState == .stopped else { return }

        if !callInfoConfiguration.permissions.canAcceptVideoCalls {
            present(UIAlertController.cameraPermissionAlert(), animated: true)
        } else {
            presentLegacyAlertIfNeeded()
        }
    }

    private func presentLegacyAlertIfNeeded() {
        guard
            !voiceChannel.isConferenceCall,
            voiceChannel.isLegacyGroupVideoParticipantLimitReached
        else {
            return
        }

        let alert = UIAlertController(
            title: L10n.Localizable.Call.Video.TooMany.Alert.title,
            message: L10n.Localizable.Call.Video.TooMany.Alert.message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(
            title: L10n.Localizable.General.ok,
            style: .cancel
        ))

        present(alert, animated: true)
    }

    func toggleVideoState() {
        // Nova E2E (Fehler 7, 30.11.): Ohne Kamera-Erlaubnis zeigt der Knopf immer „Kamera einschalten“ – auch wenn der
        // Zustand bei einem eingehenden Videoanruf schon `.started` ist. Ein Tipp heißt dann immer „einschalten“: erst
        // fragen, nach „Erlauben“ `.started` setzen, solange der Nutzer noch im Anruf ist. Vorher wurde das Ergebnis der
        // Abfrage verworfen bzw. `.started` zu `.stopped` umgeschaltet – die Kamera blieb aus. Weitere Tipps während der
        // offenen Abfrage werden ignoriert.
        if !permissions.canAcceptVideoCalls {
            guard !isAwaitingCameraPermission else { return }
            isAwaitingCameraPermission = true
            permissions.requestOrWarnAboutVideoPermission { [weak self] granted in
                guard let self else { return }
                isAwaitingCameraPermission = false
                if granted, isSelfInCall {
                    applyVideoState(.started)
                } else {
                    disableVideoIfNeeded()
                    updateVideoStatusPlaceholder()
                }
            }
            return
        }

        applyVideoState(voiceChannel.videoState.toggledState)
    }

    /// Nova E2E (Fehler 7): Nutzer ist selbst im Anruf (ausgehend, angenommen oder verbunden). `.incoming` zählt nicht:
    /// Nach dem Verlassen eines Gruppenanrufs steht der Zustand wieder auf `.incoming`.
    private var isSelfInCall: Bool {
        switch voiceChannel.state {
        case .outgoing, .answered, .establishedDataChannel, .established:
            return true
        case .none, .incoming, .terminating, .mediaStopped, .unknown:
            return false
        }
    }

    private func applyVideoState(_ newState: VideoState) {
        preferedVideoPlaceholderState = newState == .stopped ? .statusTextHidden : .hidden
        voiceChannel.videoState = newState
        updateConfiguration()
    }

    private func toggleCameraAnimated() {
        toggleCameraType()
    }

    private func toggleCameraType() {
        do {
            let newType: CaptureDevice = cameraType == .front ? .back : .front
            try voiceChannel.setVideoCaptureDevice(newType)
            cameraType = newType
        } catch {
            WireLogger.calling.error("error toggling capture device: \(error)")
        }
    }

    /// Aktueller Kanal, nicht die zuletzt gezeichnete Konfiguration.
    /// Bildschirmfreigabe und eine schon gestoppte Kamera wechseln nicht.
    private func novaFlipCamera() {
        guard voiceChannel.videoState.novaSendsCamera,
              permissions.canAcceptVideoCalls else { return }
        toggleCameraAnimated()
        updateConfiguration()
        restartOverlayTimerIfNeeded()
    }

}

extension CallViewController: ZMConversationObserver {
    func conversationDidChange(_ changeInfo: ConversationChangeInfo) {
        guard
            changeInfo.participantsChanged,
            let participants = conversation?.participants
        else {
            return
        }

        classification = userSession.classification(users: participants, conversationDomain: nil)
    }
}

extension CallViewController: WireCallCenterCallStateObserver {

    func callCenterDidChange(
        callState: CallState,
        conversation: ZMConversation,
        caller: UserType,
        timestamp: Date?,
        previousCallState: CallState?
    ) {
        updateConfiguration()
        // „Mit Nachricht ablehnen“ liegt auf diesem Blatt. Schließt man es hier, nimmt UIKit nur den Dialog
        // mit und der Router hält das Klingel-Blatt für schon entfernt. Der Router schließt den ganzen Stapel.
        hideOverlayAfterCallEstablishedIfNeeded()
        hapticsController.updateCallState(callState)
        offerMicrophoneSettingsHintAfterAcceptIfNeeded()
    }

    /// Nur ein echter Videoanruf, der gerade verbunden wurde. Ein Audioanruf mit später eingeschalteter Kamera bleibt.
    private func novaShouldLeaveForEstablishedVideo() -> Bool {
        guard isOverlayEnabled, !novaDidRequestEstablishedVideoLayout else { return false }
        guard case .established = voiceChannel.state else { return false }
        guard voiceChannel.isVideoCall else { return false }
        return voiceChannel.conversation?.conversationType == .oneOnOne
    }

    private func novaSwapToEstablishedVideoLayoutIfNeeded() {
        guard novaShouldLeaveForEstablishedVideo() else { return }
        novaDidRequestEstablishedVideoLayout = true
        novaSuppressVideoPause = true
        callInfoRootViewController.novaReleaseCameraPreview()
        delegate?.callViewControllerNeedsEstablishedVideoLayout(self)
    }

}

extension CallViewController: ActiveSpeakersObserver {
    func callCenterDidChangeActiveSpeakers() {
        updateConfiguration()
    }
}

// MARK: - WireCallCenterCallParticipantObserver

extension CallViewController: WireCallCenterCallParticipantObserver {

    func callParticipantsDidChange(
        conversation: ZMConversation,
        participants: [CallParticipant]
    ) {
        hapticsController.updateParticipants(participants)
        updateVideoGridPresentationModeIfNeeded(participants: participants)
        updateConfiguration() // Has to succeed updating the timestamps
    }

    private func updateVideoGridPresentationModeIfNeeded(participants: [CallParticipant]) {
        guard !participants.hasMoreThanTwoConnectedParticipants else { return }

        voiceChannel.videoGridPresentationMode = .allVideoStreams
    }
}

extension CallViewController: AVSMediaManagerClientObserver {

    func mediaManagerDidChange(_ notification: AVSMediaManagerClientChangeNotification!) {
        updateConfiguration()
    }

}

extension CallViewController: MuteStateObserver {

    func callCenterDidChange(muted: Bool) {
        updateConfiguration()
    }

}

extension CallViewController {

    /// CallKit answers without the in-app permission check. Once that call is accepted
    /// and the app is active, show the existing settings alert instead of failing quietly.
    @objc
    private func applicationDidBecomeActiveWhileInCall() {
        offerMicrophoneSettingsHintAfterAcceptIfNeeded()
    }

    private func offerMicrophoneSettingsHintAfterAcceptIfNeeded() {
        guard !didOfferMicrophoneSettingsHint else { return }
        guard UIApplication.shared.applicationState == .active else { return }
        switch voiceChannel.state {
        case .answered, .established, .establishedDataChannel:
            break
        default:
            return
        }
        guard UIApplication.wr_isMicrophoneAccessDenied() else { return }
        didOfferMicrophoneSettingsHint = true
        UIApplication.wr_presentMicrophoneSettingsHint(allowOverCallScreen: true)
    }

    /// - Parameter audioOnly: Nova E2E (Variante D): „Nur Audio“ – ohne Kamera-Abfrage beitreten, Kamera bleibt aus.
    private func acceptCallIfPossible(audioOnly: Bool = false) {
        guard let conversation else {
            fatalError("Trying to accept a call for a voice channel without conversation.")
        }

        let capturedCreatedAt = novaIncomingCallCreatedAt()
        permissions.requestOrWarnAboutAudioPermission { audioGranted in
            guard let userSession = self.userSession as? ZMUserSession else { return }
            guard audioGranted else {
                // Verweigerte Freigabe darf einen inzwischen neuen Anruf nicht auflegen.
                self.voiceChannel.rejectIfStillWaiting(
                    userSession: userSession,
                    capturedCreatedAt: capturedCreatedAt
                )
                return
            }

            conversation.confirmJoiningCallIfNeeded(alertPresenter: self, forceAlertModal: true) {
                // Nach dem Dialog nur annehmen, wenn genau dieser Anruf noch wartet.
                // Kein `joinVoiceChannel`: der fragt das Mikrofon noch einmal und fällt sonst auf `startCall` zurück.
                guard self.novaIsStillWaitingToAccept(capturedCreatedAt: capturedCreatedAt) else { return }
                if audioOnly {
                    // Grok HOCH 2: der eingehende Videoanruf hat videoState .started gespeichert – sonst schaltet
                    // handleEstablishedCall die Kamera nach dem Verbinden doch ein.
                    self.voiceChannel.videoState = .stopped
                    _ = self.voiceChannel.answerIncoming(
                        video: false,
                        userSession: userSession,
                        capturedCreatedAt: capturedCreatedAt
                    )
                    return
                }
                self.checkVideoPermissions { videoGranted in
                    guard self.novaIsStillWaitingToAccept(capturedCreatedAt: capturedCreatedAt) else { return }
                    let video = videoGranted && self.voiceChannel.videoState.isSending
                    _ = self.voiceChannel.answerIncoming(
                        video: video,
                        userSession: userSession,
                        capturedCreatedAt: capturedCreatedAt
                    )
                    self.disableVideoIfNeeded()
                }
            }
        }
    }

    private func novaIncomingCallCreatedAt() -> Date? {
        guard let id = conversation?.avsIdentifier,
              let center = (userSession as? ZMUserSession)?.callCenter
        else { return nil }
        return center.novaCreatedAt(for: id)
    }

    /// Genau dieser Anruf wartet noch auf Annahme. Angenommen, verbunden oder ein neuer Anruf: nichts tun.
    private func novaIsStillWaitingToAccept(capturedCreatedAt: Date?) -> Bool {
        NovaAcceptGate.isStillWaitingToAccept(
            state: voiceChannel.state,
            capturedCreatedAt: capturedCreatedAt,
            currentCreatedAt: novaIncomingCallCreatedAt()
        )
    }

    private func checkVideoPermissions(resultHandler: @escaping (Bool) -> Void) {
        guard voiceChannel.isVideoCall else { return resultHandler(false) }

        if !permissions.isPendingVideoPermissionRequest {
            resultHandler(permissions.canAcceptVideoCalls)
            updateConfiguration()
            return
        }

        permissions.requestVideoPermissionWithoutWarning { granted in
            resultHandler(granted)
            self.disableVideoIfNeeded()
            self.updateVideoStatusPlaceholder()
        }
    }

    private func updateVideoStatusPlaceholder() {
        preferedVideoPlaceholderState = permissions.preferredVideoPlaceholderState
        updateConfiguration()
    }

    private func disableVideoIfNeeded() {
        if permissions.isVideoDisabledForever {
            voiceChannel.videoState = .stopped
        }
    }

}

extension CallViewController: ConstantBitRateAudioObserver {

    func callCenterDidChange(constantAudioBitRateAudioEnabled: Bool) {
        updateConfiguration()
    }

}

// MARK: - Nova E2E: Mit Nachricht ablehnen (Variante D, Joe 01.12.2026)

extension CallViewController {

    /// Schnellantworten wie bei WhatsApp. Die Auswahl lehnt den Anruf ab, sendet die Nachricht und öffnet den Chat.
    func novaPresentQuickReplies(userSession: ZMUserSession) {
        guard presentedViewController == nil else { return }
        let capturedCreatedAt = novaIncomingCallCreatedAt()
        let replies = [
            String(localized: "nova.call.quick.busy", defaultValue: "Can't talk right now."),
            String(localized: "nova.call.quick.callback", defaultValue: "I'll call you back soon."),
            String(localized: "nova.call.quick.text", defaultValue: "Please text me.")
        ]
        let sheet = UIAlertController(
            title: String(localized: "nova.call.quick.title", defaultValue: "Decline with message"),
            message: nil,
            preferredStyle: .actionSheet
        )
        for reply in replies {
            sheet.addAction(UIAlertAction(title: reply, style: .default) { [weak self] _ in
                self?.novaDecline(sending: reply, userSession: userSession, capturedCreatedAt: capturedCreatedAt)
            })
        }
        sheet.addAction(UIAlertAction(
            title: String(localized: "nova.call.quick.custom", defaultValue: "Custom message …"),
            style: .default
        ) { [weak self] _ in
            self?.novaPresentCustomReply(userSession: userSession, capturedCreatedAt: capturedCreatedAt)
        })
        sheet.addAction(UIAlertAction(title: L10n.Localizable.General.cancel, style: .cancel))
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 120, width: 1, height: 1)
        present(sheet, animated: true)
    }

    private func novaPresentCustomReply(userSession: ZMUserSession, capturedCreatedAt: Date?) {
        let alert = UIAlertController(
            title: String(localized: "nova.call.quick.title", defaultValue: "Decline with message"),
            message: nil,
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = String(localized: "nova.call.quick.custom", defaultValue: "Custom message …")
            field.autocapitalizationType = .sentences
        }
        alert.addAction(UIAlertAction(title: L10n.Localizable.General.cancel, style: .cancel))
        let send = UIAlertAction(title: String(localized: "nova.call.quick.send", defaultValue: "Send"), style: .default) { [weak self, weak alert] _ in
            let text = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !text.isEmpty else { return }
            self?.novaDecline(sending: text, userSession: userSession, capturedCreatedAt: capturedCreatedAt)
        }
        // Grok NIEDRIG 13: „Senden“ erst mit Text – kein stilles Schließen bei leerem Feld.
        send.isEnabled = false
        alert.textFields?.first?.addAction(UIAction { [weak send] action in
            let text = (action.sender as? UITextField)?.text ?? ""
            send?.isEnabled = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }, for: .editingChanged)
        alert.addAction(send)
        present(alert, animated: true)
    }

    private func novaDecline(sending text: String, userSession: ZMUserSession, capturedCreatedAt: Date?) {
        guard let conversation = voiceChannel.conversation else { return }
        // Erst ablehnen. Der Text geht nur raus, wenn genau dieser Anruf dabei beendet wurde.
        let endedThisCall = voiceChannel.rejectIfStillWaiting(
            userSession: userSession,
            capturedCreatedAt: capturedCreatedAt
        )
        if endedThisCall {
            userSession.enqueue {
                do {
                    try conversation.appendText(content: text)
                } catch {
                    WireLogger.calling.warn("Schnellantwort konnte nicht gesendet werden")
                }
            }
        }
        ZClientViewController.shared?.showConversation(conversation, at: nil)
    }
}

extension CallViewController: CallInfoRootViewControllerDelegate {

    func callingActionsViewPerformAction(_ action: CallAction) {
        WireLogger.calling.debug("request to perform call action: \(action)")
        // Wechseln braucht die Sitzung nicht. Der Kanalzustand gilt sofort, auch direkt nach dem Einschalten.
        if case .flipCamera = action {
            novaFlipCamera()
            return
        }
        guard let userSession = userSession as? ZMUserSession else { return }

        switch action {
        case .continueDegradedCall: userSession
            .enqueue { self.voiceChannel.continueByDecreasingConversationSecurity(userSession: userSession) }
        case .acceptCall: acceptCallIfPossible()
        case .acceptCallAudioOnly: acceptCallIfPossible(audioOnly: true)
        case .acceptDegradedCall: acceptDegradedCall()
        case .terminateCall: voiceChannel.leave(userSession: userSession, completion: nil)
        case .declineWithMessage: novaPresentQuickReplies(userSession: userSession)
        case .terminateDegradedCall: userSession.enqueue { self.voiceChannel.leave(
                userSession: userSession,
                completion: nil
            ) }
        case .toggleMuteState: voiceChannel.toggleMuteState(userSession: userSession)
        case .toggleSpeakerState: AVSMediaManager.sharedInstance().toggleSpeaker()
        case .minimizeOverlay: minimizeOverlay()
        case .toggleVideoState: toggleVideoState()
        case .alertVideoUnavailable: alertVideoUnavailable()
        case .flipCamera: break // Liegt vor dem Wechsel der Sitzung, siehe `novaFlipCamera`.
        case .showParticipantsList: return // Handled in `CallInfoRootViewController`, we don't want to update.
        case let .updateVideoGridPresentationMode(mode): voiceChannel.videoGridPresentationMode = mode
        }

        updateConfiguration()
        restartOverlayTimerIfNeeded()
    }

    func infoRootViewController(
        _ viewController: CallInfoRootViewController,
        contextDidChange context: CallInfoRootViewController.Context
    ) {
        guard canHideOverlay else { return }
        switch context {
        case .overview: startOverlayTimer()
        case .participants: stopOverlayTimer()
        }
    }

}

extension CallViewController: CallGridViewControllerDelegate {
    func callGridViewController(_ viewController: CallGridViewController, perform action: CallGridAction) {
        switch action {
        case let .requestVideoStreamsForClients(clients): voiceChannel.request(videoStreams: clients)
        }
    }
}

// MARK: - Hide + Show Overlay

extension CallViewController {

    static let novaKeepsControlsVisible = true

    var isOverlayVisible: Bool {
        callInfoRootViewController.view.alpha > 0
    }

    private var shouldOverlayStayVisibleForAutomation: Bool {
        AutomationHelper.sharedHelper.keepCallingOverlayVisible
    }

    private var canHideOverlay: Bool {
        // Variante D (Joe 01.12.2026): Knöpfe bleiben auch im laufenden Video stehen – kein Ausblenden,
        // damit der erste Tipp auf „Auflegen“ nicht nur die Leiste zurückholt (Befund Mitte).
        if Self.novaKeepsControlsVisible { return false }
        // Audio keeps the name, photo, encryption line and buttons on screen. Video may still reveal the picture.
        guard callInfoConfiguration.isVideoCall else { return false }
        guard case .established = callInfoConfiguration.state else { return false }

        return !shouldOverlayStayVisibleForAutomation
    }

    private func toggleOverlayVisibility() {
        animateOverlay(show: !isOverlayVisible)
    }

    private func animateOverlay(show: Bool) {
        guard isOverlayEnabled else { return }
        if show {
            startOverlayTimer()
        } else {
            stopOverlayTimer()
        }

        let animations = { [callInfoRootViewController, updateConfiguration] in
            callInfoRootViewController.view.alpha = show ? 1 : 0
            // We update the configuration here to ensure the mute overlay fade animation is in sync with the overlay
            updateConfiguration()
        }

        callGridViewController.isCovered = show

        UIView.animate(
            withDuration: 0.2,
            delay: 0,
            options: .curveEaseInOut,
            animations: animations,
            completion: { [updateConfiguration] _ in updateConfiguration() }
        )
    }

    private func hideOverlayAfterCallEstablishedIfNeeded() {
        let isNotAnimating = callInfoRootViewController.view.layer.animationKeys()?.isEmpty ?? true

        guard
            overlayTimer == nil,
            canHideOverlay,
            isOverlayVisible,
            isNotAnimating
        else { return }

        animateOverlay(show: false)
    }

    func startOverlayTimer() {
        guard !shouldOverlayStayVisibleForAutomation else { return }

        stopOverlayTimer()
        overlayTimer = .scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in
            self?.animateOverlay(show: false)
        }
    }

    private func updateOverlayAfterStateChanged() {
        if canHideOverlay {
            if overlayTimer == nil {
                startOverlayTimer()
            }
        } else {
            if !isOverlayVisible {
                animateOverlay(show: true)
            }
            stopOverlayTimer()
        }
    }

    private func restartOverlayTimerIfNeeded() {
        guard overlayTimer != nil, canHideOverlay else { return }
        startOverlayTimer()
    }

    private func stopOverlayTimer() {
        overlayTimer?.invalidate()
        overlayTimer = nil
    }

}

extension CallViewController {

    func proximityStateDidChange(_ raisedToEar: Bool) {
        guard voiceChannel.isVideoCall, voiceChannel.videoState != .stopped else { return }
        // Nova E2E (Fehler 7): ohne Kamera-Erlaubnis nie auf „gestartet“ setzen.
        // Ohne Erlaubnis weder `.started` noch `.paused` setzen (sonst Sackgasse in `.paused`, Grok 30.11.).
        guard permissions.canAcceptVideoCalls else { return }
        voiceChannel.videoState = raisedToEar ? .paused : .started
        updateConfiguration()
    }
}

/// Nova E2E (01.12.): Konfiguration für den unsichtbaren Audio-Nachbau (Kreis-Position im Videoanruf vor dem Verbinden):
/// alles wie im Anruf, nur als Audioanruf (Statuszeilen wie Audio) und ohne „Sprecher/Alle“-Umschalter.
private struct NovaAudioReferenceConfiguration: CallActionsViewInputType, CallStatusViewInputType {
    let base: CallInfoConfiguration

    var isVideoCall: Bool { false }
    var allowPresentationModeUpdates: Bool { false }

    var canToggleMediaType: Bool { base.canToggleMediaType }
    var isMuted: Bool { base.isMuted }
    var mediaState: MediaState { base.mediaState }
    var permissions: CallPermissionsConfiguration { base.permissions }
    var cameraType: CaptureDevice { base.cameraType }
    var callState: CallStateExtending { base.callState }
    var videoGridPresentationMode: VideoGridPresentationMode { base.videoGridPresentationMode }

    var state: CallStatusViewState { base.state }
    var isConstantBitRate: Bool { base.isConstantBitRate }
    var title: String { base.title }
    var classification: SecurityClassification? { base.classification }
    var userEnabledCBR: Bool { base.userEnabledCBR }
    var isForcedCBR: Bool { base.isForcedCBR }
}

/// Nachtest 02.12.: meldet, wenn das Profilfoto des Gegenübers (groß oder klein) geladen wurde.
private final class NovaHeroImageObserver: NSObject, UserObserving {

    private let onImage: () -> Void
    private var token: NSObjectProtocol?

    init(user: UserType, session: ZMUserSession, onImage: @escaping () -> Void) {
        self.onImage = onImage
        super.init()
        token = UserChangeInfo.add(observer: self, for: user, in: session)
    }

    func userDidChange(_ changeInfo: UserChangeInfo) {
        if changeInfo.imageMediumDataChanged || changeInfo.imageSmallProfileDataChanged {
            onImage()
        }
    }
}
