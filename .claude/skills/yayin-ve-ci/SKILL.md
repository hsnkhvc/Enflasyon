---
name: yayin-ve-ci
description: Kişisel Enflasyon deposunda değişiklikleri main'e alma, CI/GitHub Actions çalıştırma ve uygulamayı TestFlight'a gönderme kuralları. Bir dalı main'e birleştirmeden, PR birleştirmeden, bir iş akışını (CI, TestFlight, simülatör) başlatmadan veya "derle", "TestFlight'a gönder", "yayınla" denildiğinde önce bunu oku.
---

# Yayın ve CI kuralları

Depo özeldir: GitHub Actions'ta macOS dakikası **10 kat** sayılır ve aylık kota çabuk dolar. Birden fazla oturum aynı anda `main`'e değişiklik gönderebilir.

## 1. Değişiklikleri main'e alma (başkasının eklemesini ezme)

1. `git fetch origin main` ve güncel `main`'i dala birleştir (`git merge origin/main`). Rebase ya da force-push ile `main`'i yeniden yazma.
2. Çakışmaları **iki tarafın eklemelerini de koruyarak** çöz. Başkasının kodunu silme veya kendi sürümünle değiştirme.
3. Kontrol: `git diff origin/main HEAD | grep '^-' | grep -v '^---'`. Burada yalnızca bilerek değiştirdiğin satırlar görünmeli.
4. `main`'deki yeni kodun, değiştirdiğin fonksiyonları veya tipleri kullanıp kullanmadığını `grep` ile kontrol et. Ayrı bir macOS derlemesi olmadığı için uyumsuzluğu önce okuyarak yakala.
5. PR'ı **merge commit** ile birleştir (squash değil): `gh api -X PUT repos/hsnkhvc/Enflasyon/pulls/<n>/merge -f merge_method=merge -f sha=<head-sha>`.

## 2. CI (tasarruf)

- `ci.yml` yalnızca Linux'ta `swift test` çalıştırır: `main`'e push'ta ve PR'larda, belge değişikliklerinde çalışmaz, aynı dalda yeni commit gelince eskisini iptal eder. **Ayrı bir iOS/macOS derleme işi ekleme.**
- Derlendiğini görmek için macOS işi başlatma. TestFlight iş akışı uygulamayı zaten derler. Yalnızca derlemeyi denemek gerekirse TestFlight'ı `dry_run` ile çalıştır:
  `gh api -X POST repos/hsnkhvc/Enflasyon/actions/workflows/testflight.yml/dispatches -f ref=<dal> -f "inputs[dry_run]=true"`
- `simulator.yml` yalnızca kullanıcı isterse çalıştırılır.
- Aynı değişiklik için iş akışını tekrar tekrar başlatma. Başarısız olursa önce nedenini oku: `gh api repos/hsnkhvc/Enflasyon/check-runs/<job-id>/annotations`. "recent account payments have failed / spending limit" hatası koddan değil hesaptandır. Yeniden deneme; kullanıcıya GitHub > Settings > Billing and plans'ı düzeltmesini söyle.

## 3. TestFlight (kullanıcının kalıcı isteği)

- Bir iş bitip `main`'e alındıktan sonra uygulamayı **doğrudan TestFlight'a gönder**. Ayrıca onay sorma:
  `gh api -X POST repos/hsnkhvc/Enflasyon/actions/workflows/testflight.yml/dispatches -f ref=main`
- **Toplu gönder:** her küçük commit'te değil, işin sonunda bir kez. Önce `main`'deki Linux testlerinin geçtiğini gör.
- Çalıştırmayı sonuna kadar takip et (`actions/workflows/testflight.yml/runs?per_page=1`). Sonucu (başarılı ya da başarısız, nedeniyle) kullanıcıya bildir.
