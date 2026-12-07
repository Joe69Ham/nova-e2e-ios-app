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
import WireTestingPackage
import XCTest
@testable import Wire

private final class MockAudioRecordViewControllerDelegate: NSObject, AudioRecordViewControllerDelegate {

    var cancelCallCount: UInt = 0
    var sendCallCount: UInt = 0
    var sentURL: URL?

    func audioRecordViewControllerDidCancel(_ audioRecordViewController: AudioRecordBaseViewController) {
        cancelCallCount += 1
    }

    func audioRecordViewControllerDidStartRecording(_ audioRecordViewController: AudioRecordBaseViewController) {}

    func audioRecordViewControllerWantsToSendAudio(
        _ audioRecordViewController: AudioRecordBaseViewController,
        recordingURL: URL,
        duration: TimeInterval,
        filter: AVSAudioEffectType
    ) {
        sendCallCount += 1
        sentURL = recordingURL
    }
}

final class AudioRecordViewControllerTests: XCTestCase {

    var sut: AudioRecordViewController!
    fileprivate var delegate: MockAudioRecordViewControllerDelegate!
    var userSession: UserSessionMock!
    var audioRecorder: MockAudioRecorder!
    private var snapshotHelper: SnapshotHelper!

    override func setUp() {
        super.setUp()
        snapshotHelper = SnapshotHelper()
        accentColor = .blue
        userSession = UserSessionMock()
        // Use a mock recorder so no real recordLevelCallBack fires extra
        // SCSiriWaveformView phase advances between init and snapshot.
        audioRecorder = MockAudioRecorder()
        sut = AudioRecordViewController(audioRecorder: audioRecorder, userSession: userSession)
        delegate = MockAudioRecordViewControllerDelegate()
        sut.delegate = delegate
        sut.updateTimeLabel(123)
        sut.setOverlayState(.default, animated: false)
    }

    override func tearDown() {
        sut = nil
        delegate = nil
        userSession = nil
        audioRecorder = nil
        snapshotHelper = nil

        super.tearDown()
    }

    func verify(
        file: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line
    ) {
        let view = sut.prepareForSnapshot()
        _ = view.addWidthConstraint(width: 375)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        snapshotHelper.verify(
            matching: view,
            file: file,
            testName: testName,
            line: line
        )
    }

    func testThatItRendersViewControllerCorrectlyState_Recording() {
        // when
        XCTAssertEqual(sut.recordingState, AudioRecordState.recording)

        // then
        verify()
    }

    func testThatItRendersViewControllerCorrectlyState_Recording_WithTime() {
        // when
        XCTAssertEqual(sut.recordingState, AudioRecordState.recording)

        // then
        verify()
    }

    func testThatItRendersViewControllerCorrectlyState_Recording_WithTime_Visualization() {
        // when
        XCTAssertEqual(sut.recordingState, AudioRecordState.recording)
        sut.updateTimeLabel(123)
        sut.audioPreviewView.updateWithLevel(0.2)
        sut.setOverlayState(.expanded(0), animated: false)

        // then
        verify()
    }

    func testThatItRendersViewControllerCorrectlyState_Recording_WithTime_Visualization_Full() {
        // when
        XCTAssertEqual(sut.recordingState, AudioRecordState.recording)
        sut.updateTimeLabel(123)
        sut.audioPreviewView.updateWithLevel(0.8)
        sut.setOverlayState(.expanded(1), animated: false)

        // then
        verify()
    }

    func testThatItRendersViewControllerCorrectlyState_FinishedRecording() {
        // when
        sut.recordingState = .finishedRecording

        // then
        verify()
    }

    func testThatItRendersViewControllerCorrectlyState_FinishedRecording_Playing() {
        // when
        sut.recordingState = .finishedRecording
        sut.buttonOverlay.playingState = .playing
        sut.updateTimeLabel(343)

        // then
        verify()
    }

