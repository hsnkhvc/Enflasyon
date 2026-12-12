import Foundation

/// Uygulamanın tüm verisi. Diske tek bir JSON dosyası olarak yazılır.
struct Ledger: Codable, Sendable {
    var version = 1
    var receipts: [Receipt] = []
    var products: [TrackedProduct] = []
    var aliases: [ProductAlias] = []
    var cpi: [CPIReference] = CPIDefaults.bundled
    var cpiUpdatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case version, receipts, products, aliases, cpi, cpiUpdatedAt
    }

    var isEmpty: Bool { receipts.isEmpty }

    func product(_ id: UUID?) -> TrackedProduct? {
        guard let id else { return nil }
        return products.first { $0.id == id }
    }

    var cpiSeries: CPISeries { CPISeries(cpi) }

    // MARK: Sorgular

    func pricePoints(productID: UUID? = nil) -> [PricePoint] {
        let byID = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var result: [PricePoint] = []
        for receipt in receipts {
            for line in receipt.lines {
                guard let id = line.productID, productID == nil || id == productID, let p = byID[id],
                      line.baseQuantity > 0, line.totalPrice > 0 else { continue }
                result.append(PricePoint(productID: id, category: p.category, date: receipt.date,
                                         spend: line.totalPrice, baseQuantity: line.baseQuantity))
            }
        }
        return result
    }

    func purchases(of productID: UUID) -> [(receipt: Receipt, line: ReceiptLine)] {
        receipts.flatMap { r in r.lines.filter { $0.productID == productID }.map { (r, $0) } }
            .sorted { $0.receipt.date > $1.receipt.date }
    }

    func packagePurchases() -> [PackagePurchase] {
        let weighed = Set(products.filter(\.isWeighed).map(\.id))
        return receipts.flatMap { r in
            r.lines.compactMap { l -> PackagePurchase? in
                guard let id = l.productID, !weighed.contains(id), let price = l.packagePrice else { return nil }
                return PackagePurchase(productID: id, date: r.date, packageSize: l.packageSize, packagePrice: price)
            }
        }
    }

    /// En sık kullanılan marketler.
    var markets: [String] {
        var counts: [String: Int] = [:]
        for r in receipts where !r.market.isEmpty { counts[r.market, default: 0] += 1 }
        let known = ReceiptParser.knownMarkets.map(\.name) + ["Pazar", "Fırın", "Manav", "Kasap"]
        let used = counts.sorted { $0.value > $1.value }.map(\.key)
        return used + known.filter { !used.contains($0) }
    }

    // MARK: Değişiklikler

    @discardableResult
    mutating func commit(_ draft: ReceiptDraft, imageFileName: String? = nil) -> Receipt {
        let market = draft.market.trimmingCharacters(in: .whitespaces)
        var lines: [ReceiptLine] = []
        for l in draft.lines where l.include && l.totalPrice > 0 && l.quantity > 0 {
            var productID = l.productID
            let size = l.isWeighed ? 1 : max(l.packageSize, 0.000_001)
            if let id = productID, let index = products.firstIndex(where: { $0.id == id }) {
                // Paket büyüklüğü değiştiyse (gizli zam) ürünün güncel boyutu da güncellenir.
                if !products[index].isWeighed, products[index].unit == l.unit,
                   abs(products[index].packageSize - size) > 1e-9,
                   draft.date >= (lastPurchaseDate(of: id) ?? .distantPast) {
                    products[index].packageSize = size
                }
            } else {
                let p = TrackedProduct(name: l.displayName, category: l.category, unit: l.unit,
                                       packageSize: size, isWeighed: l.isWeighed)
                products.append(p)
                productID = p.id
            }
            let raw = l.rawText.isEmpty ? l.displayName : l.rawText
            let key = TextNormalizer.aliasKey(raw)
            if let productID, !key.isEmpty {
                aliases.removeAll { $0.normalizedText == key && $0.market == (market.isEmpty ? nil : market) }
                aliases.append(ProductAlias(normalizedText: key, market: market.isEmpty ? nil : market, productID: productID))
            }
            lines.append(ReceiptLine(rawText: raw, quantity: l.quantity, packageSize: size, unit: l.unit,
                                     totalPrice: l.totalPrice, productID: productID))
        }
        let receipt = Receipt(date: draft.date, market: market, total: draft.total ?? lines.reduce(0) { $0 + $1.totalPrice },
                              lines: lines, imageFileName: imageFileName, isManual: draft.isManual)
        receipts.append(receipt)
        receipts.sort { $0.date > $1.date }
        return receipt
    }

    func lastPurchaseDate(of productID: UUID) -> Date? {
        receipts.filter { $0.lines.contains { $0.productID == productID } }.map(\.date).max()
    }

    mutating func deleteReceipt(_ id: UUID) {
        receipts.removeAll { $0.id == id }
    }

    mutating func update(_ product: TrackedProduct) {
        guard let i = products.firstIndex(where: { $0.id == product.id }) else { return }
        let old = products[i]
        products[i] = product
        // Birim değiştiyse geçmiş satırların birimi de güncellenir.
        if old.unit != product.unit || old.isWeighed != product.isWeighed {
            for r in receipts.indices {
                for l in receipts[r].lines.indices where receipts[r].lines[l].productID == product.id {
                    receipts[r].lines[l].unit = product.unit
                    if product.isWeighed { receipts[r].lines[l].packageSize = 1 }
                }
            }
        }
    }

    mutating func deleteProduct(_ id: UUID) {
        products.removeAll { $0.id == id }
        aliases.removeAll { $0.productID == id }
        for r in receipts.indices {
            for l in receipts[r].lines.indices where receipts[r].lines[l].productID == id {
                receipts[r].lines[l].productID = nil
            }
        }
    }

    /// İki ürünü birleştirir: kaynak ürünün tüm alımları ve eşleşmeleri hedefe taşınır.
    mutating func merge(_ source: UUID, into target: UUID) {
        guard source != target, product(target) != nil else { return }
        for r in receipts.indices {
            for l in receipts[r].lines.indices where receipts[r].lines[l].productID == source {
                receipts[r].lines[l].productID = target
            }
        }
        for a in aliases.indices where aliases[a].productID == source {
            aliases[a].productID = target
        }
        products.removeAll { $0.id == source }
    }

    mutating func mergeCPI(_ refs: [CPIReference], at date: Date = Date()) {
        var byMonth = Dictionary(cpi.map { ($0.month, $0) }, uniquingKeysWith: { _, b in b })
        for r in refs { byMonth[r.month] = r }
        cpi = byMonth.values.sorted { $0.month < $1.month }
        cpiUpdatedAt = date
    }
}

// MARK: - Dosyadan okuma

extension Ledger {
    /// Eksik alanlar varsayılan değerle doldurulur; böylece yeni sürümde eklenen bir alan
    /// eski dosyanın okunmasını engellemez.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        receipts = try c.decodeIfPresent([Receipt].self, forKey: .receipts) ?? []
        products = try c.decodeIfPresent([TrackedProduct].self, forKey: .products) ?? []
        aliases = try c.decodeIfPresent([ProductAlias].self, forKey: .aliases) ?? []
        cpi = try c.decodeIfPresent([CPIReference].self, forKey: .cpi) ?? CPIDefaults.bundled
        cpiUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .cpiUpdatedAt)
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    /// Diskteki veriyi okur. Okunamazsa hata fırlatır; çağıran taraf dosyayı yedeklemeden
    /// üzerine yazmamalıdır.
    static func decode(_ data: Data) throws -> Ledger {
        try makeDecoder().decode(Ledger.self, from: data)
    }
}
