import Foundation

/// Uygulamayı denemek için 14 aylık örnek fiş verisi üretir (Ayarlar > Örnek veri).
enum SampleData {
    struct Spec {
        var name: String
        var category: ProductCategory
        var unit: UnitKind
        var size: Double
        var basePrice: Double   // ilk aydaki paket (veya kg) fiyatı
        var weighed: Bool = false
    }

    static let specs: [Spec] = [
        Spec(name: "PINAR SUT 1 LT", category: .gida, unit: .litre, size: 1, basePrice: 32),
        Spec(name: "EKMEK 200 GR", category: .gida, unit: .kg, size: 0.2, basePrice: 10),
        Spec(name: "DOMATES KG", category: .gida, unit: .kg, size: 1, basePrice: 35, weighed: true),
        Spec(name: "YUMURTA 30LU", category: .gida, unit: .adet, size: 30, basePrice: 150),
        Spec(name: "BEYAZ PEYNIR 500 GR", category: .gida, unit: .kg, size: 0.5, basePrice: 130),
        Spec(name: "MAKARNA 500 GR", category: .gida, unit: .kg, size: 0.5, basePrice: 18),
        Spec(name: "PIRINC 1 KG", category: .gida, unit: .kg, size: 1, basePrice: 70),
        Spec(name: "TAVUK BUT KG", category: .gida, unit: .kg, size: 1, basePrice: 120, weighed: true),
        Spec(name: "DANA KIYMA KG", category: .gida, unit: .kg, size: 1, basePrice: 520, weighed: true),
        Spec(name: "AYCICEK YAGI 5 LT", category: .gida, unit: .litre, size: 5, basePrice: 330),
        Spec(name: "SUTLU CIKOLATA 80 GR", category: .gida, unit: .kg, size: 0.08, basePrice: 35),
        Spec(name: "CAYKUR RIZE CAY 1 KG", category: .icecek, unit: .kg, size: 1, basePrice: 260),
        Spec(name: "SU 5 LT", category: .icecek, unit: .litre, size: 5, basePrice: 25),
        Spec(name: "CAMASIR DETERJANI 4 KG", category: .temizlik, unit: .kg, size: 4, basePrice: 280),
        Spec(name: "BULASIK DETERJANI 750 ML", category: .temizlik, unit: .litre, size: 0.75, basePrice: 70),
        Spec(name: "TUVALET KAGIDI 16LI", category: .temizlik, unit: .adet, size: 16, basePrice: 190),
        Spec(name: "SAMPUAN 500 ML", category: .kisiselBakim, unit: .litre, size: 0.5, basePrice: 120),
        Spec(name: "DIS MACUNU 75 ML", category: .kisiselBakim, unit: .litre, size: 0.075, basePrice: 60),
    ]

    static let monthlyDrift: [ProductCategory: Double] = [
        .gida: 0.031, .icecek: 0.024, .temizlik: 0.021, .kisiselBakim: 0.026, .ev: 0.02, .diger: 0.02,
    ]