    func testThatItCallsItsDelegateWhenCancelIsPressed() {
        // when
        sut.cancelButton.sendActions(for: .touchUpInside)

        // then
        XCTAssertEqual(delegate.cancelCallCount, 1)
        XCTAssertTrue(sut.versandAbgebrochen)
    }

    func testHinweisSendetNurAufDemText() {
        audioRecorder.fileURL = nil
        sut.recordingState = .finishedRecording
        let container = sut.prepareForSnapshot()
        _ = container.addWidthConstraint(width: 375)
        container.setNeedsLayout()
        container.layoutIfNeeded()

        let rahmen = sut.topTooltipLabel.convert(sut.topTooltipLabel.bounds, to: sut.topContainerView)
        XCTAssertFalse(rahmen.isEmpty)
        sut.reagiereAufOberenTipp(an: CGPoint(x: rahmen.midX, y: rahmen.midY))
        XCTAssertEqual(delegate.cancelCallCount, 0)
        XCTAssertFalse(sut.versandLaeuft)

        let daneben = CGPoint(x: rahmen.minX - 8, y: rahmen.midY)
        XCTAssertFalse(NovaAufnahmeTreffer.hinweisTreffer(rahmen: rahmen, punkt: daneben))
        sut.reagiereAufOberenTipp(an: daneben)
        XCTAssertEqual(delegate.cancelCallCount, 1)
    }

    func testHinweisWaehrendDerAufnahmeBrichtAb() {
        sut.recordingState = .recording
        let container = sut.prepareForSnapshot()
        _ = container.addWidthConstraint(width: 375)
        container.layoutIfNeeded()
        let rahmen = sut.topTooltipLabel.convert(sut.topTooltipLabel.bounds, to: sut.topContainerView)
        sut.reagiereAufOberenTipp(an: CGPoint(x: rahmen.midX, y: rahmen.midY))
        XCTAssertEqual(delegate.cancelCallCount, 1)
        XCTAssertFalse(sut.versandLaeuft)
    }

    func testXVerhindertDenAbschlussUndVersandIstEinmalig() {
        XCTAssertTrue(sut.beginneVersand())
        XCTAssertTrue(sut.versandLaeuft)
        XCTAssertFalse(sut.beginneVersand())

        let datei = URL(fileURLWithPath: "/tmp/aufnahme.m4a")
        sut.cancelButtonPressed(sut.cancelButton)
        XCTAssertTrue(sut.versandAbgebrochen)
        XCTAssertEqual(delegate.cancelCallCount, 1)

        sut.schliesseVersandAb(erfolg: true, datei: datei, dauer: 3)
        XCTAssertEqual(delegate.sendCallCount, 0)
        XCTAssertFalse(sut.beginneVersand())
    }

    func testAbschlussLaedtHochSolangeNichtAbgebrochen() {
        let datei = URL(fileURLWithPath: "/tmp/aufnahme.m4a")
        XCTAssertTrue(sut.beginneVersand())
        sut.schliesseVersandAb(erfolg: false, datei: datei, dauer: 2)
        XCTAssertEqual(delegate.sendCallCount, 0)
        XCTAssertFalse(sut.versandLaeuft)

        XCTAssertTrue(sut.beginneVersand())
        sut.schliesseVersandAb(erfolg: true, datei: datei, dauer: 2)
        XCTAssertEqual(delegate.sendCallCount, 1)
        XCTAssertEqual(delegate.sentURL, datei)
        XCTAssertFalse(sut.beginneVersand())
    }

}

private extension UIViewController {
    @discardableResult
    func prepareForSnapshot() -> UIView {
        beginAppearanceTransition(true, animated: false)
        endAppearanceTransition()

        let container = UIView()
        container.addSubview(view)
        container.translatesAutoresizingMaskIntoConstraints = false
        view.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            view.heightAnchor.constraint(equalToConstant: 112),
            container.heightAnchor.constraint(equalToConstant: 130),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])

        return container
    }
}
