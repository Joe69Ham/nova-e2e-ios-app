# Abgeschaltete eigene Design-Varianten (nicht gelöscht)

Joe, 15.11.2026: Design kommt aus der Web-App; eigene Varianten nur mit seinem OK.
Diese Dateien waren eigene Quallen-Motive (Agent, Commit 25b2af24) und sind hier aufbewahrt.
Aktiv ist an ihrer Stelle nur die Grundfarbe #05070A der Web-App.

- 1-…: Kanal-Banner (WireMessaging)
- 2-…: Kanal-Banner (WireConversations)
- 3-…: Anmelde-Hintergrundbild (WireAuthentication, nicht mehr verwendet)

Die eigene Quallen-Animation `WireUI/Sources/WireDesign/Nova/NovaBackdropView.swift` bleibt im Code und ist über
`NovaJelliesStyle.useWebJellies = true` abgeschaltet.

iOS (15.11.2026, Joe: nichts, was nicht im Web ist): `Shield.imageset-Shield White.svg` (silbern nachgezeichnetes Schild:
Startbild, Bildschirmschutz, Platzhalter) und `RoundIcon.imageset-Round icon.svg` (eigenes Schild für die QR-Code-Mitte)
sind ersetzt durch das Original-Schild der Web-App (novae2e-schild-frei). CallKit nutzt weiter die einfarbige Silhouette
`wire-logo-letter` (Apple verlangt ein Vorlagenbild).
