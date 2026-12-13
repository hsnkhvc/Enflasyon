import Foundation

/// Barkoddan bulunan ürün bilgisi.
struct BarcodeInfo: Equatable, Sendable {
    var name: String
    var brand: String?
    var quantityText: String?
    var size: SizeParser.Size?

    /// "Pınar Süt 1 L" gibi tek satırlık ad.
    var title: String {
        var parts = [name]
        if let q = quantityText, !q.isEmpty, !TextNormalizer.fold(name).contains(TextNormalizer.fold(q)) { parts.append(q) }
        return parts.joined(separator: " ")
    }
}

/// Open Food Facts (açık, ücretsiz ürün veritabanı) yanıtını çözer. Sorgu telefondan yapılır;
/// gönderilen tek şey barkod numarasıdır.
enum OpenFoodFacts {
    static func url(for barcode: String) -> URL? {
        var c = URLComponents(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json")
        c?.queryItems = [URLQueryItem(name: "fields", value: "product_name,product_name_tr,brands,quantity")]
        return c?.url
    }

    /// Bulunduysa bilgi; veritabanında yoksa ya da adı boşsa nil.
    static func parse(_ data: Data) -> BarcodeInfo? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["status"] as? Int ?? 0) == 1,
              let product = root["product"] as? [String: Any] else { return nil }
        func text(_ key: String) -> String? {
            guard let s = (product[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
            return s
        }
        guard var name = text("product_name_tr") ?? text("product_name") else { return nil }
        let brand = text("brands")?.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) }
        if let brand, !brand.isEmpty, !TextNormalizer.fold(name).contains(TextNormalizer.fold(brand)) {
            name = "\(brand) \(name)"
        }
        let quantity = text("quantity")
        return BarcodeInfo(name: name, brand: brand, quantityText: quantity,
                           size: quantity.flatMap { SizeParser.parse($0) })
    }
}
