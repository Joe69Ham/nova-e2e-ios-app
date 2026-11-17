# core-crypto 10.5.3 + gruppierte Migrationen (Nova E2E)
- Quelle: github.com/wireapp/core-crypto Tag v10.5.3 (Commit adf3f47) + Commit 67ddc5c (Zweig nova/grouped-migrations):
  `migrations::runner().set_grouped(true)` – wörtlich aus Upstream d60b0e7e32 (ab v11.0.0).
- Gebaut 17.11.2026 auf dem Bau-Mac (Rust 1.97.1, Release, `--features cancellable-transactions`, iOS ≥ 16.4).
- Slices: ios-arm64, ios-x86_64-simulator. Unsigniert wie die offiziellen Pakete.
- Beleg: Abbruch-Test keystore/examples/migration_kill.rs – ohne Korrektur 42/500 dauerhaft kaputt, mit 0/1000;
  13/13 Migrations-Tests grün; Header/.swiftinterface identisch zur offiziellen 10.5.3.
- Später: Wechsel auf core-crypto ≥ 11.0.1 (eigener Punkt, Joe 17.11.2026).
