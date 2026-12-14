import Foundation

/// Fişteki bir ürünün, aynı üründen bir önceki alıma göre birim fiyat artışı.
struct PriceRise: Identifiable, Sendable {
    var id: UUID
    var name: String
    var unit: UnitKind
    var previousUnitPrice: Double
    var newUnitPrice: Double
    /// 0.15 = %15 pahalı.
    var change: Double
}

enum PriceRiseDetector {
    /// Fişteki ürünlerden, bir önceki alımına göre `threshold` ve üzeri pahalılaşanlar (en çoktan aza, en fazla 5).
    /// Önceki alım: aynı üründen bu fişten önceki en yakın tarihli fiş satırı.
    static func rises(in receipt: Receipt, ledger: Ledger, threshold: Double = 0.10) -> [PriceRise] {
        let others = ledger.receipts.filter { $0.id != receipt.id && $0.date < receipt.date }
        var result: [PriceRise] = []
        var seen = Set<UUID>()
        for line in receipt.lines {
            guard let id = line.productID, !seen.contains(id), let new = line.unitPrice, new > 0,
                  let product = ledger.product(id) else { continue }
            let previous = others
                .compactMap { r -> (Date, Double)? in
                    guard let unit = r.lines.last(where: { $0.productID == id })?.unitPrice, unit > 0 else { return nil }
                    return (r.date, unit)
                }
                .max { $0.0 < $1.0 }
            guard let previous else { continue }
            seen.insert(id)
            let change = new / previous.1 - 1
            if change >= threshold {
                result.append(PriceRise(id: id, name: product.name, unit: product.unit,
                                        previousUnitPrice: previous.1, newUnitPrice: new, change: change))
            }
        }
        return result.sorted { $0.change > $1.change }.prefix(5).map { $0 }
    }
}

/// Fişteki bir ürünün birim fiyatı, kullanıcının koyduğu hedefe ulaştı.
struct PriceTargetHit: Identifiable, Sendable {
    var id: UUID
    var name: String
    var unit: UnitKind
    var target: Double
    var unitPrice: Double
}

enum PriceTargetDetector {
    static func hits(in receipt: Receipt, ledger: Ledger) -> [PriceTargetHit] {
        var seen = Set<UUID>()
        var result: [PriceTargetHit] = []
        for line in receipt.lines {
            guard let id = line.productID, !seen.contains(id), let price = line.unitPrice, price > 0,
                  let product = ledger.product(id), let target = product.targetUnitPrice, target > 0,
                  price <= target else { continue }
            seen.insert(id)
            result.append(PriceTargetHit(id: id, name: product.name, unit: product.unit, target: target, unitPrice: price))
        }
        return result
    }
}
