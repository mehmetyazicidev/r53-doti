# Gizlilik Politikası — R53 Doti

*Son güncelleme: 29 Aralık 2026*  
*Yayın adresi (planlanan): https://mehmetyazici.com/r53-doti/privacy/*

## 1. Veri Toplama ve Paylaşım

**R53 Doti hiçbir kişisel veri toplamaz, saklamaz veya üçüncü taraflara göndermez.**

- Harici sunucu, analitik, reklam veya takip (tracking) SDK’sı içermez.
- Kullanıcı hesabı, kayıt veya bulut senkronizasyonu yoktur.

## 2. Kullanılan Cihaz İzinleri

- **Kamera (iOS):** Yalnızca Mac ekranındaki yerel eşleştirme QR kodunu okumak için kullanılır. Görüntü kaydedilmez veya paylaşılmaz.
- **Yerel Ağ / Bonjour (macOS & iOS):** Aynı yerel ağda eşleştirilmiş Mac ve iPhone arasında şifreli (`TLS 1.2 PSK`) iletişim kurmak için kullanılır. Hücresel ağ üzerinden veri gönderilmez.
- **Bluetooth (iOS):** Seçtiğiniz Garmin saatiyle Garmin Connect IQ üzerinden yerel bildirim ve onay/ret yanıtı alışverişi için kullanılır.
- **Bildirimler (iOS & Garmin):** İzin isteği geldiğinde kullanıcıyı uyarmak için yerel bildirim üretir.
- **Anahtar Zinciri (macOS & iOS):** Eşleştirme anahtarı yalnızca cihazda yerel olarak (`kSecAttrSynchronizable = false`) saklanır.

## 3. Üçüncü Taraf Bileşenler

- **Garmin Connect IQ Mobile SDK:** iPhone ile eşleştirilmiş Garmin saati arasındaki yerel Bluetooth iletişimini sağlar. Garmin’in kendi gizlilik politikası Garmin Connect uygulaması için geçerlidir.

## 4. İletişim

Destek ve gizlilik soruları için:  
https://mehmetyazici.com/r53-doti/
