import Foundation

/// Onay ekranında düzenlenen fiş satırı.
struct LineDraft: Identifiable, Hashable, Sendable {
    enum MatchKind: Hashable, Sendable {
        case remembered, suggested, new
    }

    var id = UUID()
    var rawText: String
    /// Yeni ürün oluşturulacaksa adı; eşleşmede mevcut ürünün adı.
    var name: String
    var productID: UUID?
    var matchKind: MatchKind
    var category: ProductCategory
    var unit: UnitKind
    var packageSize: Double
    var isWeighed: Bool
    var quantity: Double
    var totalPrice: Double
    var include = true
    /// Fişteki miktar × birim fiyat satır tutarıyla uyuşmadı; okuma hatası olabilir.
    var priceMismatch = false

    var baseQuantity: Double { quantity * (isWeighed ? 1 : packageSize) }
    var unitPrice: Double? { baseQuantity > 0 && totalPrice > 0 ? totalPrice / baseQuantity : nil }

    static func empty() -> LineDraft {
        LineDraft(rawText: "", name: "", productID: nil, matchKind: .new, category: .gida, unit: .adet,
                  packageSize: 1, isWeighed: false, quantity: 1, totalPrice: 0)
    }

    /// Satırı mevcut bir ürüne bağlar.
    mutating func link(to product: TrackedProduct?) {
        guard let product else {
            productID = nil
            matchKind = .new
            if name.isEmpty { name = TextNormalizer.displayName(rawText) }
            return
        }
        productID = product.id
        matchKind = .remembered
        name = product.name
        category = product.category
        isWeighed = product.isWeighed
        if unit != product.unit || isWeighed { packageSize = product.packageSize }
        unit = product.unit
    }
}

struct ReceiptDraft: Hashable, Sendable {
    var date: Date
    var market: String
    var total: Double?
    var lines: [LineDraft]
    var ocrLines: [String] = []
    /// Ürün olarak alınmayan tutar satırları; kullanıcı isterse ürün olarak ekler.
    var skipped: [SkippedLine] = []
    var imageData: Data?
    var isManual: Bool

    var includedTotal: Double { lines.filter(\.include).reduce(0) { $0 + $1.totalPrice } }

    var canSave: Bool {
        !market.trimmingCharacters(in: .whitespaces).isEmpty
            && lines.contains { $0.include && $0.totalPrice > 0 && !$0.displayName.isEmpty }
    }

    /// Okunan toplam ile satır toplamı arasında belirgin fark var mı?
    var totalMismatch: Double? {
        guard let total, total > 0 else { return nil }
        let diff = total - includedTotal
        return abs(diff) > max(0.5, total * 0.01) ? diff : nil
    }

    static func manual(date: Date = Date(), market: String = "Pazar") -> ReceiptDraft {
        ReceiptDraft(date: date, market: market, total: nil, lines: [.empty()], isManual: true)
    }

    static func make(from parsed: ParsedReceipt, ocrLines: [String], products: [TrackedProduct],
                     aliases: [ProductAlias], now: Date = Date()) -> ReceiptDraft {
        let market = parsed.market ?? ""
        let matcher = ProductMatcher(products: products, aliases: aliases)
        let lines = parsed.items.map { item in
            line(for: item, market: parsed.market, matcher: matcher, products: products)
        }
        var date = parsed.date ?? now
        if date > now.addingTimeInterval(86_400) { date = now }
        return ReceiptDraft(date: date, market: market, total: parsed.total, lines: lines,
                            ocrLines: ocrLines,
                            skipped: ReceiptParser.skippedLines(rawLines: ocrLines, parsed: parsed),
                            imageData: nil, isManual: false)
    }

    static func line(for item: ParsedItem, market: String?, matcher: ProductMatcher, products: [TrackedProduct]) -> LineDraft {
        var draft = baseLine(for: item, market: market, matcher: matcher, products: products)
        draft.priceMismatch = item.priceMismatch
        return draft
    }

    private static func baseLine(for item: ParsedItem, market: String?, matcher: ProductMatcher, products: [TrackedProduct]) -> LineDraft {
        let raw = item.rawText
        let size = SizeParser.parse(raw)
        let match = matcher.match(rawText: raw, market: market)
        if let id = match.productID, let p = products.first(where: { $0.id == id }) {
            var packageSize = p.packageSize
            if !p.isWeighed, let s = size, s.unit == p.unit { packageSize = s.amount }
            let kind: LineDraft.MatchKind
            if case .remembered = match { kind = .remembered } else { kind = .suggested }
            return LineDraft(rawText: raw, name: p.name, productID: p.id, matchKind: kind, category: p.category,
                             unit: p.unit, packageSize: packageSize, isWeighed: p.isWeighed,
                             quantity: item.quantity, totalPrice: item.totalPrice)
        }
        let folded = TextNormalizer.fold(raw)
        let weighed = item.isWeighed || (size == nil && (folded.hasSuffix(" KG") || folded.contains(" KG ")))
        return LineDraft(rawText: raw, name: TextNormalizer.displayName(raw), productID: nil, matchKind: .new,
                         category: CategoryGuesser.guess(raw),
                         unit: weighed ? .kg : (size?.unit ?? .adet),
                         packageSize: weighed ? 1 : (size?.amount ?? 1),
                         isWeighed: weighed, quantity: item.quantity, totalPrice: item.totalPrice)
    }
}

extension LineDraft {
    var displayName: String {
        let n = name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? TextNormalizer.displayName(rawText) : n
    }
}
