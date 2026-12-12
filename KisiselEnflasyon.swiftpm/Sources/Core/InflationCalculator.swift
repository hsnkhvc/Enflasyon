import Foundation

/// Hesaplamaya giren tek bir alım: ürün, tarih, harcama ve temel birim cinsinden miktar.
struct PricePoint: Hashable, Sendable {
    var productID: UUID
    var category: ProductCategory
    var date: Date
    var spend: Double
    var baseQuantity: Double

    var unitPrice: Double { spend / baseQuantity }
}

struct InflationResult: Sendable {
    var months: [MonthKey] = []
    /// Zincirleme endeks; ilk ay = 100.
    var index: [MonthKey: Double] = [:]
    /// Aylık bağlantı oranı (1.025 = %2,5 artış). Verisi olmayan ayda yoktur.
    var links: [MonthKey: Double] = [:]
    var categoryIndex: [ProductCategory: [MonthKey: Double]] = [:]
    var categoryLinks: [ProductCategory: [MonthKey: Double]] = [:]

    /// Yıllık kişisel enflasyon (0.31 = %31).
    var annualRate: Double?
    /// 12 aydan kısa veriyle yapılan tahmin mi?
    var isEstimate = true
    /// Yıllık oranın dayandığı ay sayısı.
    var monthsUsed = 0
    var latestMonth: MonthKey?
    var latestMonthlyRate: Double?
    var categoryAnnualRates: [ProductCategory: Double] = [:]
    /// Son 12 aydaki harcama payları.
    var categorySpendShare: [ProductCategory: Double] = [:]

    var hasResult: Bool { annualRate != nil }
    var monthsWithData: [MonthKey] { months.filter { links[$0] != nil } }
}

/// Kişisel enflasyon: harcama payıyla ağırlıklandırılmış birim fiyat değişimi (Laspeyres),
/// aylık zincirleme. Bir ay alınmayan ürünün fiyatı kendi kategorisinin ortalama değişimiyle tahmin edilir.
enum InflationCalculator {
    /// Bu kadar aydır alınmayan ürün sepetten çıkar.
    static let maxCarryMonths = 6
    /// Ağırlıklar için geriye bakılan ay sayısı.
    static let weightWindow = 12
    /// OCR hatalarının sonucu bozmasını engellemek için aylık fiyat oranı sınırı.
    static let relativeBounds = (0.33, 3.0)

