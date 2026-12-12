# Gider Takibi Modülü — Kişisel Enflasyon Uygulamasına Entegrasyon

> Bu doküman, mevcut **Kişisel Enflasyon** uygulamasına aylık gelir/gider takibi modülünün eklenmesi için ürün ve teknik spesifikasyondur. Kod yazarken (elle veya bir AI kod asistanıyla) referans olarak kullanılmak üzere hazırlanmıştır.

---

## 1. Amaç

Kullanıcı tüm gelir ve giderlerini tek yerde takip eder. Girilen her gider, uygulamanın **kişisel enflasyon** hesabına veri olarak akar.

- **Gider takibi** → "Bu ay ne kadar harcadım, ne kaldı?"
- **Kişisel enflasyon** → "Aynı şeyler için geçen yıla göre ne kadar fazla ödüyorum?"

İki özellik aynı veriyi kullanır. Kullanıcı ayrı ayrı veri girmez.

### Konumlandırma (Store metni için)
"Harcamalarını takip et, resmi enflasyonu değil **kendi enflasyonunu** gör. Verilerin sadece senin cihazında ve iCloud'unda."

---

## 2. Kapsam

### v1 (bu modül)
- Manuel gelir ve gider girişi
- Kategoriler (varsayılan + kullanıcı tanımlı)
- Taksitli harcama
- Tekrarlayan işlemler (maaş, kira, abonelik)
- Kredi kartı hesap kesim / son ödeme takibi ve bildirimleri
- Aylık özet ve kategori dağılımı grafiği
- Giderlerin kişisel enflasyon hesabına bağlanması
- Face ID ile uygulama kilidi

### v2 (sonra)
- Fiş tarama (Vision OCR) ile otomatik gider oluşturma
- Apple Pay işlemlerini Kestirmeler (Shortcuts) "İşlem" tetikleyicisiyle alma (App Intents)
- Ana ekran widget'ı ve hızlı ekleme
- TÜİK TÜFE ile karşılaştırma
- Bütçe limitleri ve uyarılar
- CSV dışa aktarma

### Kapsam dışı
- Banka entegrasyonu / açık bankacılık
- Sunucu, kullanıcı hesabı, giriş ekranı

---

## 3. Mevcut Uygulamayla Entegrasyon

Mevcut uygulamada fiş ve ürün bazlı fiyat verisi tutulduğu varsayılmıştır. Entegrasyon kuralları:

1. **Tek kategori ağacı.** Enflasyon hesabındaki kategoriler ile gider kategorileri aynı `Category` modelini kullanır. Mevcut uygulamada ayrı bir kategori modeli varsa ona `kind` ve `inflationGroup` alanları eklenir, yeni model açılmaz.
2. **Fiş → İşlem.** Mevcut bir fiş kaydı (`Receipt`) varsa, her fiş kaydedildiğinde otomatik olarak bir `Transaction` (gider) oluşturulur ve `receiptID` ile bağlanır. Fiş silinirse bağlı işlem de silinir.
3. **Fiyat verisi ayrı kalır.** Ürün bazlı birim fiyatlar (ör. "1 lt süt") mevcut modelde kalır. Gider modülü sadece **tutar** bazında çalışır. Enflasyon hesabı iki kaynağı da kullanır (bkz. Bölüm 7).
4. **Sekme yapısı.** Uygulamanın alt sekmeleri şu hâle gelir:
   `Özet | İşlemler | ➕ | Enflasyonum | Ayarlar`
   Mevcut enflasyon ekranı "Enflasyonum" sekmesine taşınır.

> ⚠️ Mevcut model adları farklıysa bu dokümandaki adlar onlara uyarlanmalı. Var olan veriyi bozmamak için SwiftData şema değişiklikleri `VersionedSchema` + `SchemaMigrationPlan` ile yapılmalı (bkz. Bölüm 9).

---

## 4. Veri Modeli (SwiftData)

Para tutarları her zaman `Decimal` tutulur, `Double` kullanılmaz.

