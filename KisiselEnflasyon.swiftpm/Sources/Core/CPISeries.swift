import Foundation

enum CPIDefaults {
    /// TÜFE dosyası (repo'daki docs/cpi.json). Depo herkese açıkken ham dosya adresi Pages kurulumu
    /// gerektirmez; Pages açıksa ikinci adres yedek olur.
    static let remoteURLs = [
        URL(string: "https://raw.githubusercontent.com/hsnkhvc/Enflasyon/main/docs/cpi.json")!,
        URL(string: "https://hsnkhvc.github.io/Enflasyon/cpi.json")!,
    ]
    static var remoteURL: URL { remoteURLs[0] }

    /// Uygulamayla gelen yedek veri. Güncel değerler uzaktaki JSON'dan alınır.
    /// Kaynak: TCMB Tüketici Fiyatları tablosu (TÜİK). scripts/update_cpi.py --swift ile güncellenir.
    static let bundled: [CPIReference] = [
        CPIReference(month: MonthKey(year: 2024, month: 1), annualGeneral: 64.86, annualFood: 69.71, monthlyGeneral: 6.7, monthlyFood: 5.19),
        CPIReference(month: MonthKey(year: 2024, month: 2), annualGeneral: 67.07, annualFood: 71.12, monthlyGeneral: 4.53, monthlyFood: 8.25),
        CPIReference(month: MonthKey(year: 2024, month: 3), annualGeneral: 68.5, annualFood: 70.41, monthlyGeneral: 3.16, monthlyFood: 3.4),
        CPIReference(month: MonthKey(year: 2024, month: 4), annualGeneral: 69.8, annualFood: 68.5, monthlyGeneral: 3.18, monthlyFood: 2.78),
        CPIReference(month: MonthKey(year: 2024, month: 5), annualGeneral: 75.45, annualFood: 70.14, monthlyGeneral: 3.37, monthlyFood: 1.69),
        CPIReference(month: MonthKey(year: 2024, month: 6), annualGeneral: 71.6, annualFood: 68.08, monthlyGeneral: 1.64, monthlyFood: 1.78),
        CPIReference(month: MonthKey(year: 2024, month: 7), annualGeneral: 61.78, annualFood: 58.91, monthlyGeneral: 3.23, monthlyFood: 1.83),
        CPIReference(month: MonthKey(year: 2024, month: 8), annualGeneral: 51.97, annualFood: 44.88, monthlyGeneral: 2.47, monthlyFood: -1.1),
        CPIReference(month: MonthKey(year: 2024, month: 9), annualGeneral: 49.38, annualFood: 43.72, monthlyGeneral: 2.97, monthlyFood: 2.48),
        CPIReference(month: MonthKey(year: 2024, month: 10), annualGeneral: 48.58, annualFood: 45.28, monthlyGeneral: 2.88, monthlyFood: 4.33),
        CPIReference(month: MonthKey(year: 2024, month: 11), annualGeneral: 47.09, annualFood: 48.57, monthlyGeneral: 2.24, monthlyFood: 5.1),
        CPIReference(month: MonthKey(year: 2024, month: 12), annualGeneral: 44.38, annualFood: 43.58, monthlyGeneral: 1.03, monthlyFood: 1.29),
        CPIReference(month: MonthKey(year: 2025, month: 1), annualGeneral: 42.12, annualFood: 41.76, monthlyGeneral: 5.03, monthlyFood: 3.86),
        CPIReference(month: MonthKey(year: 2025, month: 2), annualGeneral: 39.05, annualFood: 35.11, monthlyGeneral: 2.27, monthlyFood: 3.17),
        CPIReference(month: MonthKey(year: 2025, month: 3), annualGeneral: 38.1, annualFood: 37.12, monthlyGeneral: 2.46, monthlyFood: 4.94),
        CPIReference(month: MonthKey(year: 2025, month: 4), annualGeneral: 37.86, annualFood: 36.09, monthlyGeneral: 3.0, monthlyFood: 2.01),
        CPIReference(month: MonthKey(year: 2025, month: 5), annualGeneral: 35.41, annualFood: 32.87, monthlyGeneral: 1.53, monthlyFood: -0.71),
        CPIReference(month: MonthKey(year: 2025, month: 6), annualGeneral: 35.05, annualFood: 30.2, monthlyGeneral: 1.37, monthlyFood: -0.27),
        CPIReference(month: MonthKey(year: 2025, month: 7), annualGeneral: 33.52, annualFood: 27.95, monthlyGeneral: 2.06, monthlyFood: 0.07),
        CPIReference(month: MonthKey(year: 2025, month: 8), annualGeneral: 32.95, annualFood: 33.28, monthlyGeneral: 2.04, monthlyFood: 3.02),
        CPIReference(month: MonthKey(year: 2025, month: 9), annualGeneral: 33.29, annualFood: 36.06, monthlyGeneral: 3.23, monthlyFood: 4.62),
        CPIReference(month: MonthKey(year: 2025, month: 10), annualGeneral: 32.87, annualFood: 34.87, monthlyGeneral: 2.55, monthlyFood: 3.41),
        CPIReference(month: MonthKey(year: 2025, month: 11), annualGeneral: 31.07, annualFood: 27.44, monthlyGeneral: 0.87, monthlyFood: -0.69),
        CPIReference(month: MonthKey(year: 2025, month: 12), annualGeneral: 30.89, annualFood: 28.31, monthlyGeneral: 0.89, monthlyFood: 1.99),
        CPIReference(month: MonthKey(year: 2026, month: 1), annualGeneral: 30.65, annualFood: 31.69, monthlyGeneral: 4.84, monthlyFood: 6.59),
        CPIReference(month: MonthKey(year: 2026, month: 2), annualGeneral: 31.53, annualFood: 36.44, monthlyGeneral: 2.96, monthlyFood: 6.89),
        CPIReference(month: MonthKey(year: 2026, month: 3), annualGeneral: 30.87, annualFood: 32.36, monthlyGeneral: 1.94, monthlyFood: 1.8),
        CPIReference(month: MonthKey(year: 2026, month: 4), annualGeneral: 32.37, annualFood: 34.55, monthlyGeneral: 4.18, monthlyFood: 3.7),
        CPIReference(month: MonthKey(year: 2026, month: 5), annualGeneral: 32.61, annualFood: 34.86, monthlyGeneral: 1.71, monthlyFood: -0.48),
        CPIReference(month: MonthKey(year: 2026, month: 6), annualGeneral: 32.11, annualFood: 35.45, monthlyGeneral: 0.99, monthlyFood: 0.17),
        CPIReference(month: MonthKey(year: 2026, month: 7), annualGeneral: 31.75, annualFood: 37.53, monthlyGeneral: 1.78, monthlyFood: 1.61),
        CPIReference(month: MonthKey(year: 2026, month: 8), annualGeneral: 31.51, annualFood: 33.79, monthlyGeneral: 1.84, monthlyFood: 0.22),
        CPIReference(month: MonthKey(year: 2026, month: 9), annualGeneral: 29.73, annualFood: 27.62, monthlyGeneral: 1.84, monthlyFood: -0.2),
        CPIReference(month: MonthKey(year: 2026, month: 10), annualGeneral: 29.77, annualFood: 27.73, monthlyGeneral: 2.58, monthlyFood: 3.5),
        CPIReference(month: MonthKey(year: 2026, month: 11), annualGeneral: 30.08, annualFood: 31.5, monthlyGeneral: 1.11, monthlyFood: 2.24),
    ]
}

