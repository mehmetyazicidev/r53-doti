# R53 Doti — Adım Adım Kurulum ve Kullanım Rehberi

Bu rehber, **hiçbir teknik ayrıntıyı atlamadan** R53 Doti’yi Mac, iPhone ve Garmin saatinizde sıfırdan kurup çalıştırmanız için hazırlanmıştır.

---

## Gereksinimler

Başlamadan önce aşağıdakilerin hazır olduğundan emin olun:

- **Mac:** macOS **14.0 (Sonoma)** veya üzeri
- **iPhone:** iOS **17.0** veya üzeri
- **Garmin Saat:** Connect IQ **5.1.0+** destekleyen uyumlu saat (şu an hedeflenen model: **fēnix 8 AMOLED 47 mm**)
- **Garmin Connect:** iPhone’da kurulu, hesabınızla giriş yapılmış ve saatiniz Bluetooth ile bağlı
- **Ağ:** Mac ve iPhone **aynı yerel Wi-Fi ağında** (misafir ağı / istemci izolasyonu kapalı olmalı)

> **Not — Kaynaktan derleyecekseniz ek olarak:** Xcode, Garmin Connect IQ SDK (`monkeyc`), Garmin Connect IQ iOS SDK (`ConnectIQ.xcframework`) ve kendi özel Garmin geliştirici anahtarınız (`.der`) gerekir. Ayrıntı için: [../scripts/setup-garmin-sdk.md](../scripts/setup-garmin-sdk.md).

---

## Adım 1 — Garmin Saate `R53 Doti` Kurulumu