    static func compute(points: [PricePoint], calendar: Calendar = .turkey) -> InflationResult {
        var result = InflationResult()

        var observed: [UUID: [MonthKey: (spend: Double, qty: Double)]] = [:]
        var category: [UUID: ProductCategory] = [:]
        for p in points where p.spend > 0 && p.baseQuantity > 0 {
            let m = MonthKey(p.date, calendar: calendar)
            var entry = observed[p.productID]?[m] ?? (0, 0)
            entry.spend += p.spend
            entry.qty += p.baseQuantity
            observed[p.productID, default: [:]][m] = entry
            category[p.productID] = p.category
        }
        let allMonths = observed.values.flatMap(\.keys)
        guard let first = allMonths.min(), let last = allMonths.max() else { return result }

        let months = MonthKey.range(from: first, through: last)
        result.months = months
        result.latestMonth = last
        result.index[first] = 100
        for c in ProductCategory.allCases { result.categoryIndex[c] = [first: 100] }

        func price(_ id: UUID, _ m: MonthKey) -> Double? {
            guard let e = observed[id]?[m], e.qty > 0 else { return nil }
            return e.spend / e.qty
        }

        var estimate: [UUID: Double] = [:]
        var lastSeen: [UUID: MonthKey] = [:]
        for id in observed.keys {
            if let p = price(id, first) {
                estimate[id] = p
                lastSeen[id] = first
            }
        }

        for k in 1..<max(months.count, 1) {
            let m = months[k], prev = months[k - 1]

            // Sepet ve ağırlıklar: önceki aya kadar son 12 aydaki harcama.
            var weights: [UUID: Double] = [:]
            for (id, seen) in lastSeen where seen.distance(to: prev) < maxCarryMonths && estimate[id] != nil {
                let spend = observed[id]?.reduce(0.0) { acc, kv in
                    (kv.key <= prev && kv.key.distance(to: prev) < weightWindow) ? acc + kv.value.spend : acc
                } ?? 0
                if spend > 0 { weights[id] = spend }
            }

            var relatives: [UUID: Double] = [:]
            for id in weights.keys {
                if let p = price(id, m), let base = estimate[id], base > 0 {
                    relatives[id] = min(max(p / base, relativeBounds.0), relativeBounds.1)
                }
            }

            if relatives.isEmpty {
                // Bu ay hiç karşılaştırılabilir alım yok: endeks sabit kalır, ay "veri yok" sayılır.
                result.index[m] = result.index[prev]
                for c in ProductCategory.allCases {
                    let carried = result.categoryIndex[c]?[prev]
                    result.categoryIndex[c]?[m] = carried
                }
            } else {
                var catAcc: [ProductCategory: (sum: Double, w: Double)] = [:]
                var allSum = 0.0, allW = 0.0
                for (id, r) in relatives {
                    let w = weights[id] ?? 0
                    let c = category[id] ?? .diger
                    catAcc[c, default: (0, 0)].sum += w * r
                    catAcc[c, default: (0, 0)].w += w
                    allSum += w * r
                    allW += w
                }
                let overall = allW > 0 ? allSum / allW : 1

                var link = 0.0, totalW = 0.0
                var catLink: [ProductCategory: (sum: Double, w: Double)] = [:]
                for (id, w) in weights {
                    let c = category[id] ?? .diger
                    let r: Double
                    if let observedR = relatives[id] {
                        r = observedR
                    } else if let acc = catAcc[c], acc.w > 0 {
                        r = acc.sum / acc.w
                    } else {
                        r = overall
                    }
                    link += w * r
                    totalW += w
                    catLink[c, default: (0, 0)].sum += w * r
                    catLink[c, default: (0, 0)].w += w
                    if relatives[id] == nil, let base = estimate[id] { estimate[id] = base * r }
                }
                link = totalW > 0 ? link / totalW : 1
                result.links[m] = link
                result.index[m] = (result.index[prev] ?? 100) * link

                for c in ProductCategory.allCases {
                    let prevIdx = result.categoryIndex[c]?[prev] ?? 100
                    if let acc = catLink[c], acc.w > 0 {
                        let l = acc.sum / acc.w
                        result.categoryLinks[c, default: [:]][m] = l
                        result.categoryIndex[c]?[m] = prevIdx * l
                    } else {
                        result.categoryIndex[c]?[m] = prevIdx
                    }
                }
            }

            // Bu ay görülen tüm ürünlerin fiyatını güncelle (yeni ürünler sepete bir sonraki ay girer).
            for id in observed.keys {
                if let p = price(id, m) {
                    estimate[id] = p
                    lastSeen[id] = m
                }
            }
        }

        // Yıllık oran
        let withData = result.monthsWithData
        if months.count >= 13, let lastIdx = result.index[last], let baseIdx = result.index[last.adding(-12)], baseIdx > 0 {
            result.annualRate = lastIdx / baseIdx - 1
            result.isEstimate = false
            result.monthsUsed = 12
            for c in ProductCategory.allCases {
                if let a = result.categoryIndex[c]?[last], let b = result.categoryIndex[c]?[last.adding(-12)], b > 0,
                   result.categoryLinks[c]?.keys.contains(where: { $0 > last.adding(-12) }) == true {
                    result.categoryAnnualRates[c] = a / b - 1
                }
            }
        } else {
            let recent = Array(withData.suffix(3))
            if !recent.isEmpty {
                let product = recent.compactMap { result.links[$0] }.reduce(1, *)
                result.annualRate = pow(product, 12 / Double(recent.count)) - 1
                result.isEstimate = true
                result.monthsUsed = recent.count
                for c in ProductCategory.allCases {
                    let ls = recent.compactMap { result.categoryLinks[c]?[$0] }
                    if !ls.isEmpty {
                        result.categoryAnnualRates[c] = pow(ls.reduce(1, *), 12 / Double(ls.count)) - 1
                    }
                }
            }
        }
        if let lastWithData = withData.last, let l = result.links[lastWithData] {
            result.latestMonthlyRate = l - 1
        }

        // Harcama payları (son 12 ay)
        var catSpend: [ProductCategory: Double] = [:]
        var total = 0.0
        for (id, byMonth) in observed {
            for (mk, e) in byMonth where mk.distance(to: last) < weightWindow {
                catSpend[category[id] ?? .diger, default: 0] += e.spend
                total += e.spend
            }
        }
        if total > 0 { result.categorySpendShare = catSpend.mapValues { $0 / total } }
        return result
    }

