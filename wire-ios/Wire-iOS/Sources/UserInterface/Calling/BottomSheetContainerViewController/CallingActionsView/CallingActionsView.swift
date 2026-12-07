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
import WireCommonComponents
import WireDesign
import WireLocators
import WireSyncEngine

protocol CallingActionsViewDelegate: AnyObject {
    func callingActionsViewPerformAction(_ action: CallAction)
}

protocol BottomSheetScrollingDelegate: AnyObject {
    var isBottomSheetExpanded: Bool { get }
    func toggleBottomSheetVisibility()
}

// A view showing multiple buttons depending on the given `CallActionsView.Input`.
// Button touches result in `CallActionsView.Action` cases to be sent to the objects delegate.
final class CallingActionsView: UIView {

    weak var delegate: CallingActionsViewDelegate?
    weak var bottomSheetScrollingDelegate: BottomSheetScrollingDelegate? {
        didSet {
            handleView.isAccessibilityElement = true
            handleView.accessibilityAction = handleViewAccessibilityAction
            updateHandleViewAccessibilityLabel()
        }
    }

    let verticalStackView = UIStackView(axis: .vertical)
    private let topStackView = UIStackView(axis: .horizontal)
    private let bottomStackView = UIStackView(axis: .horizontal)
    private var input: CallActionsViewInputType?
    private var videoButtonDisabledTapRecognizer: UITapGestureRecognizer?

    // Buttons
    private let microphoneButton = CallingActionButton.microphoneButton()
    private let cameraButton = CallingActionButton.cameraButton()
    private let speakerButton = CallingActionButton.speakerButton()
    private let flipCameraButton = CallingActionButton.flipCameraButton()
    private let endCallButton = EndCallButton.endCallButton()
    private let handleView = AccessibilityActionView()
    private let handleContainerView = UIView()
    private let largePickUpButton = PickUpButton.bigPickUpButton()
    private let largeHangUpButton = EndCallButton.bigEndCallButton()
    /// Nova E2E (Variante D, Joe 01.12.2026): eingehender Videoanruf „Ablehnen · Nur Audio · Mit Video“ in einer Linie.
    private let audioOnlyButton: IconLabelButton = {
        let button = IconLabelButton(callActionIcon: .pickUp, iconSize: NovaCallGlyph.leistenGroesse)
        NovaCallGlyph.set(.annehmen, on: button.iconButton, size: NovaCallGlyph.leistenGroesse)
        button.subtitleTransformLabel.text = String(localized: "nova.call.audio_only", defaultValue: "Audio only")
        button.accessibilityLabel = button.subtitleTransformLabel.text
        button.accessibilityIdentifier = "AcceptAudioOnlyButton"
        return button
    }()

    /// Grundreihe: Mikrofon · Lautsprecher · Kamera · Wechseln · Auflegen.
    /// Video-Reihe nur über dieselbe Regel wie `CallActionsView` (`novaUsesOngoingOneToOneVideoOrder`).
    private var establishedCallButtons: [IconLabelButton] {
        let base = [microphoneButton, speakerButton, cameraButton, flipCameraButton, endCallButton]
        guard input?.novaUsesOngoingOneToOneVideoOrder == true else { return base }
        return [microphoneButton, cameraButton, flipCameraButton, speakerButton, endCallButton]
    }

    /// Grok R2 NIEDRIG 6: nur sichtbare Knöpfe (für Large Content Viewer).
    private var visibleEstablishedCallButtons: [IconLabelButton] {
        establishedCallButtons.filter { !$0.isHidden }
    }

    private func novaArrangeEstablishedButtons() {
        guard !isIncomingCall else { return }
        let wanted = establishedCallButtons
        guard !topStackView.arrangedSubviews.elementsEqual(wanted, by: ===) else { return }
        topStackView.removeSubviews()
        wanted.forEach(topStackView.addArrangedSubview)
    }

