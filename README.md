![R53 Doti](docs/assets/social-preview.png)

# R53 Doti

Garmin fēnix 8 (ve uyumlu Connect IQ saatleri) üzerinden geliştirme araçlarındaki **26 sabit salt okunur komut** için tek seferlik onay/ret köprüsü.

> **Bağımsız Proje:** R53 Doti bağımsız bir açık kaynak projesidir. Garmin, Apple veya OpenAI tarafından geliştirilmemiş ya da onaylanmamıştır.

---

## Ne Yapar?

Bilgisayarınızda çalışan **Codex** veya **Antigravity** gibi bir geliştirme asistanı aşağıdaki sabit salt okunur komutlardan biri için izin istediğinde:

1. İstek yerel ağ üzerinden **şifreli (`TLS 1.2 PSK`)** olarak eşleştirilmiş iPhone’unuza gider.
2. iPhone isteği Bluetooth üzerinden **Garmin saatinize** iletir.
3. Saatinizde **Onayla** (yalnız o tek komut için bir kez izin) veya **Reddet** (komutu çalıştırmadan engeller) seçersiniz.
4. **25 saniye** içinde yanıt verilmezse veya bağlantı kesilirse istek otomatik olarak engellenir (*fail-closed*).

Diğer tüm komutlar, dosya yazma işlemleri, ağ çağrıları veya ek parametreli komutlar **hiçbir zaman saate gönderilmez**; her zaman bilgisayarınızdaki normal onay penceresinde kalır.

---

## Mimari

```text
[Codex / Antigravity Hook]
        │  Yerel Unix soketi (0700, macDigest SHA-256 doğrulamalı)
        ▼
   [R53 Doti.app · Mac]
        │  Yerel ağ (TLS 1.2 PSK, hücresel ağ kapalı)
        ▼
   [R53 Doti · iPhone]
        │  Bluetooth LE (Garmin Connect IQ SDK)
        ▼
 [R53 Doti · Garmin Saat]
```

---

## Dokümantasyon (Adım Adım Rehberler)

| Rehber | İçerik |
|---|---|
| **[docs/INSTALL.md](docs/INSTALL.md)** | Son kullanıcı için baştan sona, hiçbir adımı atlamayan kurulum, eşleştirme, eklenti bağlama, ilk test ve kaldırma rehberi |
| **[docs/COMMANDS.md](docs/COMMANDS.md)** | Saate gönderilen **26 sabit salt okunur komutun** tam listesi ve engellenen / yerel incelemeye bırakılan durumlar |
| **[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)** | Sık karşılaşılan sorunlar, bildirim/izin kontrolleri, zaman aşımı ve çözüm adımları |
| **[scripts/setup-garmin-sdk.md](scripts/setup-garmin-sdk.md)** | Kaynaktan derleyenler için Garmin Connect IQ SDK ve `ConnectIQ.xcframework` kurulumu |
| **[PRIVACY.md](PRIVACY.md)** | Gizlilik politikası ve cihaz izinlerinin tam açıklaması |
| **[SECURITY.md](SECURITY.md)** | Güvenlik modeli ve güvenlik açığı bildirme |
| **[CONTRIBUTING.md](CONTRIBUTING.md)** | Katkı ve test kuralları |

---

## Hızlı Başlangıç (Özet)

1. **Saat:** Garmin saatinize `R53 Doti` uygulamasını kurun.
2. **iPhone:** `R53 Doti` uygulamasını kurun (TestFlight veya kaynaktan derleyerek) ve izinleri onaylayın.
3. **Mac:** `R53 Doti.app` uygulamasını açın (veya `./release-mac.sh` ile derleyin).
4. **Eşleştir:** iPhone’daki QR tarayıcı ile Mac ekranındaki kodu okutun ve Garmin Connect üzerinden saatinizi seçin.
5. **Eklenti / Kanca:** Codex yerel eklentisini (`Catalog`) ve/veya Antigravity `PreToolUse` kancasını (`~/.gemini/config/hooks.json`) etkinleştirin.

Tüm komutlar, JSON örnekleri ve doğrulama kontrolleri için **[docs/INSTALL.md](docs/INSTALL.md)** dosyasını izleyin.

---

## Destek ve Lisans

- **Destek:** https://mehmetyazici.com/r53-doti/
- **Gizlilik Politikası:** https://mehmetyazici.com/r53-doti/privacy/
- **Lisans:** [MIT Lisansı](LICENSE)
