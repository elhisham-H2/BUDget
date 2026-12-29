# Security Policy

BUDget stores financial and identity data, so security reports are taken seriously.

## Supported versions

| Version | Supported |
| :--- | :--- |
| `main` (latest) | ✅ |
| Older betas | ❌ |

## Reporting a vulnerability

Please **do not open a public issue** for security problems.

1. Use GitHub's **[private vulnerability reporting](../../security/advisories/new)** (Security tab → *Report a vulnerability*), or contact the maintainer through the link in the README.
2. Include the affected feature, steps to reproduce, and the impact.
3. You'll get an acknowledgement within a few days, and a fix or mitigation plan once it's confirmed.

## Security design

- **Passwords:** PBKDF2-HMAC-SHA512 (210,000 rounds, salted) with constant-time verification.
- **Brute-force protection:** escalating lockout after 5 failed attempts.
- **Two-factor:** TOTP (RFC 6238) plus single-use, hashed recovery codes.
- **Card & ID Vault:** AES-256-GCM with a device-only Keychain key; Face ID for IDs and payment cards, plus a PIN for the passport, licence and ID. Passes and the health card open without them.
- **Backups:** optional AES-256-GCM encryption with a PBKDF2-derived key.
- **Storage:** data stays on the device by default (SwiftData/SQLite under iOS Data Protection on iPhone).
- **BUDget Cloud (optional):** someone who signs up has their budget stored in Google Firebase so it can sync. The rules in [`shared/firestore.rules`](shared/firestore.rules) only let an account read or change its own data, & they check every field. Google encrypts it in transit & at rest. It isn't end-to-end encrypted, so whoever runs the Firebase project could technically open it. Cloud passwords are handled by Firebase & can't be read.
- **Never uploaded to BUDget Cloud:** full card numbers, the ID Vault & health details.
- **Backup files:** a file that was changed, or that asks for an unsafe amount of work to open, is refused.
- **Website:** only its own scripts & Google's sign-in can run, other sites can't put it in a frame, & the camera, microphone & payment features are switched off.
