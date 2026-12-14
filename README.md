# Kişisel Enflasyon (iOS)

> "Senin enflasyonun TÜİK'ten farklı. Kaç olduğunu gör."

Market fişlerini okuyup kullanıcının kendi sepetinin enflasyonunu hesaplayan ve resmi TÜFE ile karşılaştıran SwiftUI uygulaması. Sunucu yok: fiş okuma, saklama ve hesaplama tamamen telefonda yapılır.

## Klasörler

| Yol | İçerik |
| --- | --- |
| `KisiselEnflasyon.swiftpm/` | Uygulama. iPad'de **Swift Playgrounds** ile ya da Mac'te Xcode ile açılır. |
| `KisiselEnflasyon.swiftpm/Sources/Core/` | Platformdan bağımsız çekirdek: fiş ayrıştırma, ürün eşleştirme, enflasyon hesabı, biçimlendirme. |
| `KisiselEnflasyon.swiftpm/Sources/Services/` | Vision metin tanıma, belge tarayıcı, StoreKit 2, bildirim, TÜFE indirme. |
| `KisiselEnflasyon.swiftpm/Sources/Views/` | SwiftUI ekranları. |
| `Package.swift`, `Tests/` | Çekirdeği Linux/macOS'ta test etmek için (`swift test`). |
| `docs/` | GitHub Pages: `cpi.json` (TÜFE verisi), `gizlilik.md` (gizlilik politikası) ve `TESTFLIGHT.md` (TestFlight rehberi). |

## iPad'de çalıştırma (Swift Playgrounds)

1. Bu depoyu iPad'e indir (GitHub'dan ZIP → Dosyalar uygulamasında aç) ya da Working Copy gibi bir git uygulamasıyla klonla.
2. `KisiselEnflasyon.swiftpm` klasörüne dokun; Swift Playgrounds'ta açılır.
3. ▶︎ ile çalıştır. Kamera yalnızca gerçek cihazda çalışır; "Fotoğraflardan seç" veya **Ayarlar > Örnek veri yükle** ile kamerasız deneyebilirsin.
4. App Store'a göndermek için: Swift Playgrounds > Uygulama Ayarları'nda takım (Apple Developer hesabı) seç, sonra **App Store Connect'e yükle**.

> Swift Playgrounds `Package.swift` dosyasını kendi ayarlarına göre yeniden yazabilir; bu normaldir. Uygulama simgesi şu an yer tutucu; Uygulama Ayarları'ndan değiştir.

## Sekmeler

`Ana sayfa | İşlemler | ➕ | Genel rapor | Ayarlar`

- **Ana sayfa** (modül merkezi): bu ayın harcama/kalan özeti, üstte kayan içgörü şeridi (bütçe uyarıları, aylık enflasyon, yıl özeti, öneriler), iki büyük kart (Enflasyonum, Fiş tara), dört sade kart (Bütçe limitleri, Kartlar, Birikimler, Alışveriş listesi) ve iki alt liste: *Araçlar* (Kira artışı, Maaşın alım gücü, Yıl özeti, Abonelikler, Birim fiyat) ile *Kayıtlar ve veri* (Fişler, Ürünler, Raporlar, Kategoriler, Tekrarlayan işlemler, Dışa aktar ve yedekle)
- **İşlemler**: günlere göre gruplu liste, günlük toplam, arama, filtre (tür, kategori, kart, tarih), kaydırarak sil/düzenle
- **➕**: gelir/gider ekleme (tutar + kategori + Kaydet), taksit (2–36), tekrarlayan işlem; fiş tarama kısayolu
- **Genel rapor**: ay seçici, gelir/gider/kalan, kategori halka grafiği, bütçe durumu, yaklaşan kart ödemeleri, Enflasyonum özeti (kişisel ve resmî oran), son işlemler, ayrıntılı raporlar
- **Ayarlar**: Premium, Face ID kilidi, bildirimler, TÜFE verisi, veri ve yedek, tanıtım

Enflasyonum ekranı (fiş/ürün tabanlı kişisel enflasyon, bütçe ağırlıklı enflasyon, kategori harcama değişimi) Ana sayfa ve Genel rapor'daki karttan açılır.

