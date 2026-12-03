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
import WireSyncEngine

protocol CallActionsViewDelegate: AnyObject {
    func callActionsView(_ callActionsView: CallActionsView, perform action: CallAction)
}

// A view showing multiple buttons depending on the given `CallActionsView.Input`.
// Button touches result in `CallActionsView.Action` cases to be sent to the objects delegate.
final class CallActionsView: UIView {

    weak var delegate: CallActionsViewDelegate?

    private let verticalStackView = UIStackView(axis: .vertical)
    private let topStackView = UIStackView(axis: .horizontal)
    private let bottomStackView = UIStackView(axis: .horizontal)
    private var regularConstraints = [NSLayoutConstraint]()
    private var compactConstraints = [NSLayoutConstraint]()
    private var input: CallActionsViewInputType?
    private var videoButtonDisabledTapRecognizer: UITapGestureRecognizer?
    private let speakersAllSegmentedView = RoundedSegmentedView()

    // Buttons
    private let microphoneButton = IconLabelButton.microphone()
    private let cameraButton = IconLabelButton.camera()
    private let cameraButtonDisabled = UIView()
    private let speakerButton = IconLabelButton.speaker()
    private let flipCameraButton = IconLabelButton.flipCamera()
    private let firstBottomRowSpacer = UIView()
    private let endCallButton = IconLabelButton.endCall()
    private let secondBottomRowSpacer = UIView()
    private let acceptCallButton = IconLabelButton.acceptCall()
    private let messageButton = IconLabelButton.declineWithMessage()

    /// Variante D: Glas-Karte hinter den Knöpfen mit „Ende-zu-Ende-verschlüsselt“ oben (immer sichtbar).
    private let novaCardView = UIView()
    private let novaEncryptionLabel = UILabel()
    private var novaEncryptionText: NSAttributedString?

    private var allButtons: [UIButton] {
        [microphoneButton, cameraButton, speakerButton, flipCameraButton, endCallButton, messageButton, acceptCallButton]
    }

    // MARK: - Setup

