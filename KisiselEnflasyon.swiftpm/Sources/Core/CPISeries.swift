import Foundation

enum CPIDefaults {
    /// GitHub Pages'te yayınlanan TÜFE dosyası (repo'daki docs/cpi.json).
    static let remoteURL = URL(string: "https://hsnkhvc.github.io/enflasyon/cpi.json")!

    /// Uygulamayla gelen yedek veri. Güncel değerler uzaktaki JSON'dan alınır.
    /// Kaynak: TCMB/TÜİK. Yayından önce TCMB tablosundan kontrol edin.
    static let bundled: [CPIReference] = [
        CPIReference(month: MonthKey(year: 2026, month: 9), annualGeneral: 29.73,
                     annualFood: nil, monthlyGeneral: nil, monthlyFood: nil),
    ]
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

    /// Aylık genel TÜFE oranı (kesir). Aylık veri yoksa yıllık orandan türetilir.
    func monthlyRate(for month: MonthKey, food: Bool = false) -> Double? {
        if let exact = references.first(where: { $0.month == month }) {
            if food, let mf = exact.monthlyFood { return mf / 100 }
            if !food, let mg = exact.monthlyGeneral { return mg / 100 }
        }
        guard let ref = reference(atOrBefore: month) ?? references.first(where: { $0.month > month }) else { return nil }
        let annual = (food ? ref.annualFood : nil) ?? ref.annualGeneral
        return pow(1 + annual / 100, 1.0 / 12.0) - 1
    }

    /// İki ay arasındaki birikimli TÜFE değişimi (start'tan sonraki aylardan end dahil).
    func cumulativeChange(from start: MonthKey, to end: MonthKey, food: Bool = false) -> Double? {
        guard start < end, !references.isEmpty else { return start == end ? 0 : nil }
        var product = 1.0
        for m in MonthKey.range(from: start.adding(1), through: end) {
            guard let r = monthlyRate(for: m, food: food) else { return nil }
            product *= 1 + r
        }
        return product - 1
    }

    /// Kişisel oranla aynı dönemin yıllık TÜFE'si (kesir).
    func comparableAnnual(for personal: InflationResult, food: Bool = false) -> Double? {
        guard let last = personal.latestMonth else { return latest.map { $0.annualGeneral / 100 } }
        if !personal.isEstimate, let ref = reference(atOrBefore: last) {
            return ((food ? ref.annualFood : nil) ?? ref.annualGeneral) / 100
        }
        // Tahmin modunda: aynı son aylardaki TÜFE değişimi yıllığa çevrilir.
        let months = personal.monthsWithData.suffix(max(personal.monthsUsed, 1))
        let rates = months.compactMap { monthlyRate(for: $0, food: food) }
        guard !rates.isEmpty else { return nil }
        let product = rates.reduce(1.0) { $0 * (1 + $1) }
        return pow(product, 12 / Double(rates.count)) - 1
    }
}
