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
   - **Mağaza sürümü (yayınlandığında):** Connect IQ Store’dan `R53 Doti` aratıp yükleyin.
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
   - **TestFlight / App Store sürümü:** Davet bağlantısından veya App Store’dan yükleyin.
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

3. iPhone uygulamasında **Garmin saat seç** düğmesine dokunun.
   - Garmin Connect açılır → **yalnız kendi saatinizi** seçip onaylayın.
   - `R53 Doti` uygulamasına döndüğünüzde ekranda saatinizin adını ve **`Saat hazır`** durumunu görmelisiniz.

---

## Adım 3 — Mac’e `R53 Doti.app` Kurulumu

### Seçenek A — Hazır İmzalı / Notarized Sürüm
1. `R53-Doti-macOS.zip` dosyasını indirip açın.
2. `R53 Doti.app` uygulamasını **`/Applications`** klasörüne taşıyın.
3. Uygulamayı açın ve sorulursa **Yerel Ağ** iznini onaylayın.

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
   - Henüz eşleştirme yoksa ekranda bir **QR kodu** gösterilir.
2. iPhone’da **R53 Doti** uygulamasını açın → **Mac ile eşleştir (QR)** düğmesine dokunun.
3. Mac ekranındaki QR kodunu okutun.
   - Eşleştirme anahtarı (`TLS 1.2 PSK`) yalnızca her iki cihazın **Anahtar Zincirinde** yerel olarak saklanır; iCloud’a senkronize edilmez.
4. Başarılı bağlantıda Mac ekranında şu üç durumu görmelisiniz:
   - **`iPhone bağlı · Garmin hazır`**
   - **`Saat ve iPhone tek onaya hazır`**
   - **`Eklentiden izin isteği bekleniyor`**

> Eşleştirme bir kez yapılır. Mac veya iPhone yeniden başlatıldığında QR okutmadan otomatik yeniden bağlanır. Sıfırlamak için **Eşleşmeyi unut** düğmesini kullanabilirsiniz.

---

## Adım 5 — Geliştirme Aracını Bağlama

Kullandığınız araca göre **Codex**, **Antigravity** veya her ikisini birden bağlayabilirsiniz.

### A. Codex Eklentisi (`PermissionRequest`)
1. `Build/ReleaseMac/Catalog` klasörünü kalıcı bir konuma koyun (ör. `~/.local/share/r53-doti/Catalog`).
2. Codex yerel eklenti kataloğuna bu yolu `r53-local` adıyla ekleyin ve `r53-esle@r53-local` eklentisini etkinleştirin.
3. Codex ilk kullanımda kanca güvenini sorduğunda **`r53-esle` eklentisine güven verin**.
4. **Çakışma kontrolü:** Projenizin kendi `.codex/hooks.json` dosyasında aynı kanca tanımlıysa eski kopyayı kaldırın; aksi halde çakışma uyarısı alabilirsiniz.

### B. Antigravity `PreToolUse` Kancası
1. `Build/ReleaseMac/Antigravity/r53-doti-agy-hook` dosyasını kalıcı bir konuma kopyalayın (ör. `~/.local/share/r53-doti/r53-doti-agy-hook`) ve çalıştırılabilir olduğunu doğrulayın:
   ```bash
   chmod +x ~/.local/share/r53-doti/r53-doti-agy-hook
   ```
2. `~/.gemini/config/hooks.json` dosyanıza aşağıdaki `PreToolUse` tanımını ekleyin (dosyada başka kancalarınız varsa mevcut listeye ekleyin):
   ```json
   {
     "hooks": {
       "PreToolUse": [
         {
           "matcher": "run_command",
           "hooks": [
             {
               "type": "command",
               "command": "/Users/KULLANICI_ADINIZ/.local/share/r53-doti/r53-doti-agy-hook",
               "timeout": 35
             }
           ]
         }
       ]
     }
   }
   ```
3. Kancanın etkinleşmesi için **yeni bir Antigravity sohbeti** açın.

> **Güvenlik notu:** Antigravity kancası `BypassSandbox: true`, `IsDaemon: true` veya bilinmeyen anahtar içeren çağrıları **otomatik olarak normal Antigravity incelemesine bırakır**; saate göndermez.

---

## Adım 6 — İlk Uçtan Uca Test (Onay ve Ret)

Kurulumu doğrulamak için iki küçük test yapın:

1. **Test 1 — Tek seferlik onay:**
   - Yeni bir Codex veya Antigravity oturumunda izin gerektiren zararsız bir komut çalıştırın (ör. `/usr/bin/sw_vers` veya `git status --short`).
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
