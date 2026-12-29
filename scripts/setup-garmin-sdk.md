# Garmin Connect IQ SDK Kurulumu

Garmin Connect IQ SDK ve `ConnectIQ.xcframework` dosyaları Garmin lisans koşulları nedeniyle bu depoda **yer almaz**.

## iOS (`ConnectIQ.xcframework`)
1. Resmi Garmin geliştirici portalından Connect IQ Mobile SDK for iOS paketini indirin:
   https://developer.garmin.com/connect-iq/sdk/
2. `ConnectIQ.xcframework` klasörünü aşağıdaki konuma yerleştirin veya sembolik bağlantı oluşturun:
   ```text
   iOS/Vendor/ConnectIQ.xcframework
   ```

## Saat (`monkeyc`)
1. Garmin SDK Manager ile Connect IQ SDK ve `fenix847mm` cihaz profilini kurun.
2. Kendi özel geliştirici imzalama anahtarınızı (`.der`) depo **dışında** saklayın.
3. Derleme için `CIQ_SDK_BIN` ve `CIQ_DEV_KEY` ortam değişkenlerini kullanarak `./release-watch.sh` çalıştırın.