```swift
import Foundation
import SwiftData

enum TransactionKind: String, Codable, CaseIterable {
    case income   // gelir
    case expense  // gider
}

enum PaymentMethod: String, Codable, CaseIterable {
    case cash, debitCard, creditCard, transfer, other
}

@Model
final class Category {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "tag"            // SF Symbol adı
    var colorHex: String = "#8E8E93"
    var kind: TransactionKind = TransactionKind.expense
    /// Enflasyon hesabında hangi gruba sayılacağı (ör. "gida", "ulasim").
    /// nil ise enflasyon hesabına dahil edilmez (ör. maaş, transfer).
    var inflationGroup: String?
    var isDefault: Bool = false
    var sortOrder: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \Transaction.category)
    var transactions: [Transaction]? = []

    init(name: String, icon: String, colorHex: String,
         kind: TransactionKind, inflationGroup: String? = nil) {
        self.name = name; self.icon = icon; self.colorHex = colorHex
        self.kind = kind; self.inflationGroup = inflationGroup
    }
}

@Model
final class Transaction {
    var id: UUID = UUID()
    var kind: TransactionKind = TransactionKind.expense
    var amount: Decimal = 0            // her zaman pozitif
    var currency: String = "TRY"
    var date: Date = Date.now
    var note: String = ""
    var paymentMethod: PaymentMethod = PaymentMethod.cash
    var category: Category?
    var card: CreditCard?

    /// Taksitli bir alışverişin parçasıysa dolu
    var installmentPlan: InstallmentPlan?
    var installmentIndex: Int?         // 1...n

    /// Tekrarlayan kuraldan üretildiyse dolu
    var recurringRuleID: UUID?

    /// Fişten oluşturulduysa mevcut fiş kaydının ID'si
    var receiptID: UUID?

    var createdAt: Date = Date.now

    init(kind: TransactionKind, amount: Decimal, date: Date,
         category: Category?, note: String = "") {
        self.kind = kind; self.amount = amount; self.date = date
        self.category = category; self.note = note
    }
}

@Model
final class InstallmentPlan {
    var id: UUID = UUID()
    var title: String = ""
    var totalAmount: Decimal = 0
    var count: Int = 1                 // taksit sayısı
    var firstDate: Date = Date.now     // ilk taksitin düşeceği tarih

    @Relationship(deleteRule: .cascade, inverse: \Transaction.installmentPlan)
    var transactions: [Transaction]? = []

    init(title: String, totalAmount: Decimal, count: Int, firstDate: Date) {
        self.title = title; self.totalAmount = totalAmount
        self.count = count; self.firstDate = firstDate
    }
}

@Model
final class CreditCard {
    var id: UUID = UUID()
    var name: String = ""              // "Bonus", "World" vb. — kart numarası TUTULMAZ
    var statementDay: Int = 1          // hesap kesim günü (1-31)
    var dueDay: Int = 10               // son ödeme günü (1-31)
    var limit: Decimal?
    var colorHex: String = "#007AFF"
    var remindDaysBefore: Int = 3

    @Relationship(deleteRule: .nullify, inverse: \Transaction.card)
    var transactions: [Transaction]? = []

    init(name: String, statementDay: Int, dueDay: Int) {
        self.name = name; self.statementDay = statementDay; self.dueDay = dueDay
    }
}

enum RecurrenceFrequency: String, Codable, CaseIterable {
    case weekly, monthly, yearly
}

@Model
final class RecurringRule {
    var id: UUID = UUID()
    var title: String = ""
    var kind: TransactionKind = TransactionKind.expense
    var amount: Decimal = 0
    var frequency: RecurrenceFrequency = RecurrenceFrequency.monthly
    var dayOfMonth: Int = 1
    var startDate: Date = Date.now
    var endDate: Date?
    var lastGeneratedDate: Date?
    var categoryID: UUID?
    var isActive: Bool = true

    init(title: String, kind: TransactionKind, amount: Decimal,
         frequency: RecurrenceFrequency, dayOfMonth: Int, startDate: Date) {
        self.title = title; self.kind = kind; self.amount = amount
        self.frequency = frequency; self.dayOfMonth = dayOfMonth
        self.startDate = startDate
    }
}
```

**CloudKit uyumu için kurallar:** Tüm property'lere varsayılan değer verilir, `@Attribute(.unique)` kullanılmaz, tüm ilişkiler opsiyoneldir. (Yukarıdaki modeller buna göre yazıldı.)