Gider takibi spesifikasyonu: `docs/Gider-Takibi-Modulu.md`.

**Araçlar** (Ana sayfa → Araçlar):
- **Birikimler**: altın (gram, 22 ayar, çeyrek, yarım, tam, cumhuriyet), döviz ve diğer varlıklar; alış fiyatına göre kâr/zarar, alıştan bu yana TÜFE'ye göre reel getiri. Kurlar TCMB `today.xml`, altın `api.gold-api.com` ons fiyatı × dolar kuru (has altın değeri); fiyat elle de girilebilir. Sağ üstteki menüden birikimler CSV olarak dışa aktarılır (Varlık; Ad; Miktar; Birim maliyet; Tarih gg.aa.yyyy; Not) ve aynı biçimdeki CSV içe aktarılır; aynı varlık, miktar, maliyet ve gün zaten varsa tekrar eklenmez. Kâr yeşil, zarar kırmızı gösterilir.
- **Kira artışı**: 12 aylık TÜFE ortalamalarına göre değişim (TBK 344), aylık oranlardan endeksle hesaplanır.
- **Abonelikler**: etkin tekrarlayan giderlerin aylık/yıllık toplamı ve tutar artışları.
- **Alışveriş listesi**: fişlerdeki son fiyatlarla tahmini tutar ve en ucuz market; barkod okutarak ürün ekleme.
- **Barkod**: Ürünler ekranında okut → fiyat geçmişi. Tanınmayan barkodun adı Open Food Facts'ten sorulur (yalnızca barkod numarası gider; kayıt yoksa elle bağlanır). Tanınmayan barkod bir kez fişteki ürüne bağlanır (VisionKit, cihazda; EAN-13/8, UPC, ITF-14 kontrol hanesiyle).
- **Fiş düzeltme ekranı**: onay ekranında fiş fotoğrafı yakınlaştırılabilir (ürün düzenlerken de açılır); okunan ham metin her satırın altında durur. Parser'ın atladığı tutar satırları (ör. adı bir üst satıra taşan ürün) "Atlanan satırlar" bölümünde adıyla birlikte önerilir: + ile ürün olur, sola kaydırınca yok sayılır; fiş toplamı eksikse fark ve bu satırların toplamı gösterilir. Düzeltilen eşleşmeler hatırlanır.
- **Ürün adları**: fiş yazıcıları Türkçe karakter basmadığı için adlar `TurkishDisplay` sözlüğü + ünlü uyumu ile düzgün yazılır (SUTAS → Sütaş, ERIKLI → Erikli). Latin dışı OCR çöpü (Kiril) atılır. Aynı fişte iki satır olarak okunan yeni ürün tek ürün olur; açılışta eski bozuk adlar onarılır, birebir aynı ürünler birleştirilir.
- **Market Fiyatı bağlantısı**: ürün detayında ve listede `marketfiyati.org.tr/ara?q=…` Safari'de açılır. Sitenin kullanım şartları içeriğin kopyalanmasını yasakladığı için uygulama oradan veri çekmez; izin başvurusu taslağı `docs/market-fiyati-basvuru.md`.
- **Birim fiyat**: raf önünde iki-dört seçeneğin TL/kg, TL/L karşılaştırması.

### Gider takibi kuralları

