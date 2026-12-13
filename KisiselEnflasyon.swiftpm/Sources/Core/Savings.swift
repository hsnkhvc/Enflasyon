import Foundation

// MARK: - Birikim takibi

enum SavingsAsset: String, Codable, CaseIterable, Identifiable, Sendable {
    case gramGold, gold22, quarter, half, full, republic
    case usd, eur, gbp, chf
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gramGold: return "Gram altın (24 ayar)"
        case .gold22: return "22 ayar altın (gram)"
        case .quarter: return "Çeyrek altın"
        case .half: return "Yarım altın"
        case .full: return "Tam altın"
        case .republic: return "Cumhuriyet altını"
        case .usd: return "Dolar"
        case .eur: return "Euro"
        case .gbp: return "Sterlin"
        case .chf: return "İsviçre frangı"
        case .other: return "Diğer"
        }
    }

    var unitLabel: String {
        switch self {
        case .gramGold, .gold22: return "gram"
        case .quarter, .half, .full, .republic: return "adet"
        case .usd: return "$"
        case .eur: return "€"
        case .gbp: return "£"
        case .chf: return "CHF"
        case .other: return "birim"
        }
    }

    var symbol: String {
        switch self {
        case .gramGold, .gold22, .quarter, .half, .full, .republic: return "circle.hexagongrid.fill"
        case .usd: return "dollarsign.circle"
        case .eur: return "eurosign.circle"
        case .gbp: return "sterlingsign.circle"
        case .chf: return "francsign.circle"
        case .other: return "banknote"
        }
    }

    var isGold: Bool { fineGoldGrams != nil }

    /// Birimdeki saf (24 ayar) altın miktarı. Ziynet altınlarında piyasa fiyatı işçilik nedeniyle biraz farklıdır.
    var fineGoldGrams: Double? {
        switch self {
        case .gramGold: return 1
        case .gold22: return 0.916
        case .quarter: return 1.6038
        case .half: return 3.2076
        case .full: return 6.4152
        case .republic: return 6.6147
        default: return nil
        }
    }

    /// TCMB döviz kodu.
    var currencyCode: String? {
        switch self {
        case .usd: return "USD"
        case .eur: return "EUR"
        case .gbp: return "GBP"
        case .chf: return "CHF"
        default: return nil
        }
    }
}

struct SavingsHolding: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var asset: SavingsAsset
    /// "Diğer" için kullanıcının verdiği ad (ör. "Hisse fonu").
    var name: String
    var quantity: Decimal
    /// Alışta birim başına ödenen TL.
    var unitCost: Decimal
    var date: Date
    var note: String

    init(id: UUID = UUID(), asset: SavingsAsset, name: String = "", quantity: Decimal, unitCost: Decimal, date: Date, note: String = "") {
        self.id = id
        self.asset = asset
        self.name = name
        self.quantity = quantity
        self.unitCost = unitCost
        self.date = date
        self.note = note
    }

    var displayName: String { asset == .other && !name.isEmpty ? name : asset.title }
    var cost: Decimal { quantity * unitCost }
}

/// Bir varlığın güncel TL fiyatı.
struct AssetQuote: Codable, Hashable, Sendable {
    var asset: SavingsAsset
    /// Birim başına TL.
    var price: Decimal
    var date: Date
    /// Kullanıcı elle girdiyse true (otomatik güncelleme üzerine yazmaz).
    var isManual: Bool
}

/// Piyasa verisinden varlık fiyatları.
enum MarketRates {
    static let gramsPerOunce = 31.1034768

