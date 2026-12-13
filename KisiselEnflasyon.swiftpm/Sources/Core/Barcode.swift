import Foundation

/// Ürün barkodları (EAN-13, EAN-8, UPC-A, ITF-14).
enum Barcode {
    /// Boşluk ve tireleri atar; geçerli uzunlukta ve kontrol hanesi doğruysa barkodu döner.
    /// UPC-A (12 hane) başına 0 eklenerek EAN-13'e çevrilir; böylece aynı ürün tek biçimde saklanır.
    static func normalize(_ raw: String) -> String? {
        let digits = raw.filter { !$0.isWhitespace && $0 != "-" }
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let code = digits.count == 12 ? "0" + digits : digits
        guard [8, 13, 14].contains(code.count), hasValidCheckDigit(code) else { return nil }
        return code
    }

    /// GS1 kontrol hanesi: sağdan başlayarak tek konumlar 3, çift konumlar 1 ile çarpılır.
    static func hasValidCheckDigit(_ code: String) -> Bool {
        let values = code.compactMap { $0.wholeNumberValue }
        guard values.count == code.count, let check = values.last else { return false }
        var sum = 0
        for (i, v) in values.dropLast().reversed().enumerated() {
            sum += i % 2 == 0 ? v * 3 : v
        }
        return (10 - sum % 10) % 10 == check
    }
}

/// Ticaret Bakanlığı'nın Market Fiyatı sitesine yönlendirme.
/// Uygulama bu siteden veri çekmez; yalnızca kullanıcının aramasını Safari'de açar.
enum MarketFiyati {
    static let home = URL(string: "https://marketfiyati.org.tr")!

    /// Fişteki kısaltmalardan arındırılmış bir ürün adıyla arama sayfası.
    static func searchURL(for name: String) -> URL {
        let query = searchQuery(for: name)
        guard !query.isEmpty else { return home }
        var c = URLComponents(string: "https://marketfiyati.org.tr/ara")!
        c.queryItems = [URLQueryItem(name: "q", value: query)]
        return c.url ?? home
    }

    /// Paket büyüklüğü ve sayı gibi aramayı daraltan parçaları atar: "SÜT 1 LT TAM YAĞLI" → "süt tam yağlı".
    static func searchQuery(for name: String) -> String {
        let words = name
            .lowercased(with: Locale(identifier: "tr_TR"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        let units: Set<String> = ["g", "gr", "kg", "ml", "l", "lt", "cl", "adet", "ad", "x", "li", "lı", "lu", "lü"]
        let kept = words.filter { w in
            !units.contains(w) && !w.allSatisfy(\.isNumber) && !(w.first?.isNumber ?? false)
        }
        return kept.prefix(5).joined(separator: " ")
    }
}

extension Ledger {
    func product(barcode: String) -> TrackedProduct? {
        guard let code = Barcode.normalize(barcode) else { return nil }
        return products.first { $0.barcode == code }
    }

    /// Barkodu ürüne bağlar. Aynı barkod başka bir üründeyse oradan kaldırılır (bir barkod tek ürüne aittir).
    @discardableResult
    mutating func assignBarcode(_ raw: String?, to productID: UUID) -> Bool {
        let code = raw.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Barcode.normalize($0) }
        if let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty, code == nil { return false }
        guard let i = products.firstIndex(where: { $0.id == productID }) else { return false }
        if let code {
            for j in products.indices where j != i && products[j].barcode == code { products[j].barcode = nil }
        }
        products[i].barcode = code
        return true
    }
}
