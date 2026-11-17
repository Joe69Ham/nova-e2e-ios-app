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

class TitleView: UIView, DynamicTypeCapable {

    // MARK: - Properties

    var titleColor: UIColor?
    var titleFont: FontSpec?
    var tapHandler: ((UIButton) -> Void)?

    private let stackView = UIStackView(axis: .vertical)
    let titleButton = UIButton()
    private let subtitleLabel = UILabel()

    // MARK: - Initialization

    init(color: UIColor? = nil, fontSpec: FontSpec? = nil) {
        super.init(frame: CGRect.zero)
        isAccessibilityElement = true
        accessibilityIdentifier = "Name"

        if let color, let font = fontSpec {
            self.titleColor = color
            self.titleFont = font
        }

        createViews()
        createConstraints()
    }

    // MARK: - Private methods

    private func createConstraints() {

        stackView.fitIn(view: self)
    }

    private func createViews() {
        titleButton.addTarget(self, action: #selector(titleButtonTapped), for: .touchUpInside)
        stackView.distribution = .fillProportionally
        stackView.alignment = .center
        addSubview(stackView)
        [titleButton, subtitleLabel].forEach(stackView.addArrangedSubview)
    }

    // MARK: - Methods

    @objc
    func titleButtonTapped(_ sender: UIButton) {
        tapHandler?(sender)
    }

    func configure(
        leadingIcons: [NSTextAttachment],
        title: String,
        trailingIcons: [NSTextAttachment],
        subtitle: String?,
        interactive: Bool,
        showInteractiveIcon: Bool
    ) {
        guard let font = titleFont, let color = titleColor else { return }
        let shouldShowInteractiveIcon = interactive && showInteractiveIcon
        let normalLabel = IconStringsBuilder.iconString(
            leadingIcons: leadingIcons,
            title: title,
            trailingIcons: trailingIcons,
            interactive: shouldShowInteractiveIcon,
            color: color,
            titleFont: Self.novaCapped(titleFont?.font)
        )

        titleButton.titleLabel!.font = Self.novaCapped(font.font)
        // Nova E2E: IconStringsBuilder setzt keine Schrift auf den Titeltext – ohne ausdrückliche Schrift nimmt der Knopf
        // seine Standardschrift, die mit Dynamic Type unbegrenzt wächst (Titel überdeckte bei größter Schrift den Chat)
        if let begrenzt = Self.novaCapped(font.font) {
            let mitSchrift = NSMutableAttributedString(attributedString: normalLabel)
            mitSchrift.enumerateAttribute(.attachment, in: NSRange(location: 0, length: mitSchrift.length)) { anhang, bereich, _ in
                if anhang == nil { mitSchrift.addAttribute(.font, value: begrenzt, range: bereich) }
            }
            titleButton.setAttributedTitle(mitSchrift, for: [])
        }
        // Nova E2E (Dynamic Type): langer Druck zeigt den ganzen Titel groß (Bedienungshilfen-Schriftgrößen)
        titleButton.showsLargeContentViewer = true
        titleButton.largeContentTitle = title
        titleButton.titleLabel?.lineBreakMode = .byTruncatingTail
        if titleButton.attributedTitle(for: []) == nil || Self.novaCapped(font.font) == nil {
            titleButton.setAttributedTitle(normalLabel, for: [])
        }
        titleButton.isEnabled = interactive
        titleButton.setContentCompressionResistancePriority(UILayoutPriority(rawValue: 1000), for: .vertical)

        subtitleLabel.isHidden = subtitle == nil
        subtitleLabel.text = subtitle
        subtitleLabel.font = .smallLightFont

    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func redrawFont() {
        titleButton.titleLabel!.font = Self.novaCapped(titleFont?.font)
    }

    /// Nova E2E (Joe, Dynamic-Type-Prüfung): Titel in der Kopfzeile wächst mit, aber höchstens bis 24 pt – sonst
    /// überdeckt er bei den größten Bedienungshilfen-Größen den Chat (wie bei Apples Navigationsleisten)
    static func novaCapped(_ font: UIFont?) -> UIFont? {
        guard let font else { return nil }
        return font.pointSize > 24 ? font.withSize(24) : font
    }
}

// MARK: NSTextAttachment Extension

extension NSTextAttachment {

    static func downArrow(color: UIColor, size: StyleKitIcon.Size = .nano) -> NSTextAttachment {
        let attachment = NSTextAttachment()
        attachment.image = StyleKitIcon.downArrow.makeImage(
            size: size,
            color: SemanticColors.Icon.foregroundPlainDownArrow
        ).withRenderingMode(.alwaysTemplate)
        return attachment
    }
}
