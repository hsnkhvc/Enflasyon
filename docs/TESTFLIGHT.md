# TestFlight'a yükleme rehberi

Bu dosyadaki metinler App Store Connect'e kopyala-yapıştır yapmak için hazırlandı.

## 0. Ön koşullar

- [ ] **Apple Developer Program** üyeliği (yıllık 99 $). Onay birkaç saat ile 2 gün sürebilir.
- [ ] Swift Playgrounds'ta aynı Apple Kimliği ile oturum aç (Ayarlar > Hesaplar).
- [ ] **Ödeme yapılan uygulamalar sözleşmesi** (App Store Connect > İş): yalnızca TestFlight'ta abonelik satın almayı denemek için gerekli. Banka ve vergi bilgisi ister.

## 1. Uygulama bilgileri

| Alan | Değer |
| --- | --- |
| Uygulama adı | Kişisel Enflasyon |
| Alt başlık | Senin sepetin, senin enflasyonun |
| Bundle ID | `com.hsnkhvc.kisiselenflasyon` |
| SKU | `kisisel-enflasyon-ios` |
| Ana dil | Türkçe |
| Kategori | Finans (ikincil: Alışveriş) |
| Sürüm | 1.0 (yapı 1) |
| Platform | iOS (iPhone ve iPad) |
| Minimum iOS | 17.0 |

Ad doluysa yedekler: **Sepet Enflasyonu**, **Benim Enflasyonum**, **Fiş Enflasyonu**. Adı değiştirirsen `KisiselEnflasyon.swiftpm/Package.swift` içindeki `name` alanını da değiştir.

## 2. App Store Connect'te uygulama kaydı

1. appstoreconnect.apple.com > **Uygulamalar** > **+** > **Yeni Uygulama**
2. Platform: iOS · Ad: yukarıdaki · Ana dil: Türkçe · Bundle ID: `com.hsnkhvc.kisiselenflasyon` · SKU: yukarıdaki · Kullanıcı erişimi: Tam erişim
3. Bundle ID listede yoksa: developer.apple.com > Certificates, Identifiers & Profiles > Identifiers > **+** > App IDs > App > Explicit, `com.hsnkhvc.kisiselenflasyon`. Ek bir yetenek (capability) gerekmez; In-App Purchase varsayılan olarak açıktır.

## 3. Swift Playgrounds'tan yükleme (iPad)