1. Saatinizde **R53 Doti** uygulamasını kurun:
   - **Mağaza sürümü (yayında · `v1.0.8`):** [Garmin Connect IQ Store — R53 Doti](https://apps.garmin.com/apps/5fa8ad06-7915-4eaa-b8bb-59acaabf579c) üzerinden yükleyin.
   - **Kaynaktan derleme:**
     ```bash
     CIQ_SDK_BIN="/path/to/connectiq-sdk/bin" \
     CIQ_DEV_KEY="/path/to/your-private-developer-key.der" \
     ./release-watch.sh
     ```
     Üretilen `Build/ReleaseWatch/R53DOTI.PRG` dosyasını saatin `GARMIN/APPS/` klasörüne kopyalayın.
2. Saatte **R53 Doti** uygulamasını bir kez açın ve ekranda sürüm bilgisini gördüğünüzden emin olun.
3. Ardından normal saat kadranına dönebilirsiniz (arka plan bildirimleri çalışmaya devam eder).

---

## Adım 2 — iPhone’a `R53 Doti` Kurulumu ve İzinler

1. iPhone’a `R53 Doti` uygulamasını kurun:
   - **TestFlight sürümü (yayında · `v1.0.1` Build `34`):** [TestFlight davet bağlantısından](https://testflight.apple.com/join/ZkB2v2Yy) yükleyin.
   - **Kaynaktan derleme:**
     1. `ConnectIQ.xcframework` dosyasını `iOS/Vendor/ConnectIQ.xcframework` konumuna koyun ([setup-garmin-sdk.md](../scripts/setup-garmin-sdk.md)).
     2. `iOS/R53Bridge.xcodeproj` dosyasını Xcode’da açın.
     3. **Signing & Capabilities** sekmesinde kendi Apple Developer **Team** kimliğinizi seçin (gerekirse benzersiz bir Bundle Identifier verin).
     4. iPhone’unuzu seçip **Run (⌘R)** veya **Product → Archive** ile yükleyin.
2. Uygulamayı ilk kez açtığınızda aşağıdaki izinleri onaylayın:

| İzin | Neden Gerekli? |
|---|---|
| **Bluetooth** | Eşleştirilmiş Garmin saatiyle Connect IQ üzerinden yerel iletişim kurmak için. |
| **Yerel Ağ** | Aynı Wi-Fi ağındaki Mac’ten şifreli izin isteği almak ve yanıt göndermek için. |
| **Kamera** | Yalnızca ilk eşleştirme sırasında Mac ekranındaki QR kodunu okumak için. |
| **Bildirimler** | Saat yanıtı gerektiren istek geldiğinde titreşim/ses uyarısı vermek için. |

3. iPhone uygulamasında **`Garmin saatini seç`** düğmesine dokunun.
   - Garmin Connect açılır → **yalnız kendi saatinizi** seçip onaylayın.
   - `R53 Doti` uygulamasına döndüğünüzde ekranda saatinizin adını ve **`Tek onay · Saat hazır`** durumunu görmelisiniz.
4. Ekranda **`Sesli bildirimleri aç`** düğmesi görünüyorsa dokunup izin verin (kısa uyarının iPhone’dan saate yansıtılması için).

---

## Adım 3 — Mac’e `R53 Doti.app` Kurulumu

### Seçenek A — Hazır İmzalı / Notarized Sürüm (`v1.0.1` Build `46` — önerilen)
1. [GitHub Releases](https://github.com/mehmetyazicidev/r53-doti/releases/tag/v1.0.1-build46) sayfasından **yalnız** `R53-Doti-macOS-v1.0.1-build46-notarized.zip` dosyasını indirip açın.
2. `R53 Doti.app` uygulamasını **`/Applications`** klasörüne taşıyın.
3. Uygulamayı açın ve sorulursa **Yerel Ağ** iznini onaylayın.

> **Build 45 ile artık ayrı hook zip’i indirmeniz gerekmez.** Codex ve Antigravity kancaları aynı Developer ID imzasıyla uygulamanın içinde gelir.

### Seçenek B — Kaynaktan Derleme
```bash
# Yerel doğrulama ve eklenti/kanca ikililerini üretme
./release-mac.sh
```
Bu komut `Build/ReleaseMac/` altında şunları üretir:
- `Build/ReleaseMac/R53 Doti.app` — macOS uygulaması (Hardened Runtime etkin)
- `Build/ReleaseMac/Catalog/` — Codex yerel eklenti kataloğu (`r53-local` / `r53-esle`)
- `Build/ReleaseMac/Antigravity/r53-doti-agy-hook` — Antigravity `PreToolUse` kanca ikilisi
- `Build/ReleaseMac/Pin.swift` — Üretilen `R53Doti` ikilisinin sabitlenmiş SHA-256 özeti (`macDigest`)

> **Önemli:** `r53-notice` ve `r53-doti-agy-hook` ikilileri güvenlik gereği **tam olarak aynı derlemenin `R53Doti` SHA-256 özetine (`macDigest`)** bağlıdır. Mac uygulamasını her yeniden derlediğinizde `./release-mac.sh` ile eklenti ve kanca ikililerini de birlikte yenileyin.

---

## Adım 4 — Mac ↔ iPhone İlk Eşleştirme (QR)

1. Mac’te **R53 Doti** uygulamasını açın.
   - Henüz eşleştirme yoksa ekranda **QR kodu** görünür (5 dakika geçerlidir).
   - **Daha önce eski bir sürümle eşleştiyseniz** QR otomatik çıkmaz: Mac’te **`Eşleşmeyi unut` → `iPhone eşleşmesini sil`** seçin; iPhone’da da **`Eşleşmeyi unut` → `Mac eşleşmesini sil`** seçin.
2. iPhone’da **R53 Doti** uygulamasını açın → **`Mac’teki QR kodunu tara`** düğmesine dokunun.
3. Mac ekranındaki QR kodunu okutun.
   - Eşleştirme anahtarı (`TLS 1.2 PSK`) yalnızca her iki cihazın **Anahtar Zincirinde** yerel olarak saklanır; iCloud’a senkronize edilmez.
4. Başarılı bağlantıda Mac ekranında şu üç durumu görmelisiniz:
   - **`iPhone bağlı · Garmin hazır`**
   - **`Saat ve iPhone tek onaya hazır`**
   - **`Eklentiden izin isteği bekleniyor`**

> Eşleştirme bir kez yapılır. Mac veya iPhone yeniden başlatıldığında QR okutmadan otomatik yeniden bağlanır. Sıfırlamak için **Eşleşmeyi unut** düğmesini kullanabilirsiniz.

---

## Adım 5 — Geliştirme Aracını Bağlama (Tek Tık)

**`Build 45` ve sonrasında Terminal komutu gerekmez.**

1. Mac’te **R53 Doti** penceresindeki **`Araç bağlantısı (Tek tık kurulum)`** bölümüne gidin.
2. Kullandığınız araca göre:
   - **`Codex’e bağla`** düğmesine tıklayın → uygulama `~/.local/share/r53-doti/Catalog` kurulumunu, `~/.codex/config.toml` ayarını (yedek alarak) ve eski önbellek temizliğini otomatik yapar. Ardından Codex ilk çalıştırmada sorduğunda **`r53-esle`** eklentisine bir kez güven verin.
   - **`Antigravity’ye bağla`** düğmesine tıklayın → uygulama `~/.local/share/r53-doti/r53-doti-agy-hook` kurulumunu ve `~/.gemini/config/hooks.json` ayarını (diğer kancaları koruyup yedek alarak) otomatik yapar. Etkinleşmesi için **yeni bir Antigravity sohbeti** açın.

> **Güvenlik notu:** Antigravity kancası `BypassSandbox: true`, `IsDaemon: true` veya bilinmeyen anahtar içeren çağrıları **otomatik olarak normal Antigravity incelemesine bırakır**; saate göndermez.

<details>
<summary>İsteğe bağlı: Manuel kurulum (eski Build 44 veya kaynaktan derleme için)</summary>

- `R53-Doti-Hooks-codex.zip` (`Catalog/` klasörü) ve `R53-Doti-Hooks-antigravity.zip` (`Antigravity/r53-doti-agy-hook`) paketlerini `~/.local/share/r53-doti/` altına çıkarın.
- `~/.codex/config.toml`:
  ```toml
  [marketplaces.r53-local]
  source_type = "local"
  source = "/Users/KULLANICI_ADINIZ/.local/share/r53-doti/Catalog"

  [plugins."r53-esle@r53-local"]
  enabled = true
  ```
- `~/.gemini/config/hooks.json`:
  ```json
  {
    "r53-doti": {
      "PreToolUse": [
        {
          "matcher": "run_command",
          "hooks": [
            {
              "type": "command",
              "command": "/Users/KULLANICI_ADINIZ/.local/share/r53-doti/r53-doti-agy-hook",
              "timeout": 30
            }
          ]
        }
      ]
    }
  }
  ```
- Tarayıcıdan indirilen eski `Build 44` ikilileri için gerekirse `chmod +x` ve `xattr -d com.apple.quarantine` çalıştırın.
</details>

---

## Adım 6 — İlk Uçtan Uca Test (Onay ve Ret)

Kurulumu doğrulamak için iki küçük test yapın:

1. **Test 1 — Tek seferlik onay:**
   - Yeni bir Codex veya Antigravity oturumunda izin gerektiren zararsız bir komut çalıştırın (ör. `/usr/bin/sw_vers` veya `git status --short`).
   - **Not (Codex):** `PermissionRequest` kancası yalnız Codex sizden gerçekten izin istediğinde tetiklenir. Komut sandbox içinde veya otomatik incelemeyle izin sormadan doğrudan çalışırsa saate düşmez (bu bir kanca hatası değildir).
   - Saatinize bildirim düşmeli; bildirimde proje adı, kısa istek kodu ve komutun tam hali görünür.
   - Saatte **`Onayla`** seçin.
   - Komut **yalnız bir kez** çalışıp sonucunu sohbette göstermelidir.
2. **Test 2 — Ret:**
   - Başka bir sabit salt okunur komut isteğinde saatte **`Reddet`** seçin.
   - Komut **hiç çalıştırılmadan** *"Kullanıcı bu isteği Garmin üzerinden reddetti."* mesajıyla engellenmelidir.

---

## Günlük Kullanım Kuralları

- **25 saniye kuralı:** İstek saate ulaştıktan sonra **25 saniye** içinde yanıt verilmezse komut otomatik olarak engellenir (*fail-closed*).
- **Tek seferlik izin:** Saatte `Onayla` vermek kalıcı izin kuralı **oluşturmaz**.
- **Desteklenmeyen komutlar:** Listedeki 26 sabit komut dışındaki her şey doğrudan bilgisayarınızdaki normal onay ekranına düşer ([COMMANDS.md](COMMANDS.md)).
- **İki düğme:** Saat bildiriminde **`Reddet`** ve **`Onayla`** yer alır. Uygulama saatte açıkken aynı karar animasyonlu Doti ekranında da verilebilir.
- **Mac kapalıysa:**
  - Antigravity kancası sessizce devreden çıkar ve normal Antigravity onay davranışı korunur.
  - Codex eklentisi istek uygun ise Mac soketi yoksa normal Codex incelemesine bırakır.

---

## Güncelleme

Yeni bir sürüm derlediğinizde üç bileşeni **uyumlu sürümlerle birlikte** güncelleyin:
1. `R53 Doti.app` (Mac)
2. `r53-notice` ve `r53-doti-agy-hook` (aynı `macDigest` ile üretilmiş olmalı)
3. iPhone ve Garmin saat uygulamaları (protokol değişmişse)

---

## Kaldırma ve Sıfırlama

1. Mac’te **R53 Doti** uygulamasında **Eşleşmeyi unut** → uygulamadan çıkın → `/Applications/R53 Doti.app` dosyasını silin.
2. iPhone’da **Eşleşmeyi unut** → uygulamayı silin.
3. Saatte Garmin Express veya Garmin Connect IQ üzerinden **R53 Doti** uygulamasını kaldırın.
4. Codex eklentisini devre dışı bırakın; Antigravity kullanıyorsanız `~/.gemini/config/hooks.json` içindeki `r53-doti-agy-hook` kaydını silin.
5. Varsa `~/.local/share/r53-doti/` klasörünü silin.
