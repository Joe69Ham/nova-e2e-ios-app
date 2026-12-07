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

import ObjectiveC
import UIKit

/// Treffer der Aufnahme-Leiste (Joe 18.11.). Der Haken liegt über der Eingabeleiste;
/// Eltern mit `clipsToBounds == false` lassen den Tipp trotzdem nicht durch.
enum NovaAufnahmeTreffer {

    static let mindestseite: CGFloat = 44
    private static let vorfahrAbstand: CGFloat = 80

    enum HinweisAktion: Equatable {
        case senden
        case abbrechen
    }

    /// „Zum Senden tippen“ sendet nur nach der Aufnahme. Während der Aufnahme bleibt Abbrechen.
    static func aktionBeimHinweis(aufnahmeFertig: Bool) -> HinweisAktion {
        aufnahmeFertig ? .senden : .abbrechen
    }

    /// Trefferfläche des Hinweistexts. Die Höhe wächst höchstens auf 44 pt, die Breite bleibt der Text.
    static func hinweisZiel(_ rahmen: CGRect) -> CGRect {
        guard rahmen.width > 0, rahmen.height > 0, rahmen.height < mindestseite else { return rahmen }
        let fehlend = mindestseite - rahmen.height
        return rahmen.insetBy(dx: 0, dy: -fehlend / 2)
    }

    static func hinweisTreffer(rahmen: CGRect, punkt: CGPoint) -> Bool {
        guard rahmen.width > 0, rahmen.height > 0 else { return false }
        return hinweisZiel(rahmen).contains(punkt)
    }

    /// Hängt die durchsichtige Schicht an den ersten Vorfahren, der deutlich höher ist als die Leiste.
    /// Das Fenster selbst bleibt frei, damit ein darüber liegender Anruf seine Tippflächen behält.
    static func aktualisiereSchicht(
        bestehende: NovaAufnahmeTrefferSchicht?,
        von aufnahme: UIViewController,
        senden: UIView,
        abspielen: UIView,
        abbrechen: UIView
    ) -> NovaAufnahmeTrefferSchicht? {
        guard let traeger = hoherVorfahre(von: aufnahme) else {
            entferne(bestehende)
            return nil
        }

        let schicht = bestehende ?? NovaAufnahmeTrefferSchicht()
        schicht.senden = senden
        schicht.abspielen = abspielen
        schicht.abbrechen = abbrechen
        if schicht.superview !== traeger {
            if let alt = schicht.superview {
                schicht.removeFromSuperview()
                NovaAufnahmeTraegerKlasse.zurueck(alt)
            }
            traeger.addSubview(schicht)
        }
        schicht.frame = traeger.bounds
        schicht.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        traeger.bringSubviewToFront(schicht)
        // Eine später darüber gelegte Taste (Mikro) darf Senden, Abspielen und X nicht schlucken.
        NovaAufnahmeTraegerKlasse.aktiviere(traeger)
        return schicht
    }

    static func entferne(_ schicht: NovaAufnahmeTrefferSchicht?) {
        guard let schicht else { return }
        let traeger = schicht.superview
        schicht.removeFromSuperview()
        if let traeger {
            NovaAufnahmeTraegerKlasse.zurueck(traeger)
        }
    }

    private static func hoherVorfahre(von aufnahme: UIViewController) -> UIView? {
        guard aufnahme.isViewLoaded, aufnahme.view.window != nil else { return nil }

        var kandidat = aufnahme.parent
        while let vc = kandidat {
            if vc.isViewLoaded, vc.view.bounds.height >= aufnahme.view.bounds.height + vorfahrAbstand {
                return vc.view
            }
            kandidat = vc.parent
        }
        return nil
    }
}

/// Fragt die Trefferschicht, bevor spätere Geschwister die Tasten verdecken.
private enum NovaAufnahmeTraegerKlasse {

    private static var schluessel: UInt8 = 0