    init() {
        super.init(frame: .zero)
        self.videoButtonDisabledTapRecognizer = UITapGestureRecognizer(
            target: self,
            action: #selector(performButtonAction)
        )
        setupViews()
        setupAccessibility()
        createConstraints()
        updateToLayoutSize(layoutSize)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        setupSegmentedView()
        // Grok MITTEL 7: Stumm aktiv = weiß (isSelected heißt hier „Mikrofon an“).
        microphoneButton.novaActiveState = .normal
        cameraButtonDisabled.addGestureRecognizer(videoButtonDisabledTapRecognizer!)
        topStackView.distribution = .equalSpacing
        topStackView.spacing = 18
        bottomStackView.distribution = .equalSpacing
        bottomStackView.alignment = .top
        bottomStackView.spacing = 28
        verticalStackView.alignment = .center
        verticalStackView.spacing = 37
        novaCardView.backgroundColor = UIColor(white: 1, alpha: 0.06)
        novaCardView.layer.cornerRadius = 28
        novaCardView.layer.borderWidth = 1
        novaCardView.layer.borderColor = UIColor(white: 1, alpha: 0.10).cgColor
        novaCardView.isUserInteractionEnabled = false
        let lock = NSTextAttachment(image: UIImage(systemName: "lock.fill")?
            .withTintColor(UIColor(white: 1, alpha: 0.7), renderingMode: .alwaysOriginal) ?? UIImage())
        lock.bounds = CGRect(x: 0, y: -1, width: 9, height: 11)
        let encryption = NSMutableAttributedString(attachment: lock)
        encryption.append(NSAttributedString(string: "  " + L10n.Localizable.Call.Status.endToEndEncrypted))
        novaEncryptionText = encryption
        novaEncryptionLabel.attributedText = encryption
        novaEncryptionLabel.font = .systemFont(ofSize: 12, weight: .medium)
        novaEncryptionLabel.textColor = UIColor(white: 1, alpha: 0.7)
        novaEncryptionLabel.textAlignment = .center
        novaEncryptionLabel.accessibilityLabel = L10n.Localizable.Call.Status.endToEndEncrypted
        addSubview(novaCardView)
        addSubview(novaEncryptionLabel)
        addSubview(verticalStackView)
        // Nova E2E (Variante D · Halo+Orbit, Joe 01.12.2026): alle Knöpfe in EINER Linie –
        // Klingeln/laufend: Mikrofon · Lautsprecher · Kamera · (Wechseln) · Auflegen; eingehend: Ablehnen · Annehmen.
        [microphoneButton, speakerButton, cameraButton, flipCameraButton, endCallButton, messageButton, acceptCallButton]
            .forEach(topStackView.addArrangedSubview)
        [firstBottomRowSpacer, secondBottomRowSpacer].forEach(bottomStackView.addArrangedSubview)
        bottomStackView.isHidden = true
        [speakersAllSegmentedView, topStackView].forEach(verticalStackView.addArrangedSubview)
        allButtons.forEach { $0.addTarget(self, action: #selector(performButtonAction), for: .touchUpInside) }
        addSubview(cameraButtonDisabled)
        addSubview(bottomStackView)
    }

    private func setupSegmentedView() {
        VideoGridPresentationMode.allCases.forEach { mode in
            speakersAllSegmentedView.addButton(
                withTitle: mode.title,
                actionHandler: { [weak self] in self?.updateVideoGridPresentationMode(with: mode) }
            )
        }
        speakersAllSegmentedView.setSelected(true, forItemAt: VideoGridPresentationMode.allVideoStreams.index)
    }

    private func setupAccessibility() {
        typealias Voice = L10n.Localizable.Voice

        microphoneButton.accessibilityLabel = Voice.MuteButton.title
        cameraButton.accessibilityLabel = Voice.VideoButton.title
        speakerButton.accessibilityLabel = Voice.SpeakerButton.title
        flipCameraButton.accessibilityLabel = Voice.FlipVideoButton.title
        acceptCallButton.accessibilityLabel = Voice.AcceptButton.title
        messageButton.accessibilityLabel = messageButton.subtitleTransformLabel.text
    }

    /// Variante D (iPad): Knöpfe über die Karte verteilt (Entwurf), auf dem iPhone unverändert eng.
    private lazy var novaPadSpreadConstraint = verticalStackView.widthAnchor
        .constraint(equalTo: novaCardView.widthAnchor, constant: -120)

    private func updateNovaPadSpread() {
        novaPadSpreadConstraint.isActive = traitCollection.horizontalSizeClass == .regular
    }

    private func createConstraints() {
        [verticalStackView, bottomStackView, cameraButtonDisabled, speakersAllSegmentedView, novaCardView, novaEncryptionLabel].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            novaCardView.topAnchor.constraint(equalTo: topAnchor),
            novaCardView.bottomAnchor.constraint(equalTo: bottomAnchor),
            // Variante D (iPad): Karte höchstens 560 pt breit und mittig, wie im Entwurf; iPhone bleibt 16 pt vom Rand.
            novaCardView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
            novaCardView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),
            novaCardView.widthAnchor.constraint(equalTo: widthAnchor, constant: -32).withPriority(.defaultHigh),
            novaCardView.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
            novaCardView.centerXAnchor.constraint(equalTo: centerXAnchor),
            novaEncryptionLabel.topAnchor.constraint(equalTo: novaCardView.topAnchor, constant: 14),
            novaEncryptionLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            verticalStackView.topAnchor.constraint(equalTo: novaEncryptionLabel.bottomAnchor, constant: 14),
            verticalStackView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 8),
            verticalStackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
            verticalStackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            topStackView.widthAnchor.constraint(equalTo: verticalStackView.widthAnchor),
            firstBottomRowSpacer.widthAnchor.constraint(equalToConstant: IconButton.width),
            firstBottomRowSpacer.heightAnchor.constraint(equalToConstant: IconButton.height),
            secondBottomRowSpacer.widthAnchor.constraint(equalToConstant: IconButton.width),
            secondBottomRowSpacer.heightAnchor.constraint(equalToConstant: IconButton.height),
            cameraButtonDisabled.leftAnchor.constraint(equalTo: cameraButton.leftAnchor),
            cameraButtonDisabled.rightAnchor.constraint(equalTo: cameraButton.rightAnchor),
            cameraButtonDisabled.topAnchor.constraint(equalTo: cameraButton.topAnchor),
            cameraButtonDisabled.bottomAnchor.constraint(equalTo: cameraButton.bottomAnchor),
            speakersAllSegmentedView.widthAnchor.constraint(equalToConstant: 180),
            speakersAllSegmentedView.heightAnchor.constraint(equalToConstant: 25)
        ])
        updateNovaPadSpread()

        // Variante D: nur noch eine Reihe – die zweite Reihe (bottomStackView) bleibt leer und ausgeblendet.
        regularConstraints = [
            bottomStackView.topAnchor.constraint(equalTo: verticalStackView.bottomAnchor),
            bottomStackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            verticalStackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ]

        compactConstraints = [
            bottomStackView.topAnchor.constraint(equalTo: verticalStackView.bottomAnchor),
            bottomStackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            verticalStackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ]
    }

    // MARK: - Orientation

    func updateToLayoutSize(_ layoutSize: LayoutSize, animated: Bool = false) {
        let canAcceptCall = input?.callState.canAccept ?? false
        let isCompact = layoutSize == .compact

        let block = {
            NSLayoutConstraint.deactivate(isCompact ? self.regularConstraints : self.compactConstraints)
            NSLayoutConstraint.activate(isCompact ? self.compactConstraints : self.regularConstraints)
        }

        if animated && !ProcessInfo.processInfo.isRunningTests {
            UIView.animate(easing: .easeInOutSine, duration: 0.1, animations: block)
        } else {
            block()
        }

        // Variante D: eingehend nur Ablehnen · Annehmen, sonst Mikrofon · Lautsprecher · Kamera · (Wechseln) · Auflegen.
        let sendingVideo = input?.mediaState.isSendingVideo ?? false
        [microphoneButton, speakerButton, cameraButton].forEach { $0.isHidden = canAcceptCall }
        cameraButtonDisabled.isHidden = canAcceptCall
        flipCameraButton.isHidden = canAcceptCall || !sendingVideo
        acceptCallButton.isHidden = !canAcceptCall
        messageButton.isHidden = !canAcceptCall
        // Variante D: mit 5 Knöpfen kompakt (iPhone 64 pt, iPad 76 pt), sonst 72/84 pt.
        // Ab 375 pt bleibt das so. Darunter schrumpft nur der Abstand, dann die Breite, bis die Reihe passt.
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let visibleCount = topStackView.arrangedSubviews.filter { !$0.isHidden }.count
        let narrow = UIScreen.main.bounds.width < 360 // iPhone SE/mini, schmaler Split-View (Grok HOCH 3)
        let preferredWidth: CGFloat = (visibleCount >= 5 || narrow) ? (isPad ? 76 : 64) : (isPad ? 84 : 72)
        let preferredSpacing: CGFloat = narrow ? 10 : 18
        let fit = NovaCallButtonRow.resolved(
            visibleCount: visibleCount,
            preferredWidth: preferredWidth,
            preferredSpacing: preferredSpacing,
            containerWidth: UIScreen.main.bounds.width,
            horizontalInset: 16
        )
        topStackView.spacing = fit.spacing
        allButtons.compactMap { $0 as? IconLabelButton }.forEach { $0.updateButtonWidth(width: fit.width) }
    }

    private var layoutSize: LayoutSize {
        LayoutSize(
            isConnected: input?.callState.isConnected ?? false,
            isCompactVerticalSizeClass: traitCollection.verticalSizeClass == .compact
        )
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.didSizeClassChange(from: previousTraitCollection) else { return }
        updateNovaPadSpread()
        updateToLayoutSize(layoutSize)
        setNeedsLayout()
        layoutIfNeeded()
    }

    // MARK: - State Input

    // Single entry point for all state changes.
    // All side effects should be started from this method.
    func update(with input: CallActionsViewInputType) {
        // Grok R3 HOCH 2: im Video steht E2E oben links unter Name/Zeit – in der Karte nicht doppelt (leerer Text
        // statt isHidden, damit die Zeile keinen Platz belegt).
        let showCardEncryption = !input.isVideoCall
        if showCardEncryption != (novaEncryptionLabel.attributedText != nil) {
            novaEncryptionLabel.attributedText = showCardEncryption ? novaEncryptionText : nil
        }
        self.input = input
        speakersAllSegmentedView.isHidden = !input.allowPresentationModeUpdates
        speakersAllSegmentedView.setSelected(true, forItemAt: input.videoGridPresentationMode.index)
        microphoneButton.isSelected = !input.isMuted
        microphoneButton.isEnabled = canToggleMuteButton(input)
        cameraButtonDisabled.isUserInteractionEnabled = !input.canToggleMediaType
        videoButtonDisabledTapRecognizer?.isEnabled = !input.canToggleMediaType
        cameraButton.isEnabled = input.canToggleMediaType
        cameraButton.isSelected = input.mediaState.isSendingVideo && input.permissions.canAcceptVideoCalls
        flipCameraButton.isEnabled = input.mediaState.isSendingVideo && input.permissions.canAcceptVideoCalls
        speakerButton.isSelected = input.mediaState.isSpeakerEnabled
        speakerButton.isEnabled = canToggleSpeakerButton(input)
        [microphoneButton, cameraButton, flipCameraButton, speakerButton, endCallButton, messageButton, acceptCallButton]
            .forEach { $0.appearance = input.appearance }
        endCallButton.subtitleTransformLabel.text = input.callState.canAccept
            ? L10n.Localizable.Voice.DeclineButton.title
            : L10n.Localizable.Voice.HangUpButton.title
        alpha = input.callState.isTerminating ? 0.4 : 1
        isUserInteractionEnabled = !input.callState.isTerminating
        updateToLayoutSize(layoutSize, animated: true)
        updateAccessibilityElements(with: input)
        setNeedsLayout()
        layoutIfNeeded()
    }

    private func canToggleMuteButton(_ input: CallActionsViewInputType) -> Bool {
        !input.permissions.isAudioDisabledForever
    }

    private func canToggleSpeakerButton(_ input: CallActionsViewInputType) -> Bool {
        input.mediaState.canSpeakerBeToggled
    }

    // MARK: - Action Output

    func updateVideoGridPresentationMode(with mode: VideoGridPresentationMode) {
        delegate?.callActionsView(self, perform: .updateVideoGridPresentationMode(mode))
    }

    @objc
    private func performButtonAction(_ sender: AnyObject) {
        delegate?.callActionsView(self, perform: action(for: sender))
    }

    private func action(for sender: AnyObject) -> CallAction {
        if sender === microphoneButton { return .toggleMuteState }
        if sender === cameraButton { return .toggleVideoState }
        if sender === videoButtonDisabledTapRecognizer { return .alertVideoUnavailable }
        if sender === speakerButton { return .toggleSpeakerState }
        if sender === flipCameraButton { return .flipCamera }
        if sender === endCallButton { return .terminateCall }
        if sender === acceptCallButton { return .acceptCall }
        if sender === messageButton { return .declineWithMessage }
        fatalError("Unexpected Button: \(sender)")
    }

    // MARK: - Accessibility

    private func updateAccessibilityElements(with input: CallActionsViewInputType) {
        typealias Label = L10n.Localizable.Call.Actions.Label

        microphoneButton.accessibilityLabel = input.isMuted ? Label.toggleMuteOff : Label.toggleMuteOn
        flipCameraButton.accessibilityLabel = Label.flipCamera
        speakerButton.accessibilityLabel = input.mediaState.isSpeakerEnabled ? Label.toggleSpeakerOff : Label
            .toggleSpeakerOn
        acceptCallButton.accessibilityLabel = Label.acceptCall
        endCallButton.accessibilityLabel = input.callState.canAccept ? Label.rejectCall : Label.terminateCall
        messageButton.accessibilityLabel = messageButton.subtitleTransformLabel.text // Grok MITTEL 7
        cameraButtonDisabled.accessibilityLabel = Label.toggleVideoOn
        cameraButton.accessibilityLabel = input.mediaState.isSendingVideo ? Label.toggleVideoOff : Label.toggleVideoOn
        flipCameraButton.accessibilityLabel = input.cameraType == .front ? Label.switchToBackCamera : Label
            .switchToFrontCamera

        speakersAllSegmentedView
            .accessibilityIdentifier =
            "speakers_and_all_toggle.selected.\(input.videoGridPresentationMode.accessibilityIdentifier)"
    }

}

extension CallActionsView {
    enum LayoutSize {
        case compact
        case regular
    }
}

extension CallActionsView.LayoutSize {
    init(isConnected: Bool, isCompactVerticalSizeClass: Bool) {
        self = (isConnected && isCompactVerticalSizeClass) ? .compact : .regular
    }
}
