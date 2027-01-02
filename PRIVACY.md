# BUDget Privacy Policy

Updated January 1, 2027 · Version 3

> Zero ads, zero trackers, local-first cryptography, and exact transparency over optional features.

## 1. Executive Summary & Zero-Tracking Commitment

BUDget is architected on a strict local-first, zero-surveillance principle: your budget ledger belongs on your device. We display zero third-party advertisements, embed zero behavioural advertising SDKs or analytics trackers, never build behavioral marketing profiles, and never sell, rent, or broker your personal, financial, faith, or health data to anyone.

## 2. Data Stored Locally on Your Device

Unless you explicitly sign in to optional BUDget Cloud, every account, transaction, category, bill, debt, paycheck, tax reserve, savings goal, shopping list, school deadline, timetable, prayer log, business client record, and reminder stays exclusively inside BUDget's private on-device application sandbox. Sensitive identity metadata—such as phone numbers, birthdays, and security recovery answers—are stored in Apple's hardware-backed iOS/macOS Keychain rather than plaintext files.

## 3. Vault Cryptography (AES-256-GCM & Keychain)

The Card & ID Vault, Password Vault, two-factor TOTP authenticator secrets, health cycle/wellness vault, and Document Locker encrypted PDFs are sealed on-device using 256-bit AES-GCM authenticated encryption backed by Cryptographic Keys stored solely inside your device Keychain with biometric/passcode protection. App Lock PINs and vault passwords are derived and verified using one-way salted cryptographic hashes and are never stored or transmitted in readable form.

## 4. Companion Devices, Widgets & Live Activities

If you use BUDget Home Screen widgets, Lock Screen complications, Control Center actions, Live Activities, Apple Watch, or Apple TV, BUDget writes a minimized display snapshot via your encrypted local App Group container, WatchConnectivity session, or private Apple Watch/TV handoff. Sensitive records—including Card & ID Vault payment numbers, PINs, TOTP secrets, health logs, and unmasked credentials—are excluded from Watch, TV, and Home Screen widget caches by design.

## 5. Bank Alerts, Shortcuts & Statement Imports

Automatic transaction capture via Apple Shortcuts (including KOHO, Scotiabank, Interac e-Transfer, Gmail/Mail purchase notifications, or Apple Pay card alerts) parses notification text 100% locally on your device. Importing CSV, OFX, QFX, PDF statements, or receipt photos runs entirely through local parsers and Apple's on-device Vision OCR framework—neither raw email credentials nor statement documents are ever sent to BUDget servers.

## 6. Optional BUDget Cloud Sync & Explicit Exclusions

Creating or signing into BUDget Cloud is completely optional. When enabled, your authentication identifier, display name, email, and core workspace budget ledger (including income, expenses, budgets, bills, debt plan, work/tax totals, receipt metadata without image binaries, car service summaries, and hangout locations rounded to ~1 km) are stored in Google Firebase Firestore restricted by security rules scoped strictly to your authenticated UID so your authorized devices can stay in sync. Even in BUDget Cloud, your Password Vault, TOTP codes, Card & ID Vault, App PINs, contact identity Keychain items, exact spending GPS coordinates, Apple Health metrics, cycle vault, faith logs, AI chat history, and raw receipt images are NEVER uploaded.

## 7. User-Controlled Encrypted Backups & Tax Archives

When you enable scheduled iCloud backups or manually export a BUDget backup file, the archive is encrypted locally using your chosen backup passphrase before being written to your chosen folder. Neither Apple nor the BUDget developer holds your passphrase or can decrypt those files. Generating an Accountant Tax ZIP creates a user-triggered archive on-device; temporary share copies are automatically wiped after sharing.

## 8. Apple Health, Wellness & Cycle Vault Isolation

Health & Wellness features remain disabled unless you opt in. Cycle dates, symptoms, medications, food notes, and custom workout logs live inside an encrypted local vault gated by Face ID / Touch ID / passcode and are strictly excluded from BUDget Cloud, backups shared across devices, and AI conversation memory. Metrics read from Apple HealthKit (steps, movement, exercise, stand, sleep, heart rate, respiratory readings) remain ephemeral in memory for display unless you explicitly enable the 'Show today on my widgets' toggle for daily activity rings on your own iPhone.