    static func aktiviere(_ traeger: UIView) {
        if objc_getAssociatedObject(traeger, &schluessel) != nil {
            return
        }
        guard let klasse = object_getClass(traeger) else { return }

        let name = klassenName(von: klasse)
        let unter: AnyClass
        if let vorhanden = NSClassFromString(name) {
            unter = vorhanden
        } else {
            guard let paar = objc_allocateClassPair(klasse, name, 0),
                  let methode = class_getInstanceMethod(klasse, #selector(UIView.hitTest(_:with:))) else {
                return
            }
            let sel = #selector(UIView.hitTest(_:with:))
            let original = method_getImplementation(methode)
            let block: @convention(block) (UIView, CGPoint, UIEvent?) -> UIView? = { view, punkt, ereignis in
                for sub in view.subviews.reversed() {
                    guard let schicht = sub as? NovaAufnahmeTrefferSchicht else { continue }
                    let lokal = view.convert(punkt, to: schicht)
                    if let treffer = schicht.hitTest(lokal, with: ereignis) {
                        return treffer
                    }
                }
                let fn = unsafeBitCast(
                    original,
                    to: (@convention(c) (UIView, Selector, CGPoint, UIEvent?) -> UIView?).self
                )
                return fn(view, sel, punkt, ereignis)
            }
            class_addMethod(paar, sel, imp_implementationWithBlock(block), method_getTypeEncoding(methode))
            objc_registerClassPair(paar)
            unter = paar
        }

        objc_setAssociatedObject(
            traeger,
            &schluessel,
            NSStringFromClass(klasse),
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
        object_setClass(traeger, unter)
    }

    static func zurueck(_ traeger: UIView) {
        guard traeger.subviews.contains(where: { $0 is NovaAufnahmeTrefferSchicht }) == false,
              let name = objc_getAssociatedObject(traeger, &schluessel) as? String,
              let original = NSClassFromString(name) else {
            return
        }
        object_setClass(traeger, original)
        objc_setAssociatedObject(traeger, &schluessel, nil, .OBJC_ASSOCIATION_ASSIGN)
    }

    private static func klassenName(von klasse: AnyClass) -> String {
        let roh = NSStringFromClass(klasse)
        let sicher = String(roh.map { $0.isLetter || $0.isNumber ? $0 : "_" })
        return sicher + "_NovaTreffer"
    }
}

/// Liefert Senden, Abspielen und Abbrechen, auch wenn sie außerhalb der Leiste liegen.
/// Überall sonst ist die Schicht durchlässig.
final class NovaAufnahmeTrefferSchicht: UIView {

    weak var senden: UIView?
    weak var abspielen: UIView?
    weak var abbrechen: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        taste(an: point) != nil
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha >= 0.01 else { return nil }
        guard let taste = taste(an: point) else { return nil }
        let lokal = convert(point, to: taste)
        return taste.hitTest(lokal, with: event) ?? taste
    }

    private func taste(an punkt: CGPoint) -> UIView? {
        for kandidat in [senden, abspielen, abbrechen] {
            guard let kandidat, sichtbar(kandidat) else { continue }
            if kandidat.convert(kandidat.bounds, to: self).contains(punkt) {
                return kandidat
            }
        }
        return nil
    }

    /// Versteckt, fast unsichtbar oder gesperrt irgendwo bis zum Träger der Schicht: kein Treffer.
    private func sichtbar(_ view: UIView) -> Bool {
        guard view.window != nil else { return false }

        var aktuelle: UIView? = view
        while let sicht = aktuelle {
            if sicht.isHidden || sicht.alpha < 0.01 || !sicht.isUserInteractionEnabled {
                return false
            }
            if sicht === superview {
                break
            }
            aktuelle = sicht.superview
        }
        return true
    }
}

/// Der Hintergrund-Tipp der Eingabeleiste darf Tasten nicht schlucken.
/// Ein Textfeld ist kein `UIControl` und klappt die Tastenleiste weiter zu.
final class NovaEingabeTipp: NSObject, UIGestureRecognizerDelegate {

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var sicht: UIView? = touch.view
        while let aktuelle = sicht {
            if aktuelle is UIControl {
                return false
            }
            sicht = aktuelle.superview
        }
        return true
    }
}
