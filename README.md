![R53 Doti](docs/assets/social-preview.png)

# R53 Doti

**[English](README.md)** · **[🇹🇷 Türkçe](README.tr.md)**

Local, privacy-first **one-shot approval bridge** between your Mac, phone (iOS / Android), and Garmin Connect IQ watch for **26 fixed read-only developer commands**.

> **Independent Project:** R53 Doti is an independent open-source project and is not affiliated with, endorsed by, or developed by Garmin, Apple, Google, or OpenAI.

---

## Downloads & Store Status

| Platform | Status | Link |
|---|---|---|
| **macOS (Developer ID Signed)** | ✅ Live (`v1.0.1` Build `50` · Wi-Fi + BLE Background) | [GitHub Releases](https://github.com/mehmetyazicidev/r53-doti/releases/tag/v1.0.1-build50) |
| **iOS (TestFlight Public Beta)** | ✅ Uploaded (`v1.0.1` Build `36` · Wi-Fi + BLE Background) | [Join TestFlight](https://testflight.apple.com/join/ZkB2v2Yy) |
| **Garmin Connect IQ Store** | ✅ Live (`v1.0.9` Public) | [Connect IQ Listing](https://apps.garmin.com/apps/5fa8ad06-7915-4eaa-b8bb-59acaabf579c) |
| **Android (Google Play)** | 🚧 Phase 2 (`v1.1.0`, Kotlin/Compose) | Coming soon |

---

## Architecture

```text
[Codex / Antigravity Hook]
        │  Local Unix socket (0700, pinned macDigest SHA-256)
        ▼
   [R53 Doti.app · Mac]
        │  Local Wi-Fi (TLS 1.2 PSK 0x00A8, cellular disabled)
        ▼
 [R53 Doti · iOS / Android]
        │  Bluetooth LE (Garmin Connect IQ SDK)
        ▼
 [R53 Doti · Garmin Watch]
```

## Security Model

- Only **26 fixed read-only commands** ever reach your watch. Every other operation stays on your Mac.
- Every approval (`allowOnce`) is bound to a single request token and **never creates permanent rules**.
- **25-second fail-closed timeout:** unanswered or interrupted requests are automatically denied.
- Zero cloud servers, zero user accounts, zero analytics or telemetry.

## Documentation

- **[Installation & Pairing Guide (TR)](docs/INSTALL.md)**
- **[26 Allowlisted Commands (TR)](docs/COMMANDS.md)**
- **[Troubleshooting (TR)](docs/TROUBLESHOOTING.md)**
- **[Garmin SDK Setup (Source Builds)](scripts/setup-garmin-sdk.md)**
- **[Privacy Policy](PRIVACY.md)** · **[Security Policy](SECURITY.md)** · **[Contributing](CONTRIBUTING.md)**

## Support & License

- **Support:** https://www.mehmetyazici.com/r53-doti/
- **Privacy Policy:** https://www.mehmetyazici.com/r53-doti/privacy/
- **License:** [MIT License](LICENSE)
