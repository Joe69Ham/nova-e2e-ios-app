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

/// Nova E2E (Joe, Build-11-Feedback): Fotos und Videos, die in Nova mit der Kamera aufgenommen werden, kommen NICHT
/// automatisch in die Galerie (Wire speicherte sie dort ab und fragte deshalb sofort nach der Fotomediathek).
/// Die Abfrage erscheint nur, wenn der Nutzer ein Bild bewusst über „Speichern“ sichert.
enum NovaPhotoLibrary {
    static let savesCameraCapturesAutomatically = false
}