/// Kişisel enflasyonun karşılaştırıldığı TÜFE serisi.
enum CPIBasis: String, Sendable, CaseIterable {
    /// Gıda ve alkolsüz içecekler: market sepetine en yakın ana grup.
    case food
    /// Genel TÜFE: kira, ulaşım, eğitim gibi market dışı kalemleri de içerir.
    case general

    var isFood: Bool { self == .food }

    /// Grafik ve kartlardaki kısa ad.
    var shortTitle: String { isFood ? "Gıda TÜFE" : "TÜFE" }

    /// Açıklama metinlerindeki ad.
    var title: String { isFood ? "Gıda TÜFE'si" : "Genel TÜFE" }

    /// "… göre" kalıbı için yönelme hâli.
    var dativeTitle: String { isFood ? "Gıda TÜFE'sine" : "Genel TÜFE'ye" }
}

/// TÜFE verisi üzerinde aylık/yıllık sorgular.
struct CPISeries: Sendable {
    let references: [CPIReference]

    init(_ references: [CPIReference]) {
        self.references = references.sorted { $0.month < $1.month }
    }

    var latest: CPIReference? { references.last }

    /// Verilen aya en yakın (o ay veya öncesi; yoksa en eski) kayıt.
    func reference(atOrBefore month: MonthKey) -> CPIReference? {
        references.last(where: { $0.month <= month }) ?? references.first
    }

