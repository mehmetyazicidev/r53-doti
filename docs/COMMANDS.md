# İzin Verilen Komutlar ve Kapsam Politikası

R53 Doti **yalnızca aşağıda tam metni verilen 26 sabit salt okunur komutu** Garmin saatinize yönlendirir.  
Bu liste `iOS/Sources/Protocol.swift` ve `Watch/source/Projects.mc` dosyalarında birebir aynıdır.

---

## 26 Sabit Salt Okunur Komut

### 1. Çekirdek Komutlar (4)
| Komut | Açıklama |
|---|---|
| `/bin/pwd` | Çalışma klasörünün yolunu gösterir |
| `/bin/ls` | Klasör içeriğini listeler |
| `/usr/bin/uname -m` | İşlemci mimarisini gösterir |
| `/usr/bin/sw_vers` | macOS sürüm bilgisini gösterir |

### 2. Günlük & macOS Sistem (7)
| Komut | Açıklama |
|---|---|
| `/bin/ls -la` | Gizli dosyalar dahil klasör içeriğini listeler |
| `/usr/bin/whoami` | Aktif kullanıcı adını gösterir |
| `/usr/bin/id` | Kullanıcı ve grup kimliklerini gösterir |
| `/bin/hostname` | Bilgisayarın ağ adını gösterir |
| `/bin/date` | Güncel tarih ve saati gösterir |
| `/usr/bin/uptime` | Çalışma süresi ve sistem yükünü gösterir |
| `/bin/df -h` | Disk kullanımını okunaklı biçimde gösterir |

### 3. Geliştirici & Git (6)
| Komut | Açıklama |
|---|---|
| `/usr/bin/git status` | Depo durumunu kontrol eder |
| `git status` | Depo durumunu kontrol eder |
| `git status --short` | Depo durumunu kısa biçimde listeler |
| `git diff --stat` | Değişen dosyaların özetini gösterir |
| `git log -n 5 --oneline` | Son 5 commit özetini gösterir |
| `git branch --show-current` | Aktif git dalını gösterir |

### 4. Araç Zinciri & Çalışma Zamanı Sürümleri (8)
| Komut | Açıklama |
|---|---|
| `/usr/bin/xcode-select -p` | Aktif Xcode yolunu gösterir |
| `xcodebuild -version` | Xcode sürümünü gösterir |
| `swift --version` | Swift sürümünü gösterir |
| `node -v` | Node.js sürümünü gösterir |
| `npm -v` | npm sürümünü gösterir |
| `python3 --version` | Python 3 sürümünü gösterir |
| `brew --version` | Homebrew sürümünü gösterir |
| `flutter --version` | Flutter sürümünü gösterir |

### 5. Ekran & Tasarım (1)
| Komut | Açıklama |
|---|---|
| `system_profiler SPDisplaysDataType` | Ekran ve GPU özelliklerini listeler |

---

## Saate **ASLA** Gönderilmeyen İstekler

Aşağıdaki istekler hiçbir koşulda saate düşmez ve bilgisayarınızdaki normal onay ekranında kalır:

- Ek parametre eklenmiş komutlar (ör. `/bin/ls -a`, `git log -n 20`)
- Zincirlenmiş veya çok satırlı komutlar (ör. `/bin/pwd && /bin/ls`, `/bin/ls\n...`)
- Yorumlayıcı veya betik çalıştırmaları (`python3 -c ...`, `bash -c ...`, `node -e ...`)
- Dosya düzenleme, silme, taşıma, ağ veya MCP araç çağrıları
- Antigravity’de `BypassSandbox: true`, `IsDaemon: true` veya bilinmeyen anahtar içeren çağrılar
- Codex’te `permission_mode` değeri `default` dışındaki modlar
- İzin süresi **25 saniyeyi** aşmış veya başka bir aktif kart varken gelen çakışan istekler
