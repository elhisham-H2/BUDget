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
- **Card & ID Vault:** AES-256-GCM with a device-only Keychain key; Face ID unlock.
- **Backups:** optional AES-256-GCM encryption with a PBKDF2-derived key.
- **Storage:** all data stays on the device (SwiftData/SQLite under iOS Data Protection); there is no BUDget server.