1. `KisiselEnflasyon.swiftpm` projesini aç.
2. Kenar çubuğunda **Uygulama Ayarları** bölümünden:
   - **Takım**: Developer hesabın
   - **Bundle Identifier**: `com.hsnkhvc.kisiselenflasyon` (App Store Connect'tekiyle birebir aynı olmalı)
   - **Simge**: Uygulama simgesini buradan ekle. TestFlight için yer tutucu simge yeterli olabilir; mağaza yayını için gerçek bir simge gerekir.
   - **Sürüm** 1.0, **Yapı** 1
3. Uygulama Ayarları > **App Store Connect** > **Yükle**
4. Yükleme bitince App Store Connect > uygulama > **TestFlight** sekmesinde yapı 5–30 dakika içinde "İşleniyor" olarak görünür.

**Her yeni yüklemede yapı numarasını 1 artır** (2, 3...). Aynı numara ikinci kez kabul edilmez.

## 4. Şifreleme sorusu (Export Compliance)

Uygulamanın Info.plist dosyasında `ITSAppUsesNonExemptEncryption = NO` tanımlı (`KisiselEnflasyon.swiftpm/AdditionalInfo.plist`); bu yüzden App Store Connect normalde bu soruyu sormaz. Yine de sorarsa cevap:

- "Uygulamanız şifreleme algoritmaları kullanıyor mu?" → **Yalnızca Apple işletim sisteminde bulunan standart şifreleme / muaf şifreleme** (uygulama yalnızca HTTPS kullanır, kendi şifrelemesi yoktur).



## 5. TestFlight test bilgileri

**Beta uygulama açıklaması**

> Kişisel Enflasyon, market fişlerini okuyarak kendi alışveriş sepetinin enflasyonunu hesaplar ve resmi TÜFE ile karşılaştırır. Fişler telefonda okunur; veriler sunucuya gönderilmez.

**Neyi test etmeli (What to Test)**

> Bu ilk test sürümünde lütfen şunları dene:
> 1. Kendi market fişlerini tara (BİM, A101, ŞOK, Migros, CarrefourSA). Ürün adları, adetler ve fiyatlar doğru okundu mu?
> 2. Onay ekranında yanlış okunan satırları düzelt. Aynı marketten ikinci fişi taradığında ürünler otomatik tanındı mı?
> 3. Pazar/fırın alışverişlerini "Elle ekle" ile gir.
> 4. Henüz iki aylık fişin yoksa Ayarlar > Örnek veri yükle ile ana ekranı ve grafikleri incele, sonra Ayarlar > Tüm verileri sil ile temizle.
> 5. Paylaşım kartını oluştur.
> Okunamayan bir fiş olursa ekran görüntüsünü TestFlight'tan (ekran görüntüsü al > Beta Geri Bildirim Paylaş) gönderebilirsin.

**Geri bildirim e-postası:** kendi e-posta adresin

**Gizlilik politikası URL'si** (dış test için zorunlu):
`https://hsnkhvc.github.io/Enflasyon/gizlilik.html` (GitHub Pages `/docs` klasöründen açıldıktan sonra)

**Beta App Review bilgileri** (dış test için):
- İletişim: ad, soyad, telefon, e-posta
- Oturum açma gerekli mi: **Hayır**
- İnceleme notu:
  > Hesap veya oturum açma gerekmez. Kamerasız denemek için Ayarlar > Örnek veri yükle. Fiş taraması Apple Vision ile cihaz üzerinde yapılır.

## 6. Uygulama gizliliği (App Privacy)

App Store Connect > uygulama > **Uygulama Gizliliği** > Veri toplama: **Hayır, bu uygulamadan veri toplamıyoruz.**
(Fişler cihazdan çıkmaz; TÜFE dosyası indirilirken kullanıcı verisi gönderilmez; analitik veya reklam aracı yoktur.)

## 7. Test kullanıcıları

- **Dahili test** (en fazla 100 kişi, App Store Connect ekip üyeleri): Apple incelemesi gerekmez, yapı işlenince hemen kullanılabilir. TestFlight > Dahili Test > **+** grup > yapıyı ekle.
- **Harici test** (en fazla 10.000 kişi, e-posta veya **herkese açık bağlantı**): İlk yapı Beta App Review'dan geçer (genelde 1 gün). TestFlight > Harici Test > **+** grup > yapı ekle > "İncelemeye gönder". Onaydan sonra **Herkese açık bağlantıyı etkinleştir**. Bu bağlantı bekleme listesindeki kişilere gönderilebilir (analizdeki Kapı 1 ve 2).

## 8. Abonelikleri TestFlight'ta denemek (isteğe bağlı)

1. App Store Connect > uygulama > **Abonelikler** > abonelik grubu: "Premium"
2. Ürünler:
   - `com.hsnkhvc.kisiselenflasyon.premium.aylik`: 1 ay, 59,99 TL
   - `com.hsnkhvc.kisiselenflasyon.premium.yillik2`: 1 yıl, 399,99 TL, tanıtım teklifi: 1 hafta ücretsiz deneme
3. Her birine Türkçe görünen ad ("Premium Aylık" / "Premium Yıllık") ve açıklama ekle.
4. Ödeme yapılan uygulamalar sözleşmesi imzalı olmalı.

TestFlight'taki satın almalar sanal ortamda yapılır ve ücret alınmaz; yenilemeler hızlandırılmıştır. Ürünler tanımlanmadan Premium ekranları TestFlight'ta açılmaz: "Geliştirici: Premium'u aç" anahtarı yalnızca DEBUG derlemede görünür.

## Sık görülen sorunlar

| Sorun | Çözüm |
| --- | --- |
| "No suitable application records were found" | Önce 2. adımdaki uygulama kaydını oluştur; Bundle ID'ler birebir aynı olmalı. |
| "The bundle version must be higher" | Uygulama Ayarları'nda yapı numarasını artır. |
| "Missing app icon" | Uygulama Ayarları > Simge'den 1024×1024 bir görsel ekle. |
| Yapı TestFlight'ta görünmüyor | 30 dakika bekle; Apple'dan gelen "ITMS-" e-postalarını kontrol et. |
| Playgrounds'ta "Yükle" pasif | Takım seçili değil veya Developer Program üyeliği henüz aktif değil. |

## 9. GitHub Actions ile otomatik yükleme

`.github/workflows/testflight.yml` uygulamayı macOS'ta derler, App Store Connect API anahtarıyla imzalar ve TestFlight'a yükler. iPad veya Mac gerekmez. **İlk yüklemeyi** ve 2. adımdaki uygulama kaydını yine de bir kez yapmış olman gerekir.

### Bir kerelik kurulum

1. **API anahtarı oluştur:** App Store Connect > Kullanıcılar ve Erişim > **Integrations** > App Store Connect API > Team Keys > **+**
   - Ad: `GitHub Actions` · Erişim: **Admin**. Bulut imzalama sertifikası ve profil oluşturabilmek için Admin rolü gerekir.
   - **.p8 dosyasını indir.** Yalnızca bir kez indirilebilir.
   - Sayfadaki **Key ID** ve **Issuer ID** değerlerini not al.
2. **Takım kimliği:** developer.apple.com > Account > Membership details > **Team ID** (10 karakter).
3. **GitHub gizli anahtarları:** Depo > Settings > Secrets and variables > Actions > **New repository secret**

   | Ad | Değer |
   | --- | --- |
   | `ASC_KEY_ID` | Key ID |
   | `ASC_ISSUER_ID` | Issuer ID |
   | `ASC_KEY_P8` | .p8 dosyasının tüm içeriği (`-----BEGIN PRIVATE KEY-----` dahil) |
   | `APPLE_TEAM_ID` | Team ID |

### Yükleme başlatma

- **Elle:** Actions > **TestFlight** > Run workflow (dal: `main`). "Deneme" kutusu işaretliyse yalnızca imzasız arşiv yapılır, yükleme olmaz.
- **Etiketle:** `git tag v1.0.1 && git push origin v1.0.1`

İmzalama: iş akışı her çalıştırmada API anahtarıyla bir **Apple Distribution** sertifikası ve `CI-AppStore-…` adlı bir App Store profili oluşturur. Bir önceki çalıştırmanınkileri de iptal eder; böylece hesapta en fazla bir CI sertifikası kalır. Apple her sertifika oluşturma ve iptalde e-posta gönderir; bu normaldir. Yüklenmiş yapılar bundan etkilenmez.

Yapı numarası otomatik verilir: iş akışı çalıştırma sayısı + 1. Sürüm numarası (`displayVersion`) `KisiselEnflasyon.swiftpm/Package.swift` içinden gelir; yeni bir mağaza sürümü için onu elle artır.

Yükleme bitince 4. adımdaki şifreleme sorusunu App Store Connect'te yanıtla; ardından yapı test gruplarına eklenebilir.

| Hata | Çözüm |
| --- | --- |
| `No Accounts` / `No signing certificate` | API anahtarının rolü Admin olmalı. |
| `No profiles for 'com.hsnkhvc.kisiselenflasyon'` | Bundle ID developer.apple.com'da kayıtlı olmalı (2. adım). |
| `bundle version must be higher` | Elle daha yüksek numaralı yapı yüklendiyse iş akışındaki `+ 1` değerini artır. |
| `Missing app icon` | Swift Playgrounds'ta simge ekleyip `Package.swift` ve simge dosyasını depoya gönder. |