    /// TCMB today.xml → [kod: TL] (döviz satış, birim adedine bölünmüş).
    static func parseTCMB(_ xml: String) -> [String: Double] {
        guard let regex = try? NSRegularExpression(
            pattern: #"<Currency[^>]*Kod="([A-Z]+)"[\s\S]*?<Unit>(\d+)</Unit>[\s\S]*?<ForexSelling>([0-9.]*)</ForexSelling>"#) else { return [:] }
        var result: [String: Double] = [:]
        let ns = xml as NSString
        for m in regex.matches(in: xml, range: NSRange(location: 0, length: ns.length)) {
            let code = ns.substring(with: m.range(at: 1))
            guard let unit = Double(ns.substring(with: m.range(at: 2))), unit > 0,
                  let price = Double(ns.substring(with: m.range(at: 3))), price > 0 else { continue }
            result[code] = price / unit
        }
        return result
    }

    /// TCMB bülten tarihi (Tarih="11.12.2026").
    static func parseTCMBDate(_ xml: String) -> Date? {
        guard let regex = try? NSRegularExpression(pattern: #"Tarih="(\d{2})\.(\d{2})\.(\d{4})""#),
              let m = regex.firstMatch(in: xml, range: NSRange(location: 0, length: (xml as NSString).length)) else { return nil }
        let ns = xml as NSString
        guard let d = Int(ns.substring(with: m.range(at: 1))), let mo = Int(ns.substring(with: m.range(at: 2))),
              let y = Int(ns.substring(with: m.range(at: 3))) else { return nil }
        return Calendar.turkey.date(from: DateComponents(year: y, month: mo, day: d, hour: 15, minute: 30))
    }

    /// {"price": 2650.1, ...} → ons altın (USD).
    static func parseGoldOunceUSD(_ data: Data) -> Double? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let p = object["price"] as? Double, p > 0 { return p }
        if let p = object["price"] as? NSNumber, p.doubleValue > 0 { return p.doubleValue }
        return nil
    }

    /// Kurlar ve ons fiyatından tüm varlıkların TL fiyatı.
    static func quotes(currencies: [String: Double], goldOunceUSD: Double?, date: Date) -> [AssetQuote] {
        var out: [AssetQuote] = []
        for asset in SavingsAsset.allCases {
            if let code = asset.currencyCode, let tl = currencies[code] {
                out.append(AssetQuote(asset: asset, price: Money.round(Decimal(tl), scale: 4), date: date, isManual: false))
            }
            if let fine = asset.fineGoldGrams, let ounce = goldOunceUSD, let usd = currencies["USD"] {
                let gram = ounce * usd / gramsPerOunce
                out.append(AssetQuote(asset: asset, price: Money.round(Decimal(gram * fine)), date: date, isManual: false))
            }
        }
        return out
    }
}

struct SavingsSummary: Sendable {
    struct Row: Identifiable, Sendable {
        var holding: SavingsHolding
        var price: Decimal?
        var value: Decimal?
        var gain: Decimal?
        /// Nominal getiri (0.25 = %25).
        var nominalReturn: Double?
        /// Alıştan bu yana TÜFE değişimi.
        var cpiChange: Double?
        /// TÜFE'ye göre reel getiri.
        var realReturn: Double?
        var id: UUID { holding.id }
    }

    var rows: [Row]
    var totalCost: Decimal
    var totalValue: Decimal
    /// Fiyatı bilinmeyen kalemler toplam değere maliyetiyle katılır.
    var unpricedCount: Int

    var totalGain: Decimal { totalValue - totalCost }
    var totalReturn: Double? { totalCost > 0 ? Money.double(totalValue / totalCost) - 1 : nil }

    /// TÜFE kadar artsaydı bugün olacak değer (enflasyona karşı korunma eşiği).
    var inflationAdjustedCost: Decimal

    static func make(holdings: [SavingsHolding], quotes: [AssetQuote], cpi: CPISeries) -> SavingsSummary {
        let priceByAsset = Dictionary(quotes.map { ($0.asset, $0.price) }, uniquingKeysWith: { _, b in b })
        var rows: [Row] = []
        var cost: Decimal = 0
        var value: Decimal = 0
        var adjusted: Decimal = 0
        var unpriced = 0
        let latest = cpi.latest?.month
        for h in holdings.sorted(by: { $0.date > $1.date }) {
            var row = Row(holding: h)
            let c = h.cost
            cost += c
            if let latest {
                let start = MonthKey(h.date)
                row.cpiChange = start < latest ? cpi.cumulativeChange(from: start, to: latest) : 0
            }
            adjusted += Money.round(c * Decimal(1 + (row.cpiChange ?? 0)))
            if let price = priceByAsset[h.asset] {
                let v = Money.round(h.quantity * price)
                row.price = price
                row.value = v
                row.gain = v - c
                if c > 0 {
                    let nominal = Money.double(v / c) - 1
                    row.nominalReturn = nominal
                    if let cpiChange = row.cpiChange { row.realReturn = (1 + nominal) / (1 + cpiChange) - 1 }
                }
                value += v
            } else {
                unpriced += 1
                value += c
            }
            rows.append(row)
        }
        return SavingsSummary(rows: rows, totalCost: cost, totalValue: value, unpricedCount: unpriced, inflationAdjustedCost: adjusted)
    }
}
