# Product
<!-- impeccable:product-schema 1 -->
## Platform
macOS native, Apple Silicon, macOS 14+
## Stack
User approved SwiftUI + AppKit, CryptoKit, Argon2id. Independent implementation in account-native.
## Users
Individual users managing personal and work identities offline.
## Purpose
Local password organization with browser CSV migration, manual ordering, explicit network access, portable encrypted backups.
## Constraints
No dependency on older account-mac code. No real credentials in fixtures. No background cloud sync. Independent vaults, not enterprise RBAC. Modern native three-pane interface plus compact table and quick search. Target application size below 30 MB; measure release.
## Confirmation
Architecture and interface approved in conversation on 2026-09-05; user authorized implementation and self-testing. Browser preference unspecified: Chromium first, Safari requires signed extension infrastructure.