- **Bütçe limitleri**: kategori başına (ya da tüm giderler için) aylık limit. Özet ekranında kalan tutar, yüzde ve ay sonu tahmini (en az 7 gün geçmişse, ayın hızıyla). Limitin %80'ine ulaşınca ve aşınca uygulama açıkken uyarı çıkar (her eşik bir kez); limit koyarken zaten aşılmışsa ayrıca uyarı çıkmaz. Kategori silinince limiti de silinir.
- **Dışa aktarma ve yedek** (Ayarlar → Dışa aktar ve yedekle): gelir/giderler ve fiş satırları CSV (Excel için, `;` ayraçlı, formül enjeksiyonuna karşı korumalı); tüm verinin JSON yedeği ve yedekten geri yükleme (geri yüklemeden önce mevcut veri Documents'a ayrıca kaydedilir; daha yeni sürüm/bozuk dosya reddedilir). Fiş fotoğrafları yedeğe dahil değildir.
- **Siri ve Kısayollar**: "Harcama ekle" (tutar, kategori, not, kartla) ve "Bu ay özeti" eylemleri. Kısayollar'da Apple Pay "Ödeme" otomasyonuna bağlanarak harcama otomatik girilebilir. Türkçe Siri ifadelerinin tanınması doğrulanmadı.
- **Geçen seferden pahalı**: fiş kaydedilince bir ürün önceki alışa göre ≥%10 pahalıysa bildirim çıkar.
- **Yıl özeti**: seçilen yılın gelir/gider, en çok harcanan kategoriler, en yoğun ay, en çok zamlanan ürünler, kişisel ve resmi enflasyon; paylaşılabilir kart.
- **Maaşın alım gücü**: eski ve yeni maaşın enflasyona karşı reel değişimi.
- **Hedef fiyat**: Ürün ekranında hedef birim fiyat koyarsın; fiş kaydedilince ürün hedefe ya da altına inmişse bildirim çıkar. Uygulama market fiyatını kendisi bilmez, yalnızca eklediğin fişlere bakar.
- **Aylık özet hatırlatması**: Ayarlar'dan açılır; her ayın 1'inde 10:00'da bildirim gelir.
- **Fiş okuma**: Fişte bazı satırların miktar satırı ürünün üstünde yazılır; uygulama bunu da anlar. Miktar × fiyat tutarla uyuşmuyorsa satır "fişe bak" uyarısıyla işaretlenir. KDV işareti yanlış okunsa ("X1", "Z20") ürün adına karışmaz.

- Tutarlar `Decimal`; ekranda `₺1.234,56`.
- Taksit: toplam / n kuruşa yuvarlanır, fark ilk taksite eklenir. Kartlı alışverişte taksitler ekstre kesim tarihlerine düşer; kesimden sonraki alışverişin ilk taksiti sonraki ekstreye yazılır. Plan düzenlenince geçmiş taksitler değişmez.
- Kart dönemi: önceki kesim günü + 1 → bu ayın kesim günü; ayda olmayan gün ayın son günü olur.
- Tekrarlayan işlemler uygulama her öne geldiğinde üretilir; aynı kural + gün için ikinci kayıt oluşmaz.
- Her fiş otomatik olarak "Market" gideri olur; fiş silinince gider de silinir.
- Veri dosyası şema sürümü 2: eski (sürüm 1) dosyalar kayıpsız okunur, mevcut fişler için gider kaydı oluşturulur. Okunamayan dosya üzerine yazılmadan önce yedeklenir.

## Ekranlar (MVP)

1. **Karşılama**: 3 sayfa tanıtım + haftalık hatırlatma izni
2. **Özet**: "Senin yıllık enflasyonun %X · TÜFE %Y", endeks grafiği (sen vs TÜFE), kategoriler, en çok zamlananlar, gizli zam uyarısı, paylaşım kartı
3. **Fiş tara**: VisionKit belge tarayıcı veya fotoğraf → Vision ile cihaz üzerinde metin tanıma
4. **Ürün onay**: okunan satırlar; "Tanındı / Öneri / Yeni" etiketleri, miktar, paket büyüklüğü, tutar düzeltme; fiş toplamıyla karşılaştırma
5. **Fişler** ve **Ürünler** listeleri
6. **Ürün detayı**: birim fiyat geçmişi grafiği, gizli zamlar, alımlar, birleştirme
7. **Raporlar (Premium)**: aylık oranlar, kategori raporu, maaş karşılaştırması, en çok zamlanan 10 ürün, gizli zamlar, CSV dışa aktarma
8. **Ayarlar**: abonelik, hatırlatma, TÜFE güncelleme, örnek veri, verileri silme, yöntem ve gizlilik

## Hesaplama

Kişisel enflasyon = birim fiyat değişimlerinin harcama payıyla ağırlıklı ortalaması (Laspeyres), aylık zincirleme:

- Birim fiyat (TL/kg, TL/L, TL/adet) kullanılır; paket küçülmesi (gizli zam) yakalanır.
- Ağırlıklar: her ürünün son 12 aydaki harcama payı.
- Bir ay alınmayan ürünün fiyatı kendi kategorisinin ortalama değişimiyle tahmin edilir; 6 aydır alınmayan ürün sepetten çıkar.
- 12 aydan kısa veride son 3 ayın değişimi yıllığa çevrilir ve ekranda "tahmin" olarak yazılır.
- OCR hatalarına karşı aylık fiyat oranı 0,33–3 aralığında sınırlanır.

Kod: `Sources/Core/InflationCalculator.swift`. Testler: `Tests/EnflasyonCoreTests/CoreTests.swift`.

## TÜFE verisi (her ay yapılacak)

Uygulama TÜFE oranlarını `https://hsnkhvc.github.io/Enflasyon/cpi.json` adresinden indirir (`Sources/Core/CPISeries.swift` içindeki `remoteURL`).

1. GitHub'da depo ayarları > **Pages** > Source: `main` dalı, `/docs` klasörü.
2. Her ay TÜİK bülteninden sonra (ayın 3'ü civarı) TCMB tablosundan güncelle:
   ```bash
   python3 scripts/update_cpi.py --swift   # docs/cpi.json + uygulamadaki yedek veri
   ```
   Sonra commit edip `main`'e gönder; uygulamalar yeni veriyi birkaç gün içinde indirir. Yedek veriyi (`--swift`) yalnızca yeni bir uygulama sürümü yüklerken güncellemen yeterli.

Dosyada Ocak 2024 – Kasım 2026 arası **genel TÜFE** (yıllık ve aylık) var.

### Gıda TÜFE'si

Market sepeti kira, ulaşım gibi kalemleri içermediği için uygulama, verisi olan dönemde kişisel enflasyonu **gıda ve alkolsüz içecekler TÜFE'si** ile karşılaştırır; yoksa genel TÜFE'ye döner ve ekranda hangisinin kullanıldığını yazar (`CPISeries.preferredBasis`). Gıda verisi (`yillikGida`, `aylikGida`) iki yolla eklenir:

```bash
# TÜİK bülteninden elle (yüzde; birden çok ay verilebilir)
python3 scripts/update_cpi.py --gida 2026-11 31.2 1.4 --gida 2026-10 30.5 2.1

# TCMB EVDS'ten (ücretsiz API anahtarı: evds3.tcmb.gov.tr > Profil > API Key)
EVDS_API_KEY=... python3 scripts/update_cpi.py --evds-seri --swift
```

`--genel-yok` ile TCMB genel TÜFE tablosu okunmadan yalnızca gıda verisi işlenir.

## Abonelik (StoreKit 2)

App Store Connect'te bir abonelik grubu içinde şu ürünleri oluştur (`Sources/Services/PremiumStore.swift`):

| Ürün kimliği | Önerilen fiyat |
| --- | --- |
| `com.hsnkhvc.kisiselenflasyon.premium.aylik` | 59,99 TL / ay |
| `com.hsnkhvc.kisiselenflasyon.premium.yillik2` | 399,99 TL / yıl, 7 gün ücretsiz deneme |

Ürünler tanımlanana kadar abonelik ekranı "yüklenemedi" der; DEBUG derlemede Ayarlar'daki **Geliştirici: Premium'u aç** anahtarıyla premium ekranları denenebilir. Bundle ID (`com.hsnkhvc.kisiselenflasyon`) değişirse ürün kimliklerini de güncelle.

## Test ve derleme

```bash
swift test          # çekirdek testleri (Linux veya macOS)
```

GitHub Actions (`.github/workflows/ci.yml`) `main`'e push'ta ve PR'larda çekirdek testlerini Linux'ta çalıştırır (yalnızca belge değişikliklerinde çalışmaz). macOS dakikaları özel depoda 10 kat sayıldığı için ayrı bir iOS derleme işi yoktur; uygulamayı TestFlight iş akışı derler (yalnızca derlemeyi denemek için `dry_run`). Kurallar: `CLAUDE.md`.

## Sonraki sürümler için notlar

Widget, iCloud senkronizasyonu (CloudKit), Apple Pay işlemlerini Kestirmeler ile alma, bütçe limitleri, aile paylaşımı, barkod tarama ve anonim şehir verisi analiz belgesinde listelendi; veri modeli (`Ledger`) bunlara genişletilebilir.