    /// Belirli bir dönemle sınırlandırılmış hesap (ör. ücretsiz sürümde son 3 ay).
    static func compute(points: [PricePoint], since start: MonthKey, calendar: Calendar = .turkey) -> InflationResult {
        compute(points: points.filter { MonthKey($0.date, calendar: calendar) >= start }, calendar: calendar)
    }
}

// MARK: - Ürün istatistikleri

struct ProductPriceStats: Sendable {
    var firstDate: Date
    var lastDate: Date
    var firstUnitPrice: Double
    var lastUnitPrice: Double
    var purchaseCount: Int
    var totalSpend: Double
    /// Son 12 ay içindeki ilk alıma göre değişim.
    var change: Double? {
        guard purchaseCount > 1, firstUnitPrice > 0, lastDate > firstDate else { return nil }
        return lastUnitPrice / firstUnitPrice - 1
    }

    static func make(points: [PricePoint], windowMonths: Int = 12, calendar: Calendar = .turkey) -> ProductPriceStats? {
        let sorted = points.filter { $0.baseQuantity > 0 && $0.spend > 0 }.sorted { $0.date < $1.date }
        guard let last = sorted.last else { return nil }
        let lastMonth = MonthKey(last.date, calendar: calendar)
        let window = sorted.filter { MonthKey($0.date, calendar: calendar).distance(to: lastMonth) < windowMonths }
        guard let first = window.first else { return nil }
        return ProductPriceStats(firstDate: first.date, lastDate: last.date,
                                 firstUnitPrice: first.unitPrice, lastUnitPrice: last.unitPrice,
                                 purchaseCount: sorted.count, totalSpend: sorted.reduce(0) { $0 + $1.spend })
    }
}

// MARK: - Gizli zam

struct PackagePurchase: Sendable {
    var productID: UUID
    var date: Date
    var packageSize: Double
    var packagePrice: Double
}

/// Paket küçülüp fiyat aynı kalınca (veya daha az düşünce) oluşan gizli zam.
struct HiddenIncrease: Identifiable, Sendable {
    var id: String { "\(productID)-\(date.timeIntervalSince1970)" }
    var productID: UUID
    var date: Date
    var oldSize: Double
    var newSize: Double
    var oldPackagePrice: Double
    var newPackagePrice: Double

    var packagePriceChange: Double { newPackagePrice / oldPackagePrice - 1 }
    var unitPriceChange: Double { (newPackagePrice / newSize) / (oldPackagePrice / oldSize) - 1 }
    /// Birim fiyat artışının paket fiyatına yansımayan kısmı.
    var hiddenPart: Double { unitPriceChange - max(packagePriceChange, 0) }

    static func detect(in purchases: [PackagePurchase], minShrink: Double = 0.02) -> [HiddenIncrease] {
        var result: [HiddenIncrease] = []
        let grouped = Dictionary(grouping: purchases.filter { $0.packageSize > 0 && $0.packagePrice > 0 }, by: \.productID)
        for (id, list) in grouped {
            let sorted = list.sorted { $0.date < $1.date }
            guard sorted.count > 1 else { continue }
            for i in 1..<sorted.count {
                let old = sorted[i - 1], new = sorted[i]
                guard new.packageSize < old.packageSize * (1 - minShrink) else { continue }
                let item = HiddenIncrease(productID: id, date: new.date, oldSize: old.packageSize, newSize: new.packageSize,
                                          oldPackagePrice: old.packagePrice, newPackagePrice: new.packagePrice)
                if item.unitPriceChange > 0.01 && item.hiddenPart > 0.01 { result.append(item) }
            }
        }
        return result.sorted { $0.date > $1.date }
    }
}
