# Çalışma kuralları

Bu depoda çalışan her oturum için geçerlidir. Ayrıntılar: `README.md`.

## Değişiklikleri main'e alma

- Birden fazla oturum aynı anda `main`'e değişiklik gönderebilir. Birleştirmeden önce güncel `main`'i dala birleştir; çakışmaları iki tarafın eklemelerini de koruyarak çöz. Başkasının eklediği kodu ezme veya silme.
- Birleştirmeden sonra `git diff origin/main HEAD` ile dalın `main`'den çıkardığı satırları kontrol et: yalnızca bilerek değiştirdiklerin olmalı.
- `main`'deki yeni kodun, değiştirdiğin fonksiyonları kullanıp kullanmadığını kontrol et (derleme ayrıca yapılmadığı için).

## GitHub Actions tasarrufu

Depo özel; macOS dakikası 10 kat sayılır ve aylık kota hızlı dolar.

- **CI (`ci.yml`)** yalnızca Linux'ta çekirdek testlerini (`swift test`) çalıştırır: `main`'e push'ta ve PR'larda, yalnızca belge değişikliklerinde değil. Ayrı bir iOS/macOS derleme işi yoktur; ekleme.
- **Derleme denetimi için macOS işi başlatma.** Uygulamanın derlendiğini TestFlight iş akışı zaten gösterir. Yüklemeden yalnızca derlemeyi denemek gerekirse TestFlight'ı `dry_run: true` ile çalıştır.
- **Simülatör testi (`simulator.yml`)** yalnızca kullanıcı isterse.
- Aynı değişiklik için iş akışını tekrar tekrar başlatma; bir çalıştırma başarısızsa önce nedenini oku. "Billing/spending limit" hatası koddan değil hesaptandır: yeniden deneme, kullanıcıya bildir.

## TestFlight

- Kullanıcının isteği: değişiklikler `main`'e alındıktan sonra uygulamayı **doğrudan TestFlight'a gönder**:
  `gh api -X POST repos/hsnkhvc/Enflasyon/actions/workflows/testflight.yml/dispatches -f ref=main`
- **Toplu gönder:** her küçük commit'te değil, bir iş bitip `main`'e alındığında bir kez. Önce Linux testlerinin geçtiğini gör.
- Sonucu takip et ve kullanıcıya bildir (başarılı/başarısız, nedeni).