## 9. On-Device AI & Coach Memory

Buddy ($) and Bud (¢) coaching uses deterministic calculations plus Apple Intelligence (FoundationModels) executing locally on supported Apple Silicon hardware when enabled. Your coaching chats and explicit 'remember' notes stay on your device, are never uploaded for AI model training, and automatically reject storage of credit card numbers, passwords, or private health records.

## 10. VPN & Encrypted DNS Shield (NetworkExtension)

When you enable the optional VPN & Encrypted DNS Shield, BUDget configures Apple's system NetworkExtension APIs using either encrypted DNS-over-HTTPS / DNS-over-TLS resolvers (such as Cloudflare 1.1.1.1 or Quad9) or your own WireGuard server parameters. BUDget operates zero proxy servers of its own and maintains zero logs of your browsing history, DNS lookups, or IP traffic.

## 11. Location, Camera, Photos, Calendar & Notifications

System permissions are requested just-in-time only when you invoke an optional feature: Location computes local Qibla direction, prayer/Shabbat times, weather forecasts, nearby card perks, or optional spend tags; Camera & Photos scan receipts, barcodes, or class timetables; Calendar checks upcoming event times and drives Apple Maps ETA alerts so Buddy knows when to remind you to leave; Notifications deliver local bill, prayer/Athan, bedtime, school, expiry, and cycle alerts. None of these raw permissions grant server-side tracking, and any permission can be revoked anytime in OS Settings.

## 12. Third-Party Network Lookups (Minimum Necessary)

When you trigger specific online features, BUDget contacts external endpoints directly from your device without your name or account profile: (a) MET Norway (api.met.no) receives rounded ~1 km coordinates for weather; (b) public currency FX and bullion feeds fetch market exchange rates; (c) alquran.cloud, islamic.network, and bible.helloao.org deliver requested scripture chapters or audio streams (receiving only your IP and requested chapter); (d) Have I Been Pwned Password Check sends only the first 5 characters of a SHA-1 password hash (k-anonymity) so full passwords never leave your device; (e) Apple Maps resolves place search and travel ETAs; (f) custom bank feed URLs contact only the endpoint you explicitly enter.

## 13. Password Vault Breach Checks & App Store Purchases

Purchases and regional tax computation (HST, GST, PST, QST, US state sales tax, VAT) are processed solely by Apple through StoreKit and your Apple Account storefront. BUDget verifies active entitlement status only and never receives your Apple Account password or credit card number.

## 14. Data Retention & Permanent Deletion

Local data stays on your device until you delete entries, wipe a profile, or uninstall the app (user-exported backup files remain wherever you stored them). Deleting your optional BUDget Cloud account in Settings immediately purges your cloud Firestore document hierarchy. We retain zero shadow copies once cloud deletion completes.

## 15. Children & Family Workspaces

BUDget is not directed to children under 13 without verifiable parental consent. Within a supervised Family workspace, a parent or guardian creates and controls child allowance profiles solely on authorized family devices.

## 16. Your Regional Privacy Rights (PIPEDA, Quebec Law 25, GDPR, CCPA/CPRA)

Depending on where you live—including Canada (PIPEDA / Quebec Law 25), the EEA/UK (GDPR/UK GDPR), California (CCPA/CPRA), or other jurisdictions—you have the right to access, rectify, export in a portable format, restrict processing of, or permanently delete your personal data, and to withdraw consent at any time. Because BUDget stores most data locally under your control and never sells or shares personal data for cross-context behavioral advertising, you can exercise nearly all access, portability, and deletion rights directly inside Settings → Data & Cloud.

## 17. Security Incident Commitment

We minimize risk by keeping vaults client-side encrypted and limiting cloud payloads. Should a confirmed security vulnerability ever affect optional BUDget Cloud infrastructure, we will promptly patch the affected service, increment policy notices if required, and publish transparent remediation guidance through in-app notices and our official repository.

## 18. Policy Updates & Privacy Contact

When material privacy practices change, we update the LegalDocument version, revise this policy's date, and prompt in-app acknowledgment where required. For privacy requests, questions, or disclosures, use Get Help in Settings or submit a general inquiry (without personal or financial secrets) at https://github.com/elhisham-H2/BUDget/issues.