    /// Basit, tekrarlanabilir rastgele sayı üreteci.
    struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    static func make(months: Int = 14, endingAt end: Date = Date(), calendar: Calendar = .turkey)
        -> (products: [TrackedProduct], receipts: [Receipt], aliases: [ProductAlias]) {
        var rng = SeededGenerator(state: 42)
        let products = specs.map {
            TrackedProduct(name: TextNormalizer.displayName($0.name), category: $0.category, unit: $0.unit,
                           packageSize: $0.size, isWeighed: $0.weighed)
        }
        let markets = ["BİM", "A101", "Migros", "ŞOK"]
        let lastMonth = MonthKey(end, calendar: calendar)
        let firstMonth = lastMonth.adding(-(months - 1))
        var receipts: [Receipt] = []

        for (mi, month) in MonthKey.range(from: firstMonth, through: lastMonth).enumerated() {
            for visit in 0..<3 {
                let day = 4 + visit * 9 + Int.random(in: 0...3, using: &rng)
                guard let date = calendar.date(from: DateComponents(year: month.year, month: month.month, day: day, hour: 18)) else { continue }
                if date > end { continue }
                var lines: [ReceiptLine] = []
                for (pi, spec) in specs.enumerated() where Double.random(in: 0...1, using: &rng) < 0.45 {
                    let drift = pow(1 + (monthlyDrift[spec.category] ?? 0.02), Double(mi))
                    let noise = Double.random(in: 0.95...1.05, using: &rng)
                    var size = spec.size
                    var packagePrice = spec.basePrice * drift * noise
                    // Gizli zam örneği: çikolata 8. aydan sonra 80 g → 70 g, fiyat aynı.
                    if spec.name.contains("CIKOLATA") && mi >= 8 {
                        size = 0.07
                        packagePrice = spec.basePrice * pow(1 + 0.031, 7) * noise
                    }
                    let quantity = spec.weighed ? (Double(Int.random(in: 5...15, using: &rng)) / 10) : Double(Int.random(in: 1...2, using: &rng))
                    let total = (packagePrice * quantity * 100).rounded() / 100
                    var rawName = spec.name
                    if spec.name.contains("CIKOLATA") && mi >= 8 { rawName = "SUTLU CIKOLATA 70 GR" }
                    lines.append(ReceiptLine(rawText: rawName, quantity: quantity, packageSize: size, unit: spec.unit,
                                             totalPrice: total, productID: products[pi].id))
                }
                guard !lines.isEmpty else { continue }
                let receipt = Receipt(date: date, market: markets[(mi + visit) % markets.count],
                                      total: lines.reduce(0) { $0 + $1.totalPrice }, lines: lines)
                receipts.append(receipt)
            }
        }
        var aliases: [ProductAlias] = []
        for (pi, spec) in specs.enumerated() {
            aliases.append(ProductAlias(normalizedText: TextNormalizer.aliasKey(spec.name), market: nil, productID: products[pi].id))
        }
        return (products, receipts, aliases)
    }

    /// Örnek gelir/gider kayıtları (maaş, kira, fatura, ulaşım, dışarıda yemek...).
    static func transactions(months: Int = 14, endingAt end: Date = Date(), calendar: Calendar = .turkey) -> [MoneyTransaction] {
        var rng = SeededGenerator(state: 7)
        let lastMonth = MonthKey(end, calendar: calendar)
        let firstMonth = lastMonth.adding(-(months - 1))
        func cat(_ key: String) -> UUID? { DefaultCategories.all.first { $0.defaultKey == key }?.id }
        // (kategori, not, gün, ilk ay tutarı, aylık artış, tür, ödeme)
        let rows: [(String, String, Int, Double, Double, TransactionKind, PaymentMethod)] = [
            ("maas", "Maaş", 1, 45_000, 0.025, .income, .transfer),
            ("kira", "Kira", 3, 18_000, 0.03, .expense, .transfer),
            ("faturalar", "Elektrik", 12, 650, 0.035, .expense, .debitCard),
            ("faturalar", "Doğalgaz", 14, 900, 0.03, .expense, .debitCard),
            ("faturalar", "İnternet", 20, 450, 0.02, .expense, .creditCard),
            ("ulasim", "Yakıt", 9, 2_400, 0.028, .expense, .creditCard),
            ("yemeicme", "Dışarıda yemek", 17, 1_800, 0.04, .expense, .creditCard),
            ("eglence", "Abonelikler", 5, 400, 0.03, .expense, .creditCard),
        ]
        var result: [MoneyTransaction] = []
        for (mi, month) in MonthKey.range(from: firstMonth, through: lastMonth).enumerated() {
            for r in rows {
                let date = calendar.clampedDate(in: month, day: r.2)
                if date > end { continue }
                let noise = r.5 == .income ? 1 : Double.random(in: 0.9...1.1, using: &rng)
                let value = r.3 * pow(1 + r.4, Double(mi)) * noise
                result.append(MoneyTransaction(kind: r.5, amount: Money.round(Decimal(value)), date: date, note: r.1,
                                               paymentMethod: r.6, categoryID: cat(r.0)))
            }
        }
        return result
    }
}
