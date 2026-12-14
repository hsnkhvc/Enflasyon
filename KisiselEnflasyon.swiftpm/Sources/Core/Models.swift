import Foundation

// MARK: - Birim ve kategori

/// Birim fiyatın hesaplandığı temel birim.
enum UnitKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case kg
    case litre
    case adet

    var id: String { rawValue }

    var label: String {
        switch self {
        case .kg: return "kg"
        case .litre: return "L"
        case .adet: return "adet"
        }
    }
}

enum ProductCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case gida
    case icecek
    case temizlik
    case kisiselBakim
    case ev
    case diger

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gida: return "Gıda"
        case .icecek: return "İçecek"
        case .temizlik: return "Temizlik"
        case .kisiselBakim: return "Kişisel bakım"
        case .ev: return "Ev"
        case .diger: return "Diğer"
        }
    }

    /// SF Symbols adı.
    var symbol: String {
        switch self {
        case .gida: return "carrot"
        case .icecek: return "cup.and.saucer"
        case .temizlik: return "bubbles.and.sparkles"
        case .kisiselBakim: return "comb"
        case .ev: return "house"
        case .diger: return "shippingbox"
        }
    }
}

// MARK: - Ürün

struct TrackedProduct: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var category: ProductCategory
    var unit: UnitKind
    /// Bir paketteki miktar (birim cinsinden). Örn. 900 g paket için 0.9 (kg).
    var packageSize: Double
    /// Tartılarak satılan ürün mü (domates, kıyma...). Bu durumda fişteki miktar doğrudan kg'dır.
    var isWeighed: Bool
    var barcode: String?
    var createdAt: Date
    /// Hedef birim fiyat: yeni bir fişte bu fiyata ya da altına inerse haber verilir.
    var targetUnitPrice: Double?

    init(id: UUID = UUID(), name: String, category: ProductCategory, unit: UnitKind,
         packageSize: Double, isWeighed: Bool = false, barcode: String? = nil, createdAt: Date = Date(),
         targetUnitPrice: Double? = nil) {
        self.targetUnitPrice = targetUnitPrice
        self.id = id
        self.name = name
        self.category = category
        self.unit = unit
        self.packageSize = packageSize
        self.isWeighed = isWeighed
        self.barcode = barcode
        self.createdAt = createdAt
    }
}

// MARK: - Fiş

struct ReceiptLine: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    /// Fişte okunan ham metin.
    var rawText: String
    /// Paket adedi; tartılan ürünlerde kg/L cinsinden miktar.
    var quantity: Double
    /// Satın alma anındaki paket büyüklüğü (gizli zam tespiti için ürün kaydından ayrı tutulur).
    var packageSize: Double
    var unit: UnitKind
    /// Satırın toplam tutarı (TL, indirimler düşülmüş).
    var totalPrice: Double
    var productID: UUID?

    init(id: UUID = UUID(), rawText: String, quantity: Double, packageSize: Double,
         unit: UnitKind, totalPrice: Double, productID: UUID?) {
        self.id = id
        self.rawText = rawText
        self.quantity = quantity
        self.packageSize = packageSize
        self.unit = unit
        self.totalPrice = totalPrice
        self.productID = productID
    }

    /// Temel birim cinsinden toplam miktar (kg, L veya adet).
    var baseQuantity: Double { quantity * packageSize }

    /// TL / kg, TL / L veya TL / adet.
    var unitPrice: Double? {
        guard baseQuantity > 0, totalPrice > 0 else { return nil }
        return totalPrice / baseQuantity
    }

    /// Bir paketin fiyatı.
    var packagePrice: Double? {
        guard quantity > 0, totalPrice > 0 else { return nil }
        return totalPrice / quantity
    }
}

struct Receipt: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var date: Date
    var market: String
    var total: Double?
    var lines: [ReceiptLine]
    /// Documents klasöründeki fotoğraf dosyasının adı.
    var imageFileName: String?
    var isManual: Bool

    init(id: UUID = UUID(), date: Date, market: String, total: Double? = nil,
         lines: [ReceiptLine], imageFileName: String? = nil, isManual: Bool = false) {
        self.id = id
        self.date = date
        self.market = market
        self.total = total
        self.lines = lines
        self.imageFileName = imageFileName
        self.isManual = isManual
    }

    var linesTotal: Double { lines.reduce(0) { $0 + $1.totalPrice } }
}

/// Fişteki ham metnin hangi ürüne karşılık geldiğini hatırlar.
struct ProductAlias: Codable, Hashable, Sendable {
    var normalizedText: String
    var market: String?
    var productID: UUID
}

// MARK: - TÜFE

struct CPIReference: Codable, Hashable, Identifiable, Sendable {
    var month: MonthKey
    /// Yıllık genel TÜFE (yüzde, örn. 29.73).
    var annualGeneral: Double
    /// Yıllık gıda ve alkolsüz içecekler (yüzde).
    var annualFood: Double?
    /// Aylık genel TÜFE (yüzde).
    var monthlyGeneral: Double?
    var monthlyFood: Double?

    var id: MonthKey { month }

    enum CodingKeys: String, CodingKey {
        case month = "ay"
        case annualGeneral = "yillikGenel"
        case annualFood = "yillikGida"
        case monthlyGeneral = "aylikGenel"
        case monthlyFood = "aylikGida"
    }
}