### Varsayılan kategoriler

| Kategori | Tür | inflationGroup |
|---|---|---|
| Market | gider | gida |
| Yeme-İçme (dışarıda) | gider | lokanta |
| Kira | gider | konut |
| Faturalar (elektrik, su, doğalgaz, internet) | gider | konut |
| Ulaşım / Yakıt | gider | ulasim |
| Sağlık | gider | saglik |
| Giyim | gider | giyim |
| Eğitim | gider | egitim |
| Eğlence / Abonelik | gider | eglence |
| Ev / Kişisel bakım | gider | ev |
| Diğer | gider | nil |
| Maaş | gelir | nil |
| Ek gelir | gelir | nil |
| Diğer gelir | gelir | nil |

`inflationGroup` değerleri TÜİK'in TÜFE ana harcama gruplarına yakın tutuldu; v2'de TÜİK karşılaştırması bu eşleştirmeyle yapılacak.

---

## 5. İş Kuralları

### 5.1 Taksit
- Kullanıcı "Taksitli" seçip toplam tutar ve taksit sayısı (2–36) girer.
- Kaydedince bir `InstallmentPlan` ve `n` adet `Transaction` oluşturulur.
- Taksit tutarı = `toplam / n`, **kuruşa yuvarlanır**; yuvarlama farkı **ilk taksite** eklenir (toplam her zaman birebir tutar).
- Kredi kartıyla yapıldıysa, taksitlerin tarihleri kartın **hesap kesim** dönemine göre hesaplanır: alışveriş hesap kesimden sonraysa ilk taksit bir sonraki ekstreye düşer.
- Planı düzenlemek tüm taksitleri yeniden üretir; geçmiş tarihli taksitler değişmez.
- Planı silmek tüm taksitleri siler (cascade).

### 5.2 Kredi kartı dönemleri
- Ekstre dönemi: `önceki hesap kesim günü + 1` → `bu ayın hesap kesim günü`.
- Gün, ayın son gününden büyükse (ör. 31 Şubat) ayın son günü kullanılır.
- Son ödeme günü hafta sonuna denk gelirse tarih değiştirilmez; sadece bildirimde "hafta sonu" notu gösterilir.
- Bildirim: son ödeme tarihinden `remindDaysBefore` gün önce saat 10:00'da, ekstre tutarıyla birlikte (`UNUserNotificationCenter`, yerel bildirim).

### 5.3 Tekrarlayan işlemler
- Uygulama her açıldığında (ve `scenePhase` aktif olduğunda) aktif kurallar kontrol edilir; `lastGeneratedDate`'ten bugüne kadar eksik kalan işlemler üretilir.
- Ay içinde olmayan gün (ör. 31) ayın son gününe kaydırılır.
- Aynı kural + aynı tarih için ikinci kez işlem üretilmez (iCloud senkronizasyonunda iki cihazda çift kayıt oluşmasın diye `recurringRuleID + date` kontrolü yapılır).

### 5.4 Aylık hesaplar
- **Ay** = takvim ayı (v1). (v2: "maaş günümden maaş günüme" seçeneği.)
- Toplam gelir, toplam gider, net = gelir − gider.
- Taksitler, **taksitin düştüğü ayın** giderine yazılır, alışverişin yapıldığı aya değil.
- "Gelecek ay ödenecek taksitler" kartı: sonraki ayda tarihi olan taksitlerin toplamı.

### 5.5 Para birimi
- v1'de tüm işlemler TRY. Model `currency` alanını tutar ama arayüzde seçim yok. (v2: USD/EUR/altın.)

---

## 6. Ekranlar

### 6.1 Özet (ana sekme)
- Üstte ay seçici (← Aralık 2026 →)
- 3 kart: **Gelir**, **Gider**, **Kalan**
- Kategori dağılımı: halka grafik (Swift Charts `SectorMark`), dokununca kategori detayına gider
- "Bu ay ödenecek" kartı: yaklaşan kart son ödemeleri + bu ayın taksitleri
- "Enflasyonum" mini kartı: bu ayki kişisel enflasyon oranı, dokununca Enflasyonum sekmesine gider
- Son 5 işlem