    /// Aylık TÜFE oranı (kesir). Aylık veri yoksa yıllık orandan türetilir.
    /// Gıda serisinde gıda verisi yoksa nil döner; genel TÜFE ile karıştırılmaz.
    func monthlyRate(for month: MonthKey, food: Bool = false) -> Double? {
        if let exact = references.first(where: { $0.month == month }) {
            if food, let mf = exact.monthlyFood { return mf / 100 }
            if !food, let mg = exact.monthlyGeneral { return mg / 100 }
        }
        if food {
            guard let annual = references.first(where: { $0.month == month })?.annualFood else { return nil }
            return pow(1 + annual / 100, 1.0 / 12.0) - 1
        }
        guard let ref = reference(atOrBefore: month) ?? references.first(where: { $0.month > month }) else { return nil }
        return pow(1 + ref.annualGeneral / 100, 1.0 / 12.0) - 1
    }

    func monthlyRate(for month: MonthKey, basis: CPIBasis) -> Double? {
        monthlyRate(for: month, food: basis.isFood)
    }

    /// Grafiklerde kullanılacak seri: verilen ayların hepsinde gıda verisi varsa gıda, yoksa genel TÜFE
    /// (seri ay ay değişmesin diye).
    func basis(covering months: [MonthKey]) -> CPIBasis {
        guard !months.isEmpty else { return .general }
        return months.allSatisfy({ monthlyRate(for: $0, food: true) != nil }) ? .food : .general
    }

    /// Kişisel sonuçla karşılaştırılacak seri: gerekli ayların hepsinde gıda verisi varsa gıda TÜFE'si,
    /// yoksa genel TÜFE. Market sepeti genel TÜFE'deki kira, ulaşım gibi kalemleri içermediği için
    /// mümkün olduğunda gıda serisi kullanılır.
    func preferredBasis(for personal: InflationResult) -> CPIBasis {
        guard let last = personal.latestMonth else {
            return latest?.annualFood != nil ? .food : .general
        }
        if !personal.isEstimate {
            return reference(atOrBefore: last)?.annualFood != nil ? .food : .general
        }
        let months = personal.monthsWithData.suffix(max(personal.monthsUsed, 1))
        guard !months.isEmpty else { return .general }
        return months.allSatisfy({ monthlyRate(for: $0, food: true) != nil }) ? .food : .general
    }

    /// İki ay arasındaki birikimli TÜFE değişimi (start'tan sonraki aylardan end dahil).
    func cumulativeChange(from start: MonthKey, to end: MonthKey, basis: CPIBasis) -> Double? {
        cumulativeChange(from: start, to: end, food: basis.isFood)
    }

    func cumulativeChange(from start: MonthKey, to end: MonthKey, food: Bool = false) -> Double? {
        guard start < end, !references.isEmpty else { return start == end ? 0 : nil }
        var product = 1.0
        for m in MonthKey.range(from: start.adding(1), through: end) {
            guard let r = monthlyRate(for: m, food: food) else { return nil }
            product *= 1 + r
        }
        return product - 1
    }

    /// Kişisel oranla aynı dönemin yıllık TÜFE'si (kesir), `preferredBasis` serisinden.
    func comparableAnnual(for personal: InflationResult) -> Double? {
        comparableAnnual(for: personal, food: preferredBasis(for: personal).isFood)
    }

    /// Kişisel oranla aynı dönemin yıllık TÜFE'si (kesir). Gıda verisi yoksa nil döner.
    func comparableAnnual(for personal: InflationResult, food: Bool) -> Double? {
        guard let last = personal.latestMonth else {
            guard let ref = latest else { return nil }
            return food ? ref.annualFood.map { $0 / 100 } : ref.annualGeneral / 100
        }
        if !personal.isEstimate {
            guard let ref = reference(atOrBefore: last) else { return nil }
            return food ? ref.annualFood.map { $0 / 100 } : ref.annualGeneral / 100
        }
        // Tahmin modunda: aynı son aylardaki TÜFE değişimi yıllığa çevrilir.
        let months = personal.monthsWithData.suffix(max(personal.monthsUsed, 1))
        let rates = months.compactMap { monthlyRate(for: $0, food: food) }
        guard !rates.isEmpty, rates.count == months.count else { return nil }
        let product = rates.reduce(1.0) { $0 * (1 + $1) }
        return pow(product, 12 / Double(rates.count)) - 1
    }
}
