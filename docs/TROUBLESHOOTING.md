# Sorun Giderme (Troubleshooting)

## 1. Mac’te QR çıkmıyor veya “iPhone bağlı · Garmin hazır” görünmüyor
- **QR çıkmıyorsa:** Mac veya iPhone Anahtar Zinciri’nde eski bir eşleşme kayıtlıdır. Her iki uygulamada **`Eşleşmeyi unut`** seçip eski kaydı silin. Mac’teki QR 5 dakika sonra zaman aşımına uğrar.
- Mac’te (`Build 44`) bağlantı öncesi görünen `iPhone 30 ve saat 1.0.5 gerekli` yazısı eski sabit metindir; saat `v1.0.8` ve iPhone `v1.0.1 (34)` ile uyumludur.
- Mac ve iPhone’un **aynı Wi-Fi ağında** olduğundan emin olun (misafir ağı veya AP izolasyonu engeller).
- **macOS Sistem Ayarları → Gizlilik ve Güvenlik → Yerel Ağ** altında `R53 Doti` izninin açık olduğunu kontrol edin.
- **iOS Ayarlar → R53 Doti** altında **Yerel Ağ** ve **Bluetooth** izinlerinin açık olduğunu kontrol edin.
- iPhone’da **Garmin Connect** uygulamasını açıp saatin bağlı göründüğünü doğrulayın.
- Sorun sürerse her iki uygulamada **Eşleşmeyi unut** yapıp QR eşleştirmesini yeniden gerçekleştirin.

## 2. Bildirim saate geliyor ama ses veya titreşim yok
- iPhone’daki `R53 Doti` uygulamasında **Bildirimler** izninin (sesli) açık olduğundan emin olun.
- Garmin Connect’te **Ayarlar → Bildirimler → Uygulama Bildirimleri → R53 Doti** açık olmalıdır.
- Saatinizde **Rahatsız Etmeyin (DND)** veya **Uyku Modu** kapalı olmalıdır.

## 3. İstek geldiğinde saate hiç düşmüyor (normal incelemede kalıyor)
- Komutun [COMMANDS.md](COMMANDS.md) listesindeki **26 tam metin komuttan** biri olduğundan emin olun. En ufak ekstra boşluk, parametre veya yorumlayıcı komutu kapsam dışına çıkarır.
- **Antigravity:** `~/.gemini/config/hooks.json` içinde üst anahtarın grup adı (`"r53-doti"`) olduğundan emin olun ve düzenlemeden sonra **yeni bir sohbet** açın. Ayrıca `BypassSandbox: true` veya `IsDaemon: true` içeren çağrılar bilinçli olarak saate gönderilmez.
- **Codex:** `PermissionRequest` kancası yalnız Codex gerçekten izin sorduğunda tetiklenir; komut sandbox/otomatik incelemeyle doğrudan çalışırsa saate düşmez. Projenizin `.codex/hooks.json` dosyasında eski/çakışan kanca varsa kaldırın ve Codex’te `r53-esle` güven onayının verildiğinden emin olun.

## 4. Mac’te `R53 Doti` çalışıyor ama kanca bağlanamıyor (`macDigest` veya karantina)
- `r53-notice` ve `r53-doti-agy-hook` ikilileri **tam olarak aynı derlemenin** `R53Doti` SHA-256 özetine bağlıdır.
- Tarayıcıdan indirilen `Build 44` kanca ikililerinde `com.apple.quarantine` etiketi varsa Gatekeeper engellemesin diye:
  ```bash
  xattr -d com.apple.quarantine ~/.local/share/r53-doti/r53-doti-agy-hook ~/.local/share/r53-doti/Catalog/plugins/r53-esle/hooks/r53-notice
  ```
- Aynı `plugin.json` sürümü (`1.0.0-beta.9`) ile güncelleme yaptıysanız `~/.codex/plugins/cache/r53-local/r53-esle/1.0.0-beta.9/` önbelleğini temizleyip Codex’i yeniden açın.
- Mac uygulamasını kaynaktan güncelledikten sonra `./release-mac.sh` ile üretilen yeni kanca ikililerini de kopyalayın.

## 5. “Süre doldu” veya “Saat onayı alınamadı”
- İstek başına **25 saniye** süre vardır. Süre dolarsa güvenlik gereği komut otomatik engellenir (*fail-closed*).
- Aynı anda yalnız tek bir aktif onay kartı işlenir. Önceki kart iptal edildikten sonra yeni istek geldiğinde en güncel kart geçerli olur; eski kartın geç yanıtı yok sayılır.

## 6. iPhone’da QR tarayıcı açılmıyor
- **iOS Ayarlar → R53 Doti → Kamera** iznini açın.
- Mac ekranındaki QR kodu parlama yapmadan tam çerçeve içine alın.