### 6.2 İşlem ekle (➕, sheet)
- Gider / Gelir seçimi (segmented)
- Büyük tutar alanı (sayısal klavye, otomatik açılır, TL formatı)
- Kategori ızgarası (ikonlu)
- Tarih (varsayılan bugün), not
- Ödeme yöntemi; kredi kartı seçilirse kart listesi
- "Taksitli" anahtarı → taksit sayısı seçici + taksit tutarı önizlemesi
- "Tekrarlayan" anahtarı → sıklık ve gün
- Hedef: en sık senaryoda (tutar + kategori + kaydet) **3 dokunuşta** kayıt

### 6.3 İşlemler
- Günlere göre gruplu liste, her grubun günlük toplamı
- Arama (not ve kategori adında)
- Filtre: tür, kategori, kart, tarih aralığı
- Kaydırarak sil / düzenle; taksitli işlemde "tüm planı sil" sorusu

### 6.4 Kartlar (Ayarlar içinden veya Özet'ten)
- Kart listesi: güncel dönem harcaması, limit doluluk çubuğu, son ödeme tarihi
- Kart ekle/düzenle: ad, renk, hesap kesim günü, son ödeme günü, limit, hatırlatma

### 6.5 Enflasyonum
Mevcut ekran korunur, gider verisiyle zenginleştirilir (Bölüm 7).

### 6.6 Ayarlar
- Kategoriler (ekle, düzenle, sırala, gizle)
- Kartlar
- Tekrarlayan işlemler
- Face ID kilidi
- iCloud senkronizasyonu durumu
- Bildirimler

---

## 7. Kişisel Enflasyon Hesabına Bağlantı

Gider verisinden iki gösterge üretilir:

### 7.1 Kategori harcama değişimi (v1 — hemen çalışır)
Her `inflationGroup` için:

```
değişim % = (bu ayın harcaması / geçen yılın aynı ayının harcaması − 1) × 100
```

- Geçen yılın verisi yoksa: son 3 ayın ortalamasına göre aylık değişim gösterilir ve "Yıllık karşılaştırma için 12 ay veri gerekiyor" notu eklenir.
- Bu bir **harcama** değişimidir (fiyat + miktar etkisi birlikte); ekranda böyle adlandırılır: "Market harcaman geçen yıla göre %X arttı".

### 7.2 Kişisel enflasyon oranı (fiyat bazlı)
- Mevcut uygulamadaki **ürün fiyat** verisi grup bazında fiyat değişimini verir.
- Grupların ağırlıkları **gider modülünden** gelir: bir grubun son 12 aydaki harcamasının toplam harcamaya oranı.

```
kişisel enflasyon = Σ (grup ağırlığı × grup fiyat değişimi)
```

- Ürün fiyat verisi olmayan gruplar hesaba katılmaz, kalan ağırlıklar yeniden 1'e normalize edilir. Ekranda hangi grupların dahil olduğu gösterilir.
- Bu sayede gider girmek kullanıcıya doğrudan değer üretir: ne kadar çok veri, o kadar doğru enflasyon.

### 7.3 Servis arayüzü

```swift
protocol SpendingProvider {
    func totalSpending(group: String, in interval: DateInterval) -> Decimal
    func groupWeights(endingAt date: Date, months: Int) -> [String: Decimal]
}
```

Enflasyon modülü gider modülüne sadece bu protokol üzerinden erişir; iki modül birbirinin modellerine doğrudan bağımlı olmaz.

---

## 8. Klasör Yapısı

```
KisiselEnflasyon/
├── App/
│   └── KisiselEnflasyonApp.swift        // ModelContainer + sekmeler
├── Features/
│   ├── Expenses/                         // YENİ MODÜL
│   │   ├── Models/
│   │   │   ├── Transaction.swift
│   │   │   ├── Category.swift
│   │   │   ├── InstallmentPlan.swift
│   │   │   ├── CreditCard.swift
│   │   │   └── RecurringRule.swift
│   │   ├── Services/
│   │   │   ├── InstallmentService.swift
│   │   │   ├── CardPeriodService.swift
│   │   │   ├── RecurringService.swift
│   │   │   ├── NotificationService.swift
│   │   │   └── SpendingProvider.swift
│   │   ├── Views/
│   │   │   ├── SummaryView.swift
│   │   │   ├── AddTransactionView.swift
│   │   │   ├── TransactionListView.swift
│   │   │   ├── CardsView.swift
│   │   │   └── Components/
│   │   └── DefaultCategories.swift
│   └── Inflation/                        // MEVCUT MODÜL
├── Shared/
│   ├── Formatters/CurrencyFormatter.swift
│   └── Persistence/Schema.swift          // VersionedSchema + migration
└── Tests/
    └── ExpensesTests/
```

