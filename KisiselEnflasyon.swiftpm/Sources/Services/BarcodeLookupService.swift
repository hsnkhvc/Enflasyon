import Foundation

/// Barkodun ürün adını Open Food Facts'ten sorgular. Hata ya da kayıt yoksa nil döner.
enum BarcodeLookupService {
    static func lookup(_ barcode: String) async -> BarcodeInfo? {
        guard let url = OpenFoodFacts.url(for: barcode) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("KisiselEnflasyon/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return OpenFoodFacts.parse(data)
    }
}