    private var largeButtonsPortraitConstraints: [NSLayoutConstraint] = []
    private var largeButtonsLandscapeConstraints: [NSLayoutConstraint] = []
    private var topStackHeightConstraint: NSLayoutConstraint?
    /// Grundgröße der Leiste. Dieselbe Konstante wie in `IconLabelButton` (64).
    private static let novaSheetButtonWidth: CGFloat = 64
    private let novaCard = NovaGlassCardView()
    /// iPad: Knöpfe in der Karte verteilen, wie `CallActionsView`. Nur wenn fünf Knöpfe bei 48 pt noch passen.
    private lazy var novaPadSpreadConstraint = verticalStackView.widthAnchor
        .constraint(equalTo: novaCard.widthAnchor, constant: -120)
    private lazy var novaCompactWidthConstraint = verticalStackView.widthAnchor
        .constraint(equalTo: novaCard.widthAnchor, constant: -NovaGlassCardView.innerInset * 2)
    /// Unter 320 pt: zuerst dieser Innenrand (bis 8 pt), danach die Kreisbreite (bis 40 pt).
    private var novaInnerLeading: NSLayoutConstraint?
    private var novaInnerTrailing: NSLayoutConstraint?
    private var novaAppliedInnerInset: CGFloat = NovaGlassCardView.innerInset
    private static let novaNarrowInnerInset: CGFloat = 8
    private static let novaNarrowMinimumWidth: CGFloat = 40
    private var novaFittedWidth: CGFloat = -1
    private var novaFittedCount: Int = -1
    private var novaFittedAvailable: CGFloat = -1
    private var novaFittedWidthLocks: [NSLayoutConstraint] = []
    private var novaRowFitInProgress = false

    /// Höhe der Glas-Karte nach dem Layout. 0, solange die Karte noch keine Maße hat.
    var novaGlassCardHeight: CGFloat { novaCard.bounds.height }

    var isIncomingCall: Bool = false {
        didSet {
            guard oldValue != isIncomingCall else { return }
            topStackView.removeSubviews()
            handleContainerView.isHidden = isIncomingCall
            handleView.accessibilityElementsHidden = isIncomingCall
            if isIncomingCall {
                // Variante D: alle Knöpfe in einer Linie statt Mikrofon/Kamera/Lautsprecher + zwei großer Knöpfe darunter.
                largeHangUpButton.accessibilityIdentifier = Locators.IncomingCallPage.declineCall.rawValue
                [largeHangUpButton, audioOnlyButton, largePickUpButton].forEach {
                    $0.updateButtonWidth(width: 72.0)
                    topStackView.addArrangedSubview($0)
                }
                verticalStackView.layoutMargins = UIEdgeInsets(top: 16, left: 0, bottom: 0, right: 0)
            } else {
                establishedCallButtons.forEach(topStackView.addArrangedSubview)
                removeIncomingCallControllButtons()
                verticalStackView.layoutMargins = UIEdgeInsets(top: 7, left: 0, bottom: 0, right: 0)
            }
            // Eingehend: Kreis 72 + Abstand 8 + Beschriftung 16 = 96. Die Leiste wächst mit, statt 85 zu erzwingen.
            // Verbunden bleibt bei 85, damit sich auf normalen iPhones nichts verschiebt.
            novaApplyTopStackHeight(incoming: isIncomingCall)
            setNeedsDisplay()
        }
    }

    // MARK: - Setup