---

## 9. Teknik Notlar

- **Minimum iOS:** 17.0 (SwiftData + Swift Charts)
- **Kalıcılık:** SwiftData + CloudKit (`ModelConfiguration(cloudKitDatabase: .automatic)`). Xcode'da iCloud → CloudKit ve Background Modes → Remote notifications yetkileri açılmalı.
- **Migration:** Mevcut şema `SchemaV1`, gider modelleri eklenmiş hâli `SchemaV2` olarak tanımlanır; `MigrationStage.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)`. Mevcut kullanıcı verisi kaybolmamalı.
- **Para formatı:** `Decimal.FormatStyle.Currency(code: "TRY").locale(Locale(identifier: "tr_TR"))` → `₺1.234,56`
- **Tarih/ay hesapları:** `Calendar(identifier: .gregorian)`, `locale = tr_TR`, `timeZone = .current`.
- **Gizlilik:** Kart numarası, IBAN, hesap numarası hiçbir yerde tutulmaz. Kartlar sadece kullanıcının verdiği adla tutulur.
- **Face ID:** `LocalAuthentication`, uygulama arka plana geçince kilitlenir. `Info.plist` → `NSFaceIDUsageDescription`.
- **Build:** Mac olmadığı için GitHub Actions (macOS runner) / Xcode Cloud ile build alınıp TestFlight üzerinden iPhone'a yüklenir; mevcut pipeline kullanılır.

---

## 10. Gelir Modeli

| Ücretsiz | Premium (abonelik) |
|---|---|
| Sınırsız manuel işlem | Fiş tarama (v2) |
| 1 kredi kartı | Sınırsız kart |
| Varsayılan kategoriler | Özel kategoriler |
| Aylık özet | Kişisel enflasyon detay raporu ve TÜİK karşılaştırması |
| — | iCloud senkronizasyonu, CSV dışa aktarma |

StoreKit 2 ile aylık + yıllık abonelik; 7 gün ücretsiz deneme.

---

## 11. Kabul Kriterleri

- [ ] Gider ve gelir eklenip düzenlenip silinebiliyor; Özet ekranı anında güncelleniyor.
- [ ] 1.000 TL / 3 taksit → 333,34 + 333,33 + 333,33 olarak üç ayrı aya düşüyor.
- [ ] Hesap kesim günü 15 olan kartla 20'sinde yapılan alışverişin ilk taksiti bir sonraki ekstreye yazılıyor.
- [ ] 31'inde tekrarlayan kira, Şubat'ta 28/29'una düşüyor; uygulama iki kez açılınca çift kayıt oluşmuyor.
- [ ] Son ödeme tarihinden 3 gün önce yerel bildirim geliyor.
- [ ] Mevcut uygulama verisi güncellemeden sonra kaybolmuyor (migration testi).
- [ ] Fiş kaydedildiğinde otomatik gider oluşuyor; fiş silinince gider de siliniyor.
- [ ] Enflasyonum ekranı kategori harcama değişimini gösteriyor; 12 aydan az veri varsa açıklama notu çıkıyor.
- [ ] İki cihaz arasında iCloud ile veri senkronize oluyor.
- [ ] Tüm tutarlar `₺1.234,56` formatında gösteriliyor.

---

## 12. Geliştirme Sırası

1. Modeller + şema migration'ı + varsayılan kategoriler
2. İşlem ekleme ve listeleme
3. Özet ekranı ve grafik
4. Taksit servisi + testleri
5. Kredi kartı dönemleri + bildirimler
6. Tekrarlayan işlemler
7. Fiş → işlem bağlantısı
8. `SpendingProvider` ve Enflasyonum entegrasyonu
9. Face ID, ayarlar
10. StoreKit 2 premium
11. TestFlight → App Store
