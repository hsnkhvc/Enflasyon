import Foundation

enum MatchResult: Equatable, Sendable {
    /// Daha önce kullanıcının onayladığı eşleşme.
    case remembered(UUID)
    /// Benzer bir ürün bulundu, kullanıcı onaylamalı.
    case suggested(UUID, score: Double)
    case none

    var productID: UUID? {
        switch self {
        case .remembered(let id), .suggested(let id, _): return id
        case .none: return nil
        }
    }
}

/// "SUT 1L PINAR" ile "PINAR SÜT 1 LT" gibi farklı yazımları aynı ürüne bağlar.
struct ProductMatcher {
    var products: [TrackedProduct]
    var aliases: [ProductAlias]
    var suggestionThreshold = 0.55

    func match(rawText: String, market: String?) -> MatchResult {
        let key = TextNormalizer.aliasKey(rawText)
        let known = Set(products.map(\.id))
        if let alias = aliases.first(where: { $0.normalizedText == key && $0.market == market && known.contains($0.productID) })
            ?? aliases.first(where: { $0.normalizedText == key && known.contains($0.productID) }) {
            return .remembered(alias.productID)
        }

        let rawTokens = TextNormalizer.tokens(rawText)
        guard !rawTokens.isEmpty else { return .none }
        let rawSize = SizeParser.parse(rawText)

        var best: (UUID, Double)?
        for product in products {
            var score = ProductMatcher.similarity(rawTokens, TextNormalizer.tokens(product.name))
            // Boyut uyuşmazlığı farklı ürün demektir (500 g ≠ 1 kg); yine de gizli zamı yakalamak için
            // küçük farklara izin verilir.
            if let size = rawSize, !product.isWeighed {
                if size.unit != product.unit {
                    score *= 0.5
                } else {
                    let ratio = size.amount / max(product.packageSize, 0.0001)
                    if ratio < 0.75 || ratio > 1.34 { score *= 0.4 }
                }
            }
            if score > (best?.1 ?? 0) { best = (product.id, score) }
        }
        if let best, best.1 >= suggestionThreshold {
            return .suggested(best.0, score: best.1)
        }
        return .none
    }

    /// Kelime kümesi benzerliği ile harf ikilisi benzerliğinin karışımı (yazım hatalarına dayanıklı).
    static func similarity(_ a: [String], _ b: [String]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let setA = Set(a), setB = Set(b)
        let jaccard = Double(setA.intersection(setB).count) / Double(setA.union(setB).count)
        let dice = diceCoefficient(a.sorted().joined(separator: " "), b.sorted().joined(separator: " "))
        // Kelime bazında en iyi eşleşmelerin ortalaması: "YOGURT" ~ "YOGRT"
        let fuzzy = a.map { wa in b.map { wordSimilarity(wa, $0) }.max() ?? 0 }.reduce(0, +) / Double(a.count)
        let fuzzyBack = b.map { wb in a.map { wordSimilarity(wb, $0) }.max() ?? 0 }.reduce(0, +) / Double(b.count)
        return 0.35 * jaccard + 0.25 * dice + 0.4 * min(fuzzy, fuzzyBack)
    }

    /// Fiş kısaltmaları genelde sesli harf atar: "PYNR" → "PEYNIR". Kısa kelimenin harfleri uzun kelimede
    /// aynı sırayla ve aynı baş harfle geçiyorsa kısaltma sayılır.
    static func wordSimilarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        let dice = diceCoefficient(a, b)
        let (short, long) = a.count <= b.count ? (a, b) : (b, a)
        guard short.count >= 3, short.first == long.first else { return dice }
        var it = long.makeIterator()
        var matched = 0
        outer: for ch in short {
            while let next = it.next() {
                if next == ch { matched += 1; continue outer }
            }
            break
        }
        return matched == short.count ? max(dice, 0.8) : dice
    }

    static func diceCoefficient(_ a: String, _ b: String) -> Double {
        let ba = bigrams(a), bb = bigrams(b)
        guard !ba.isEmpty, !bb.isEmpty else { return a == b ? 1 : 0 }
        var counts: [String: Int] = [:]
        for g in ba { counts[g, default: 0] += 1 }
        var overlap = 0
        for g in bb where (counts[g] ?? 0) > 0 {
            overlap += 1
            counts[g]! -= 1
        }
        return 2 * Double(overlap) / Double(ba.count + bb.count)
    }

    private static func bigrams(_ s: String) -> [String] {
        let chars = Array(s)
        guard chars.count > 1 else { return [] }
        return (0..<(chars.count - 1)).map { String(chars[$0...$0 + 1]) }
    }
}