    init() {
        super.init(frame: .zero)

        self.videoButtonDisabledTapRecognizer = UITapGestureRecognizer(
            target: self,
            action: #selector(performButtonAction)
        )
        setupViews()
        createConstraints()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        backgroundColor = .clear
        microphoneButton.novaActiveState = .normal // Stumm aktiv = weiß (isSelected = Mikrofon an)
        // Kamera und Lautsprecher: an und aus bleiben neutrales Glas. Nur Stumm wird weiß.
        cameraButton.novaActiveWhiteCircle = false
        speakerButton.novaActiveWhiteCircle = false
        [
            microphoneButton, cameraButton, speakerButton, flipCameraButton, endCallButton,
            largeHangUpButton, largePickUpButton, audioOnlyButton
        ].forEach { $0.novaLegibilityShadow = true }
        topStackView.distribution = .equalSpacing
        verticalStackView.alignment = .fill
        verticalStackView.spacing = 10
        verticalStackView.isLayoutMarginsRelativeArrangement = true
        verticalStackView.layoutMargins = UIEdgeInsets(top: 4, left: 0, bottom: 0, right: 0)
        novaCard.capturesChromeInLayout = true
        novaCard.setContentHuggingPriority(.required, for: .vertical)
        novaCard.setContentCompressionResistancePriority(.required, for: .vertical)
        addSubview(novaCard)
        addSubview(verticalStackView)
        establishedCallButtons.forEach(topStackView.addArrangedSubview)
        handleView.layer.cornerRadius = 3.0
        handleView.backgroundColor = SemanticColors.View.backgroundCallDragBarIndicator
        handleContainerView.addSubview(handleView)

        [
            handleContainerView,
            topStackView
        ].forEach(verticalStackView.addArrangedSubview)

        [
            flipCameraButton,
            cameraButton,
            microphoneButton,
            speakerButton,
            endCallButton,
            largeHangUpButton,
            largePickUpButton,
            audioOnlyButton
        ].forEach { $0.addTarget(self, action: #selector(performButtonAction), for: .touchUpInside) }

        setupContentViewer()
    }

    private func createConstraints() {
        verticalStackView.translatesAutoresizingMaskIntoConstraints = false
        novaCard.translatesAutoresizingMaskIntoConstraints = false
        handleView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            novaCard.topAnchor.constraint(equalTo: topAnchor),
            novaCard.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: NovaGlassCardView.innerInset),
            novaCard.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -NovaGlassCardView.innerInset),
            novaCard.widthAnchor.constraint(equalTo: widthAnchor, constant: -NovaGlassCardView.innerInset * 2)
                .withPriority(.defaultHigh),
            novaCard.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
            novaCard.centerXAnchor.constraint(equalTo: centerXAnchor),
            verticalStackView.topAnchor.constraint(equalTo: novaCard.topAnchor, constant: 8),
            verticalStackView.bottomAnchor.constraint(equalTo: novaCard.bottomAnchor, constant: -NovaGlassCardView.innerInset),
            verticalStackView.centerXAnchor.constraint(equalTo: novaCard.centerXAnchor),
            handleView.centerXAnchor.constraint(equalTo: handleContainerView.centerXAnchor),
            handleView.topAnchor.constraint(equalTo: handleContainerView.topAnchor),
            handleView.bottomAnchor.constraint(equalTo: handleContainerView.bottomAnchor),
            handleView.heightAnchor.constraint(equalToConstant: 5),
            handleView.widthAnchor.constraint(equalToConstant: 130),
            topStackView.leadingAnchor.constraint(equalTo: verticalStackView.leadingAnchor),
            topStackView.trailingAnchor.constraint(equalTo: verticalStackView.trailingAnchor)
        ])
        let leading = verticalStackView.leadingAnchor.constraint(
            greaterThanOrEqualTo: novaCard.leadingAnchor,
            constant: NovaGlassCardView.innerInset
        )
        let trailing = verticalStackView.trailingAnchor.constraint(
            lessThanOrEqualTo: novaCard.trailingAnchor,
            constant: -NovaGlassCardView.innerInset
        )
        novaInnerLeading = leading
        novaInnerTrailing = trailing
        NSLayoutConstraint.activate([leading, trailing])
        updateNovaCardWidthMode()
        novaApplyTopStackHeight(incoming: false)
    }

    /// Volle iPad-Breite verteilt die Knöpfe. Ein schmales Fenster (auch auf dem iPad) bleibt kompakt.
    /// Unter 320 pt zieht `novaTightenNarrowRow` den Innenrand bis 8 pt und danach den Kreis bis 40 pt.
    private func updateNovaCardWidthMode() {
        let cardWidth = min(max(0, bounds.width - NovaGlassCardView.innerInset * 2), 560)
        let spread = traitCollection.horizontalSizeClass == .regular && cardWidth - 120 >= 256
        novaPadSpreadConstraint.isActive = spread
        novaCompactWidthConstraint.isActive = !spread
    }

    /// Verbunden: feste 85 pt, wie bisher. Eingehend mindestens 85, damit 96 pt Inhalt nicht bricht.
    private func novaApplyTopStackHeight(incoming: Bool) {
        topStackHeightConstraint?.isActive = false
        let constraint: NSLayoutConstraint
        if incoming {
            constraint = topStackView.heightAnchor.constraint(
                greaterThanOrEqualToConstant: NovaCallingBarLayout.designedBarHeight
            )
        } else {
            constraint = topStackView.heightAnchor.constraint(
                equalToConstant: NovaCallingBarLayout.designedBarHeight
            )
        }
        constraint.priority = .required
        constraint.isActive = true
        topStackHeightConstraint = constraint
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !novaRowFitInProgress else { return }
        let spreadBefore = novaPadSpreadConstraint.isActive
        updateNovaCardWidthMode()
        if novaPadSpreadConstraint.isActive != spreadBefore {
            novaRowFitInProgress = true
            setNeedsLayout()
            layoutIfNeeded()
            novaRowFitInProgress = false
        }
        novaFitEstablishedRow()
        novaCard.refreshFrames()
    }

    /// Innenbreite der Karte. iPad mit genug Platz: die verteilte Reihe (Karte minus 120). Sonst 16 pt je Seite.
    private var novaAvailableRowWidth: CGFloat {
        let cardWidth = min(max(0, bounds.width - NovaGlassCardView.innerInset * 2), 560)
        let spread = traitCollection.horizontalSizeClass == .regular && cardWidth - 120 >= 256
        if spread { return max(0, cardWidth - 120) }
        return max(0, cardWidth - NovaGlassCardView.innerInset * 2)
    }

    /// Dieselbe Einpassung wie die Klingel-Karte: zuerst Abstand bis 4 pt, dann Breite bis 48 pt.
    /// Erforderliche gleiche Breiten, damit „Microphone“ die Reihe nicht über den Rand schiebt.
    private func novaFitEstablishedRow() {
        guard !isIncomingCall, bounds.width > 1 else {
            if isIncomingCall {
                novaFittedWidth = -1
                novaFittedCount = -1
                novaFittedAvailable = -1
                novaReleaseFittedWidths()
                novaApplyInnerInset(NovaGlassCardView.innerInset)
            }
            return
        }
        let visible = visibleEstablishedCallButtons
        guard !visible.isEmpty else { return }
        let available = novaAvailableRowWidth
        if abs(bounds.width - novaFittedWidth) <= 0.5,
           visible.count == novaFittedCount,
           abs(available - novaFittedAvailable) <= 0.5 { return }

        novaRowFitInProgress = true
        defer { novaRowFitInProgress = false }
        novaFittedWidth = bounds.width
        novaFittedCount = visible.count
        novaFittedAvailable = available

        let narrow = UIScreen.main.bounds.width < 360
        let preferredSpacing: CGFloat = narrow ? 10 : 18
        let cardWidth = min(max(0, bounds.width - NovaGlassCardView.innerInset * 2), 560)
        let spread = traitCollection.horizontalSizeClass == .regular && cardWidth - 120 >= 256
        var inset = NovaGlassCardView.innerInset
        var fit = NovaCallButtonRow.fitted(
            visibleCount: visible.count,
            preferredWidth: Self.novaSheetButtonWidth,
            preferredSpacing: preferredSpacing,
            availableWidth: available
        )
        if !spread {
            let gaps = CGFloat(max(visible.count - 1, 0))
            let used = CGFloat(visible.count) * fit.width + gaps * fit.spacing
            if used > available + 0.5 {
                let tightened = novaTightenNarrowRow(
                    visibleCount: visible.count,
                    gaps: gaps,
                    cardWidth: cardWidth,
                    preferredSpacing: preferredSpacing
                )
                inset = tightened.inset
                fit = tightened.fit
            }
        }
        novaApplyInnerInset(inset)
        novaApplyFittedWidths(fit, visible: visible)
    }

    /// Passt nicht mehr bei 48 pt und Innenrand 16: zuerst Rand bis 8 pt, dann Kreis bis 40 pt.
    /// Die Beschriftung bleibt eine Zeile und schrumpft bis `minimumScaleFactor` (IconLabelButton).
    private func novaTightenNarrowRow(
        visibleCount: Int,
        gaps: CGFloat,
        cardWidth: CGFloat,
        preferredSpacing: CGFloat
    ) -> (inset: CGFloat, fit: NovaCallButtonRow.Fit) {
        let count = CGFloat(visibleCount)
        let floorSpacing: CGFloat = gaps > 0 ? NovaCallButtonRow.minimumSpacing : 0
        let atFloor = count * NovaCallButtonRow.minimumButtonWidth + gaps * floorSpacing
        let roomAtNarrowInset = max(0, cardWidth - Self.novaNarrowInnerInset * 2)
        if atFloor <= roomAtNarrowInset + 0.5 {
            let inset = min(
                NovaGlassCardView.innerInset,
                max(Self.novaNarrowInnerInset, (cardWidth - atFloor) / 2)
            )
            let room = max(0, cardWidth - inset * 2)
            let fit = NovaCallButtonRow.fitted(
                visibleCount: visibleCount,
                preferredWidth: Self.novaSheetButtonWidth,
                preferredSpacing: preferredSpacing,
                availableWidth: room
            )
            return (inset, fit)
        }
        let raw = count > 0 ? (roomAtNarrowInset - gaps * floorSpacing) / count : roomAtNarrowInset
        var width = min(NovaCallButtonRow.minimumButtonWidth, max(Self.novaNarrowMinimumWidth, floor(raw)))
        if count * width + gaps * floorSpacing > roomAtNarrowInset + 0.5 {
            width = max(0, floor(raw))
        }
        return (Self.novaNarrowInnerInset, NovaCallButtonRow.Fit(width: width, spacing: floorSpacing))
    }

    private func novaApplyInnerInset(_ inset: CGFloat) {
        guard abs(inset - novaAppliedInnerInset) > 0.5 else { return }
        novaAppliedInnerInset = inset
        novaCompactWidthConstraint.constant = -inset * 2
        novaInnerLeading?.constant = inset
        novaInnerTrailing?.constant = -inset
    }

    /// Hebt eine frühere Verkleinerung auf. Ohne sie bleibt die Reihe unangetastet.
    private func novaReleaseFittedWidths() {
        let hadLocks = !novaFittedWidthLocks.isEmpty
        novaFittedWidthLocks.forEach { $0.isActive = false }
        novaFittedWidthLocks.removeAll()
        let shrunk = topStackView.spacing > 0.5
        guard hadLocks || shrunk else { return }
        topStackView.spacing = 0
        establishedCallButtons.forEach { $0.updateButtonWidth(width: Self.novaSheetButtonWidth) }
    }

    private func novaApplyFittedWidths(_ fit: NovaCallButtonRow.Fit, visible: [IconLabelButton]) {
        novaFittedWidthLocks.forEach { $0.isActive = false }
        novaFittedWidthLocks.removeAll()
        topStackView.spacing = fit.spacing
        for button in visible {
            button.updateButtonWidth(width: fit.width)
            let lock = button.widthAnchor.constraint(equalToConstant: fit.width)
            lock.priority = .required
            lock.isActive = true
            novaFittedWidthLocks.append(lock)
        }
    }

    private func setupContentViewer() {
        showsLargeContentViewer = true
        scalesLargeContentImage = true

        let interaction = UILargeContentViewerInteraction(delegate: self)
        addInteraction(interaction)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateNovaCardWidthMode()
        novaFittedWidth = -1
        novaFittedAvailable = -1
        establishedCallButtons.forEach { $0.updateState() }

        [
            largePickUpButton,
            largeHangUpButton
        ].forEach { $0.updateState() }

    }

    private func addIncomingCallControllButtons() {
        largeHangUpButton.accessibilityIdentifier = Locators.IncomingCallPage.declineCall.rawValue

        [
            largeHangUpButton,
            largePickUpButton
        ].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            $0.updateButtonWidth(width: 72.0)
            $0.subtitleTransformLabel.font = FontSpec(.small, .bold).font!
            addSubview($0)
        }

        largeButtonsPortraitConstraints = [
            largeHangUpButton.centerXAnchor.constraint(equalTo: microphoneButton.centerXAnchor).withPriority(.required),
            largePickUpButton.centerXAnchor.constraint(equalTo: speakerButton.centerXAnchor).withPriority(.required),

            largeHangUpButton.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -34),
            largePickUpButton.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -34)
        ]

        largeButtonsLandscapeConstraints = [
            largeHangUpButton.centerYAnchor.constraint(equalTo: microphoneButton.centerYAnchor).withPriority(.required),
            largePickUpButton.centerYAnchor.constraint(equalTo: largeHangUpButton.centerYAnchor)
                .withPriority(.required),
            largeHangUpButton.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 20.0),
            largePickUpButton.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -20.0)
        ]
        let isPortrait = UIDevice.current.twoDimensionOrientation.isPortrait
        NSLayoutConstraint.activate(
            isPortrait ? largeButtonsPortraitConstraints : largeButtonsLandscapeConstraints
        )
    }

    private func removeIncomingCallControllButtons() {
        [
            largeHangUpButton,
            largePickUpButton
        ].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            $0.removeFromSuperview()
        }
    }

    // MARK: - State Input

    // Single entry point for all state changes.
    // All side effects should be started from this method.
    func update(with input: CallActionsViewInputType) {
        self.input = input
        microphoneButton.isSelected = !input.isMuted
        microphoneButton.isEnabled = canToggleMuteButton(input)
        videoButtonDisabledTapRecognizer?.isEnabled = !input.canToggleMediaType
        cameraButton.isEnabled = input.canToggleMediaType
        cameraButton.isSelected = input.mediaState.isSendingVideo && input.permissions.canAcceptVideoCalls
        flipCameraButton.isEnabled = input.mediaState.isSendingVideo && input.permissions.canAcceptVideoCalls
        speakerButton.isSelected = input.mediaState.isSpeakerEnabled
        speakerButton.isEnabled = canToggleSpeakerButton(input)
        novaArrangeEstablishedButtons()
        // Dieselbe Regel wie oben: im laufenden 1:1-Video bleibt Wechseln sichtbar.
        flipCameraButton.isHidden = !input.novaUsesOngoingOneToOneVideoOrder && !input.mediaState.isSendingVideo
        if isIncomingCall {
            // Variante D: Videoanruf → „Ablehnen · Nur Audio · Mit Video“; Gruppen-Audioanruf → „Ablehnen · Annehmen“.
            audioOnlyButton.isHidden = !input.isVideoCall
            largeHangUpButton.subtitleTransformLabel.text = L10n.Localizable.Voice.DeclineButton.title
            largePickUpButton.subtitleTransformLabel.text = input.isVideoCall
                ? String(localized: "nova.call.with_video", defaultValue: "With video")
                : L10n.Localizable.Voice.AcceptButton.title
            let pickUpGlyph: NovaCallGlyph = input.isVideoCall ? .kamera : .annehmen
            NovaCallGlyph.set(pickUpGlyph, on: largePickUpButton.iconButton, size: NovaCallGlyph.leistenGroesse)
        }
        updateAccessibilityElements(with: input)
        // Anzahl oder Beschriftung kann sich geändert haben. Die gemerkte Breite würde sonst
        // die neue Prüfung überspringen (Kamera aus/an in der Gruppe).
        novaFittedWidth = -1
        novaFittedCount = -1
        novaFittedAvailable = -1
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

    @objc
    private func performButtonAction(_ sender: IconLabelButton) {
        delegate?.callingActionsViewPerformAction(action(for: sender))
    }

    private func action(for button: IconLabelButton) -> CallAction {
        switch button {
        case microphoneButton: .toggleMuteState
        case cameraButton: .toggleVideoState
        case videoButtonDisabledTapRecognizer: .alertVideoUnavailable
        case speakerButton: .toggleSpeakerState
        case flipCameraButton: .flipCamera
        case endCallButton, largeHangUpButton: .terminateCall
        case largePickUpButton: .acceptCall
        case audioOnlyButton: .acceptCallAudioOnly
        default: fatalError("Unexpected Button: \(button)")
        }
    }

    // MARK: - Accessibility

    private func updateAccessibilityElements(with input: CallActionsViewInputType) {
        typealias Calling = L10n.Accessibility.Calling

        microphoneButton.accessibilityLabel = input.isMuted ? Calling.MicrophoneOnButton.description : Calling
            .MicrophoneOffButton.description
        speakerButton.accessibilityLabel = input.mediaState.isSpeakerEnabled ? Calling.SpeakerOffButton
            .description : Calling.SpeakerOnButton.description
        endCallButton.accessibilityLabel = Calling.HangUpButton.description
        cameraButton.accessibilityLabel = input.mediaState.isSendingVideo ? Calling.VideoOffButton.description : Calling
            .VideoOnButton.description
        flipCameraButton.accessibilityLabel = input.cameraType == .front ? Calling.FlipCameraBackButton
            .description : Calling.FlipCameraFrontButton.description
        // Grok MITTEL 7: VoiceOver liest, was sichtbar ist („Ablehnen“, „Nur Audio“, „Mit Video“).
        largePickUpButton.accessibilityLabel = largePickUpButton.subtitleTransformLabel.text ?? Calling.AcceptButton.description
        largeHangUpButton.accessibilityLabel = largeHangUpButton.subtitleTransformLabel.text ?? Calling.HangUpButton.description
        audioOnlyButton.accessibilityLabel = audioOnlyButton.subtitleTransformLabel.text
    }

    private func updateHandleViewAccessibilityLabel() {
        typealias Calling = L10n.Accessibility.Calling

        guard let bottomSheetScrollingDelegate else { return }
        handleView.accessibilityHint = bottomSheetScrollingDelegate.isBottomSheetExpanded
            ? Calling.SwipeDownParticipants.hint
            : Calling.SwipeUpParticipants.hint
    }

    @objc
    private func handleViewAccessibilityAction() {
        bottomSheetScrollingDelegate?.toggleBottomSheetVisibility()
        updateHandleViewAccessibilityLabel()
    }

    func viewWillRotate(toPortrait portrait: Bool) {
        guard isIncomingCall else { return }
        if portrait {
            NSLayoutConstraint.activate(largeButtonsPortraitConstraints)
            NSLayoutConstraint.deactivate(largeButtonsLandscapeConstraints)
        } else {
            NSLayoutConstraint.activate(largeButtonsLandscapeConstraints)
            NSLayoutConstraint.deactivate(largeButtonsPortraitConstraints)
        }
    }
}

// MARK: - UILargeContentViewerInteractionDelegate

extension CallingActionsView: UILargeContentViewerInteractionDelegate {

    func largeContentViewerInteraction(
        _: UILargeContentViewerInteraction,
        itemAt: CGPoint
    ) -> UILargeContentViewerItem? {
        let buttons = visibleEstablishedCallButtons
        guard !buttons.isEmpty, frame.width > 0 else { return nil }
        let itemWidth = frame.width / CGFloat(buttons.count)
        let position = min(max(Int(itemAt.x / itemWidth), 0), buttons.count - 1)
        largeContentTitle = buttons[position].subtitleTransformLabel.text
        largeContentImage = buttons[position].iconButton.imageView?.image

        return self
    }

}
