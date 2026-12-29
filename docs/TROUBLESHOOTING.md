# Sorun Giderme (Troubleshooting)

## 1. Mac’te “iPhone bağlı · Garmin hazır” görünmüyor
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
- **Antigravity:** `~/.gemini/config/hooks.json` eklendikten sonra **yeni bir sohbet** açtınız mı? Ayrıca `BypassSandbox: true` veya `IsDaemon: true` içeren çağrılar bilinçli olarak saate gönderilmez.
- **Codex:** Projenizin kendi `.codex/hooks.json` dosyasında eski/çakışan bir kanca varsa kaldırın ve Codex’te `r53-esle` güven onayının verildiğinden emin olun.

## 4. Mac’te `R53 Doti` çalışıyor ama kanca bağlanamıyor (`macDigest` uyuşmazlığı)
- `r53-notice` ve `r53-doti-agy-hook` ikilileri **tam olarak aynı derlemenin** `R53Doti` SHA-256 özetine bağlıdır.
- Mac uygulamasını güncelledikten sonra `./release-mac.sh` ile üretilen yeni kanca ikililerini de kopyalayın.

## 5. “Süre doldu” veya “Saat onayı alınamadı”
- İstek başına **25 saniye** süre vardır. Süre dolarsa güvenlik gereği komut otomatik engellenir (*fail-closed*).
- Aynı anda yalnız tek bir aktif onay kartı işlenir. Önceki kart iptal edildikten sonra yeni istek geldiğinde en güncel kart geçerli olur; eski kartın geç yanıtı yok sayılır.

## 6. iPhone’da QR tarayıcı açılmıyor
- **iOS Ayarlar → R53 Doti → Kamera** iznini açın.
- Mac ekranındaki QR kodu parlama yapmadan tam çerçeve içine alın.
