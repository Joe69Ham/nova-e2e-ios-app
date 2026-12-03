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
import SafariServices
import UIKit
import WireDataModel
import WireDesign
import WireSyncEngine

protocol CallInfoRootViewControllerDelegate: CallingActionsViewDelegate {
    func infoRootViewController(
        _ viewController: CallInfoRootViewController,
        contextDidChange context: CallInfoRootViewController.Context
    )
}

final class CallInfoRootViewController: UIViewController, UINavigationControllerDelegate,
    CallInfoViewControllerDelegate,
    CallDegradationControllerDelegate {

    enum Context {
        case overview
        case participants
    }

    weak var delegate: CallInfoRootViewControllerDelegate?
    private let contentController: CallInfoViewController
    private let contentNavigationController: UINavigationController
    private let callDegradationController: CallDegradationController
    private let audioBackdrop = CallAudioBackdropView()
    /// Eigene Kamera vor dem Verbinden, vollflächig unter Wortmarke und Karte.
    private let novaPreviewHost: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isHidden = true
        view.accessibilityIdentifier = "NovaOutgoingVideoPreview"
        return view
    }()
    /// Dieselbe Abdunklung wie der Quallen-Schleier, damit Kreis und Name über der Vorschau lesbar bleiben.
    private let novaPreviewDim: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: 0.35)
        return view
    }()
    private var novaLivePreview: UIView?
    /// `.answered` trägt die Richtung nicht mehr. Gemerkt, solange der ausgehende Videoanruf noch nicht steht.
    private var novaOutgoingVideoCall = false
    /// Nova E2E (Variante D · Halo+Orbit): Wortmarke „Nova E²E – END-TO-END ENCRYPTED“ oben, wie die Web-Anmeldeseite.
    private let novaWordmark: UIImageView = {
        let view = UIImageView(image: UIImage(named: "nova-wortmarke"))
        view.contentMode = .scaleAspectFit
        view.isAccessibilityElement = false
        view.isUserInteractionEnabled = false
        return view
    }()

    /// Variante D: Zeile „END-TO-END ENCRYPTED“ unter der Wortmarke (die Grafik enthält nur „Nova E²E“).
    private let novaTagline: UILabel = {
        let label = UILabel()
        label.attributedText = NSAttributedString(
            string: "END-TO-END ENCRYPTED",
            attributes: [
                .font: UIFont.systemFont(ofSize: 10, weight: .semibold),
                .kern: 2.4,
                .foregroundColor: UIColor(white: 1, alpha: 0.55)
            ]
        )
        label.textAlignment = .center
        label.isAccessibilityElement = false // E2E wird in der Glaskarte vorgelesen
        label.isUserInteractionEnabled = false
        return label
    }()

    private weak var participantsViewController: CallParticipantsListViewController?

    var context: Context = .overview {
        didSet {
            delegate?.infoRootViewController(self, contextDidChange: context)
        }
    }

    var configuration: CallInfoViewControllerInput {
        didSet {
            guard !configuration.isEqual(toConfiguration: oldValue) else { return }
            updateConfiguration(animated: true)
        }
    }

    init(
        configuration: CallInfoViewControllerInput,
        selfUser: UserType,
        userSession: UserSession
    ) {
        self.configuration = configuration

        self.contentController = .init(
            configuration: configuration,
            selfUser: selfUser,
            userSession: userSession
        )

        self.contentNavigationController = contentController.wrapInNavigationController()
        self.callDegradationController = CallDegradationController()

        super.init(nibName: nil, bundle: nil)

        callDegradationController.targetViewController = self
        contentController.onAudioHeroImageChange = { [weak self] image in
            self?.audioBackdrop.setHeroImage(image)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        novaStopLivePreview()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupViews()
        createConstraints()
        updateConfiguration()
    }

    private func setupViews() {
        audioBackdrop.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(audioBackdrop)
        novaPreviewHost.translatesAutoresizingMaskIntoConstraints = false
        novaPreviewDim.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(novaPreviewHost)
        novaPreviewHost.addSubview(novaPreviewDim)
        novaWordmark.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(novaWordmark)
        novaTagline.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(novaTagline)
        addToSelf(contentNavigationController)
        addToSelf(callDegradationController)
        contentController.delegate = self
        contentNavigationController.delegate = self
        callDegradationController.delegate = self
        contentNavigationController.view.backgroundColor = .clear
        let bar = UINavigationBarAppearance()
        bar.configureWithTransparentBackground()
        contentNavigationController.navigationBar.standardAppearance = bar
        contentNavigationController.navigationBar.scrollEdgeAppearance = bar
        contentNavigationController.navigationBar.compactAppearance = bar
    }

    private func createConstraints() {
        contentNavigationController.view.translatesAutoresizingMaskIntoConstraints = false
        callDegradationController.view.translatesAutoresizingMaskIntoConstraints = false
        contentNavigationController.view.fitIn(view: view)
        callDegradationController.view.fitIn(view: view)
        NSLayoutConstraint.activate([
            audioBackdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            audioBackdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            audioBackdrop.topAnchor.constraint(equalTo: view.topAnchor),
            audioBackdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            novaPreviewHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            novaPreviewHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            novaPreviewHost.topAnchor.constraint(equalTo: view.topAnchor),
            novaPreviewHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            novaPreviewDim.leadingAnchor.constraint(equalTo: novaPreviewHost.leadingAnchor),
            novaPreviewDim.trailingAnchor.constraint(equalTo: novaPreviewHost.trailingAnchor),
            novaPreviewDim.topAnchor.constraint(equalTo: novaPreviewHost.topAnchor),
            novaPreviewDim.bottomAnchor.constraint(equalTo: novaPreviewHost.bottomAnchor),
            novaWordmark.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            novaWordmark.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            novaWordmark.heightAnchor.constraint(equalToConstant: 34),
            novaWordmark.widthAnchor.constraint(equalToConstant: 135),
            novaTagline.topAnchor.constraint(equalTo: novaWordmark.bottomAnchor, constant: 4),
            novaTagline.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
    }

    private func updateConfiguration(animated: Bool = false) {
        callDegradationController.state = configuration.degradationState
        contentController.configuration = configuration
        contentNavigationController.navigationBar.tintColor = .white
        contentNavigationController.navigationBar.isTranslucent = true
        contentNavigationController.navigationBar.barTintColor = .clear
        contentNavigationController.navigationBar.setBackgroundImage(
            UIImage.singlePixelImage(with: .clear),
            for: .default
        )

        let designD = !configuration.isVideoCall || NovaCirclePlacement.applies(to: configuration)
        let cameraOn = designD && novaShowsCameraPreview()
        let showBackdrop = designD && !cameraOn
        audioBackdrop.isHidden = !showBackdrop
        novaPreviewHost.isHidden = !cameraOn
        if cameraOn {
            novaEnsureLivePreview()
        } else {
            novaStopLivePreview()
        }
        novaWordmark.isHidden = !designD || traitCollection.verticalSizeClass == .compact
        novaTagline.isHidden = novaWordmark.isHidden
        if !showBackdrop {
            audioBackdrop.setHeroImage(nil)
        }

        // Grok R3 HOCH 2: laufendes Video im Vollbild – nur leichter Schleier statt 64 % Schwarz.
        var isVideoEstablished = false
        if configuration.isVideoCall, case .established = configuration.state { isVideoEstablished = true }
        let background = isVideoEstablished
            ? UIColor(white: 0, alpha: 0.18)
            : (designD ? UIColor.clear : (configuration.isVideoCall ? configuration.overlayBackgroundColor : .clear))
        UIView.animate(withDuration: 0.2) { [view] in
            view?.backgroundColor = background
        }

        updatePresentedParticipantsListIfNeeded()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.verticalSizeClass != previousTraitCollection?.verticalSizeClass else { return }
        updateConfiguration(animated: false)
    }

    /// Vorschau nur beim ausgehenden 1:1-Videoanruf vor dem Verbinden, und nur bei lokaler Kamera.
    /// Eingehend ist `mediaState` der Snapshot (oft `.started`) und keine Entscheidung des Nutzers.
    private func novaShowsCameraPreview() -> Bool {
        novaNoteCallDirection()
        let phase = novaPreviewPhase()
        let snapshot: VideoState = configuration.mediaState.isSendingVideo ? .started : .stopped
        // Nur der selbst gewählte ausgehende Videoanruf. `mediaState` eines Audioanrufs
        // wird beim Umschalten zwar „sendet“, der Snapshot bleibt aber ohne Video.
        let localCameraOn = phase == .outgoingBeforeConnect
            && novaOutgoingVideoCall
            && configuration.mediaState.isSendingVideo
        return NovaCallCameraPreview.showsPreview(
            phase: phase,
            isOneToOne: !configuration.allowPresentationModeUpdates,
            localCameraOn: localCameraOn,
            snapshotVideoState: snapshot
        )
    }

    private func novaNoteCallDirection() {
        if let state = configuration.callState as? CallState {
            switch state {
            case .outgoing(isVideo: true, _):
                novaOutgoingVideoCall = true
            case .outgoing(isVideo: false, _), .incoming:
                novaOutgoingVideoCall = false
            default:
                break
            }
            return
        }
        switch configuration.state {
        case .ringingOutgoing:
            novaOutgoingVideoCall = configuration.isVideoCall
        case .ringingIncoming:
            novaOutgoingVideoCall = false
        default:
            break
        }
    }

    private func novaPreviewPhase() -> NovaCallCameraPreview.Phase {
        if let state = configuration.callState as? CallState {
            switch state {
            case .outgoing:
                return .outgoingBeforeConnect
            case .incoming(_, let shouldRing, _):
                return shouldRing ? .incomingRinging : .established
            case .answered, .establishedDataChannel:
                return novaOutgoingVideoCall ? .outgoingBeforeConnect : .incomingAnswered
            case .established, .terminating, .mediaStopped, .none, .unknown:
                return .established
            }
        }
        switch configuration.state {
        case .ringingOutgoing:
            return .outgoingBeforeConnect
        case .ringingIncoming:
            return .incomingRinging
        case .connecting:
            return novaOutgoingVideoCall ? .outgoingBeforeConnect : .incomingAnswered
        case .established, .reconnecting, .terminating, .none:
            return .established
        }
    }

    /// Stoppt die eigene Vorschau, bevor das laufende Video-Layout die Kamera übernimmt.
    func novaReleaseCameraPreview() {
        novaStopLivePreview()
        novaPreviewHost.isHidden = true
    }

    private func novaEnsureLivePreview() {
        guard novaLivePreview == nil else { return }
        let preview = novaMakePreviewView()
        preview.translatesAutoresizingMaskIntoConstraints = false
        novaPreviewHost.insertSubview(preview, belowSubview: novaPreviewDim)
        NSLayoutConstraint.activate([
            preview.leadingAnchor.constraint(equalTo: novaPreviewHost.leadingAnchor),
            preview.trailingAnchor.constraint(equalTo: novaPreviewHost.trailingAnchor),
            preview.topAnchor.constraint(equalTo: novaPreviewHost.topAnchor),
            preview.bottomAnchor.constraint(equalTo: novaPreviewHost.bottomAnchor)
        ])
        novaLivePreview = preview
    }

    /// Simulator und Tests haben keine Kamera. `AVSVideoPreview` stürzt den iOS-17-Simulator ab, deshalb nur ein Platzhalter.
    private func novaMakePreviewView() -> UIView {
        #if targetEnvironment(simulator)
        let placeholder = true
        #else
        let placeholder = ProcessInfo.processInfo.isRunningTests
        #endif
        if placeholder {
            let standIn = UIView()
            standIn.backgroundColor = UIColor(white: 0.2, alpha: 1)
            standIn.accessibilityIdentifier = "NovaCameraPreviewPlaceholder"
            return standIn
        }
        let capture = AVSVideoPreview()
        capture.backgroundColor = .clear
        capture.shouldFill = true
        capture.startVideoCapture()
        return capture
    }

    private func novaStopLivePreview() {
        if let capture = novaLivePreview as? AVSVideoPreview {
            capture.stopVideoCapture()
        }
        novaLivePreview?.removeFromSuperview()
        novaLivePreview = nil
    }

    private func presentParticipantsList() {
        guard let selfUser = ZMUser.selfUser() else {
            assertionFailure("ZMUser.selfUser() is nil")
            return
        }

        context = .participants
        let participantsList = CallParticipantsListViewController(
            scrollableWithConfiguration: configuration,
            selfUser: selfUser
        )
        participantsViewController = participantsList
        contentNavigationController.pushViewController(participantsList, animated: true)
    }

    private func updatePresentedParticipantsListIfNeeded() {
        guard case let .participantsList(participants) = configuration.accessoryType else { return }
        participantsViewController?.participants = participants
    }

    // MARK: - Delegates

    func infoViewController(_ viewController: CallInfoViewController, perform action: CallAction) {
        switch (action, configuration.degradationState) {
        case (.showParticipantsList, _): presentParticipantsList()
        case (.acceptCall, .incoming): delegate?.callingActionsViewPerformAction(.acceptDegradedCall)
        default: delegate?.callingActionsViewPerformAction(action)
        }
    }

    func navigationController(
        _ navigationController: UINavigationController,
        didShow viewController: UIViewController,
        animated: Bool
    ) {
        guard viewController is CallInfoViewController else { return }
        context = .overview
    }

    func continueDegradedCall() {
        delegate?.callingActionsViewPerformAction(.continueDegradedCall)
    }

    func cancelDegradedCall() {
        delegate?.callingActionsViewPerformAction(.terminateDegradedCall)
    }

}
