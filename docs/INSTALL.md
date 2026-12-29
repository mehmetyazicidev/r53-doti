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

### Seçenek A — Hazır İmzalı / Notarized Sürüm (`v1.0.1` Build `44`)
1. [GitHub Releases](https://github.com/mehmetyazicidev/r53-doti/releases/tag/v1.0.1) sayfasından `R53-Doti-macOS-v1.0.1-build44-notarized.zip` dosyasını indirip açın.
2. `R53 Doti.app` uygulamasını **`/Applications`** klasörüne taşıyın.
3. Uygulamayı açın ve sorulursa **Yerel Ağ** iznini onaylayın.

> **Bilinen küçük metin notu (`Build 44`):** iPhone bağlantısı henüz kurulmamışken Mac penceresinde eski bir sabit metin (`Proje bildirimleri için iPhone 30 ve saat 1.0.5 gerekli`) görünebilir. Saat `v1.0.8` ve iPhone `v1.0.1 (34)` doğrudur; QR eşleştirmesi tamamlanınca bu satır **`Saat ve iPhone tek onaya hazır`** olarak güncellenir.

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

## Adım 5 — Geliştirme Aracını Bağlama

Kullandığınız araca göre **Codex**, **Antigravity** veya her ikisini birden bağlayabilirsiniz.

> **Önemli (`Build 44` Release zip’leri hakkında):**
> - **GitHub Releases’ten indiriyorsanız** aynı sürümün `R53-Doti-Hooks-v1.0.1-build44-codex.zip` ve `R53-Doti-Hooks-v1.0.1-build44-antigravity.zip` dosyalarını indirin.
> - **Klasör oluşturun:** Sıfır kurulumda `~/.local/share/r53-doti/` klasörü yoktur; önce oluşturun:
>   ```bash
>   mkdir -p ~/.local/share/r53-doti/Catalog
>   ```
> - **Safari uyarısı:** Safari zip dosyalarını otomatik açtığında `Build 44` Codex zip’indeki gizli `.agents/plugins/marketplace.json` dosyası kaybolabilir. Zip’i `curl`/Terminal ile `unzip` kullanarak açmanız önerilir:
>   ```bash
>   unzip -o ~/Downloads/R53-Doti-Hooks-v1.0.1-build44-antigravity.zip -d ~/.local/share/r53-doti
>   unzip -o ~/Downloads/R53-Doti-Hooks-v1.0.1-build44-codex.zip -d ~/.local/share/r53-doti/Catalog
>   ```
> - **Karantina ve çalıştırma izni:** Tarayıcıdan indirilen `Build 44` kanca ikilileri `adhoc` imzalıdır ve `com.apple.quarantine` etiketi taşıyabilir. Çalıştırma izni verip karantinayı kaldırın:
>   ```bash
>   chmod +x ~/.local/share/r53-doti/r53-doti-agy-hook ~/.local/share/r53-doti/Catalog/plugins/r53-esle/hooks/r53-notice
>   xattr -d com.apple.quarantine ~/.local/share/r53-doti/r53-doti-agy-hook ~/.local/share/r53-doti/Catalog/plugins/r53-esle/hooks/r53-notice
>   ```

### A. Codex Eklentisi (`PermissionRequest`)
1. `Catalog` klasörünün `~/.local/share/r53-doti/Catalog` altında olduğunu (içinde `.agents/plugins/marketplace.json` ve `plugins/r53-esle/` bulunduğunu) doğrulayın.
2. `~/.codex/config.toml` dosyanıza şu blokları ekleyin (veya mevcut `r53-local` satırını güncelleyin):
   ```toml
   [marketplaces.r53-local]
   source_type = "local"
   source = "/Users/KULLANICI_ADINIZ/.local/share/r53-doti/Catalog"

   [plugins."r53-esle@r53-local"]
   enabled = true
   ```
3. Codex ilk kullanımda kanca güvenini sorduğunda **`r53-esle` eklentisine güven verin**.
4. **Aynı sürüm önbellek notu:** Daha önce aynı `plugin.json` sürümü (`1.0.0-beta.9`) yüklendiyse `~/.codex/plugins/cache/r53-local/r53-esle/1.0.0-beta.9/` eski ikiliyi tutabilir; güncellemeden sonra bu klasörü silip yeniden yükletin.
5. **Çakışma kontrolü:** Projenizin kendi `.codex/hooks.json` dosyasında aynı kanca tanımlıysa eski kopyayı kaldırın; aksi halde çakışma uyarısı alabilirsiniz.

### B. Antigravity `PreToolUse` Kancası
1. `~/.local/share/r53-doti/r53-doti-agy-hook` dosyasının çalıştırılabilir olduğunu ve karantinasının kaldırıldığını doğrulayın.
2. `~/.gemini/config/hooks.json` dosyanıza aşağıdaki `r53-doti` grubunu ekleyin (dosyada başka kancalarınız varsa mevcut nesneye yeni anahtar olarak ekleyin):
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
3. Kancanın etkinleşmesi için **yeni bir Antigravity sohbeti** açın.

> **Güvenlik notu:** Antigravity kancası `BypassSandbox: true`, `IsDaemon: true` veya bilinmeyen anahtar içeren çağrıları **otomatik olarak normal Antigravity incelemesine bırakır**; saate göndermez.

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
