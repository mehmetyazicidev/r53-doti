![R53 Doti](docs/assets/social-preview.png)

# R53 Doti

**[English](README.md)** · **[🇹🇷 Türkçe](README.tr.md)**

Garmin fēnix 8 (ve uyumlu Connect IQ saatleri) üzerinden geliştirme araçlarındaki **26 sabit salt okunur komut** için yerel ve şifreli tek seferlik onay/ret köprüsü.

> **Bağımsız Proje:** R53 Doti bağımsız bir açık kaynak projesidir. Garmin, Apple, Google veya OpenAI tarafından geliştirilmemiş ya da onaylanmamıştır.

---

## İndirmeler ve Mağaza Durumu

| Platform | Durum | Bağlantı |
|---|---|---|
| **macOS (Developer ID İmzalı)** | ✅ Yayında (`v1.0.1` Build `50` · Wi-Fi + BLE Arka Plan) | [GitHub Releases](https://github.com/mehmetyazicidev/r53-doti/releases/tag/v1.0.1-build50) |
| **iOS (TestFlight Public Beta)** | ✅ Yüklendi (`v1.0.1` Build `36` · Wi-Fi + BLE Arka Plan) | [TestFlight’a Katıl](https://testflight.apple.com/join/ZkB2v2Yy) |
| **Garmin Connect IQ Store** | ✅ Yayında (`v1.0.9` Public) | [Connect IQ Mağazası](https://apps.garmin.com/apps/5fa8ad06-7915-4eaa-b8bb-59acaabf579c) |
| **Android (Google Play)** | 🚧 Faz 2 (`v1.1.0`, Kotlin/Compose) | Yakında |

---

## Mimari

```text
[Codex / Antigravity Hook]
        │  Yerel Unix soketi (0700, macDigest SHA-256 doğrulamalı)
        ▼
   [R53 Doti.app · Mac]
        │  Yerel Wi-Fi (TLS 1.2 PSK 0x00A8, hücresel ağ kapalı)
        ▼
 [R53 Doti · iOS / Android]
        │  Bluetooth LE (Garmin Connect IQ SDK)
        ▼
 [R53 Doti · Garmin Saat]
```

## Güvenlik Modeli

- Yalnız **26 sabit salt okunur komut** saate iletilir; diğer tüm işlemler bilgisayarınızda kalır.
- Her onay (`allowOnce`) tek bir istek belirtecine bağlıdır ve **kalıcı izin kuralı oluşturmaz**.
- **25 saniye fail-closed:** Yanıtsız kalan veya bağlantısı kesilen istekler otomatik olarak engellenir.
- Harici sunucu, kullanıcı hesabı, analitik veya telemetri içermez.

## Dokümantasyon

- **[Adım Adım Kurulum ve Eşleştirme Rehberi](docs/INSTALL.md)**
- **[26 Sabit Salt Okunur Komut Listesi](docs/COMMANDS.md)**
- **[Sorun Giderme (Troubleshooting)](docs/TROUBLESHOOTING.md)**
- **[Garmin SDK Kurulumu (Kaynaktan Derleme)](scripts/setup-garmin-sdk.md)**
- **[Gizlilik Politikası](PRIVACY.md)** · **[Güvenlik](SECURITY.md)** · **[Katkıda Bulunma](CONTRIBUTING.md)**

## Destek ve Lisans

- **Destek:** https://www.mehmetyazici.com/r53-doti/
- **Gizlilik Politikası:** https://www.mehmetyazici.com/r53-doti/privacy/
- **Lisans:** [MIT Lisansı](LICENSE)
