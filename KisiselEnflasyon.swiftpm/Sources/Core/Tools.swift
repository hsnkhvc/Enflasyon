import Foundation

// MARK: - Kira artışı

/// Konut ve çatılı iş yeri kiralarında yasal üst sınır: önceki kira yılının 12 aylık TÜFE ortalamalarına
/// göre değişim oranı (TBK 344).
enum RentIncrease {
    struct Result: Sendable {
        /// Hesapta kullanılan TÜFE ayı (yenileme ayından önceki son açıklanmış ay).
        var month: MonthKey
        /// 0.3488 = %34,88
        var rate: Double
        /// Aylık oranlardan endeksle hesaplandı mı (yoksa yıllık oranların ortalamasıyla yaklaşık mı)?
        var isExact: Bool
        var newRent: Decimal
        var increase: Decimal
        /// Yenileme ayının verisi henüz açıklanmadı mı?
        var isProvisional: Bool
    }

    /// `month` için 12 aylık ortalamalara göre değişim (kesir).
    static func twelveMonthAverageChange(_ series: CPISeries, month: MonthKey) -> (rate: Double, exact: Bool)? {
        let refs = Dictionary(series.references.map { ($0.month, $0) }, uniquingKeysWith: { _, b in b })
        let window = MonthKey.range(from: month.adding(-23), through: month)
        if window.allSatisfy({ refs[$0]?.monthlyGeneral != nil }) {
            var index: [Double] = [100]
            for m in window.dropFirst() {
                index.append(index[index.count - 1] * (1 + (refs[m]?.monthlyGeneral ?? 0) / 100))
            }
            let current = index[12...].reduce(0, +)
            let previous = index[..<12].reduce(0, +)
            return (current / previous - 1, true)
        }
        let annual = MonthKey.range(from: month.adding(-11), through: month).compactMap { refs[$0]?.annualGeneral }
        guard annual.count == 12 else { return nil }
        return (annual.reduce(0, +) / 12 / 100, false)
    }

    /// Kira yenileme ayına göre azami yeni kira. Kullanılan oran, yenileme ayından önceki ayın oranıdır;
    /// o ay henüz açıklanmadıysa en son açıklanan ay kullanılır.
    static func calculate(rent: Decimal, renewal: MonthKey, series: CPISeries) -> Result? {
        guard let latest = series.latest?.month else { return nil }
        let wanted = renewal.adding(-1)
        let month = min(wanted, latest)
        guard let change = twelveMonthAverageChange(series, month: month) else { return nil }
        let newRent = Money.round(rent * Decimal(1 + change.rate))
        return Result(month: month, rate: change.rate, isExact: change.exact, newRent: newRent,
                      increase: newRent - rent, isProvisional: month < wanted)
    }
}

// MARK: - Abonelikler ve düzenli ödemeler

struct SubscriptionItem: Identifiable, Sendable {
    var rule: RecurringRule
    /// Aylık karşılığı.
    var monthly: Decimal
    var yearly: Decimal
    /// İlk ve son üretilen ödeme arasındaki değişim (fiyat artışı).
    var priceChange: Double?
    var firstAmount: Decimal?
    /// Bugünden itibaren önümüzdeki 12 ayda ödenecek toplam (bitiş tarihi varsa ona kadar).
    var next12Months: Decimal = 0
    /// Bitiş tarihi varsa: bugünden sonra kalan ödeme sayısı ve toplamı.
    var remainingCount: Int?
    var remainingTotal: Decimal?
    var id: UUID { rule.id }
}

enum Subscriptions {
    static func items(rules: [RecurringRule], transactions: [MoneyTransaction], today: Date = Date(),
                      calendar: Calendar = .turkey) -> [SubscriptionItem] {
        let todayStart = calendar.dayStart(today)
        // Süresi dolmuş kurallar artık abonelik sayılmaz.
        let live = rules.filter { rule in
            guard rule.isActive, rule.kind == .expense else { return false }
            if let end = rule.endDate, calendar.dayStart(end) < todayStart { return false }
            return true
        }
        return live.map { rule in
            let monthly: Decimal
            switch rule.frequency {
            case .weekly: monthly = rule.amount * 52 / 12
            case .monthly: monthly = rule.amount
            case .yearly: monthly = rule.amount / 12
            }
            let paid = transactions.filter { $0.recurringRuleID == rule.id }.sorted { $0.date < $1.date }
            var change: Double?
            if let first = paid.first?.amount, first > 0, rule.amount != first {
                change = Money.double(rule.amount / first) - 1
            }
            let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart
            let horizon = calendar.date(byAdding: .year, value: 1, to: todayStart) ?? todayStart
            let coming = RecurringService.occurrences(of: rule, after: yesterday, through: horizon, calendar: calendar)
            var item = SubscriptionItem(rule: rule, monthly: Money.round(monthly), yearly: Money.round(monthly * 12),
                                        priceChange: change, firstAmount: paid.first?.amount,
                                        next12Months: rule.amount * Decimal(coming.count))
            if let end = rule.endDate {
                let future = RecurringService.occurrences(of: rule, after: todayStart, through: end, calendar: calendar)
                item.remainingCount = future.count
                item.remainingTotal = rule.amount * Decimal(future.count)
            }
            return item
        }
        .sorted { $0.monthly > $1.monthly }
    }
}

// MARK: - Alışveriş listesi

struct ShoppingItem: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var productID: UUID?
    /// Paket adedi; tartılan üründe kg.
    var quantity: Double
    var isDone: Bool
    var createdAt: Date

    init(id: UUID = UUID(), name: String, productID: UUID? = nil, quantity: Double = 1, isDone: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.productID = productID
        self.quantity = quantity
        self.isDone = isDone
        self.createdAt = createdAt
    }
}

struct ShoppingEstimate: Sendable {
    struct Line: Sendable {
        var itemID: UUID
        /// Son alım fiyatına göre tahmini tutar.
        var estimate: Double?
        /// Son 6 ayda birim fiyatı en düşük market.
        var cheapestMarket: String?
        var cheapestUnitPrice: Double?
    }

    var lines: [UUID: Line]
    var total: Double
    var missing: Int
    /// Listedeki ürünlerin toplamının en ucuz olduğu market (en az yarısı bilinen marketler).
    var bestMarket: (name: String, total: Double)?

    static func make(items: [ShoppingItem], ledger: Ledger, now: Date = Date()) -> ShoppingEstimate {
        let since = Calendar.turkey.date(byAdding: .month, value: -6, to: now) ?? now
        var lines: [UUID: Line] = [:]
        var total = 0.0
        var missing = 0
        var marketTotals: [String: (total: Double, count: Int)] = [:]
        let open = items.filter { !$0.isDone }
        for item in open {
            guard let id = item.productID, let product = ledger.product(id) else {
                missing += 1
                lines[item.id] = Line(itemID: item.id)
                continue
            }
            let purchases = ledger.purchases(of: id)
            let qty = product.isWeighed ? item.quantity : item.quantity * product.packageSize
            var estimate: Double?
            if let last = purchases.first?.line, let unit = last.unitPrice {
                estimate = unit * qty
            }
            var byMarket: [String: Double] = [:]
            for p in purchases where p.receipt.date >= since && !p.receipt.market.isEmpty {
                // purchases en yeniden eskiye sıralı: her marketin en güncel fiyatı.
                if byMarket[p.receipt.market] == nil, let unit = p.line.unitPrice { byMarket[p.receipt.market] = unit }
            }
            let cheapest = byMarket.min { $0.value < $1.value }
            for (market, unit) in byMarket {
                var entry = marketTotals[market] ?? (0, 0)
                entry.total += unit * qty
                entry.count += 1
                marketTotals[market] = entry
            }
            if let estimate { total += estimate } else { missing += 1 }
            lines[item.id] = Line(itemID: item.id, estimate: estimate, cheapestMarket: cheapest?.key, cheapestUnitPrice: cheapest?.value)
        }
        let known = open.count - missing
        let best = marketTotals.filter { known > 0 && $0.value.count == known }
            .min { $0.value.total < $1.value.total }
            .map { (name: $0.key, total: $0.value.total) }
        return ShoppingEstimate(lines: lines, total: total, missing: missing, bestMarket: best)
    }
}

// MARK: - Raf önü birim fiyat karşılaştırması

enum UnitPriceCompare {
    /// Birim fiyat (TL / kg, L veya adet). Miktar gram/ml girildiyse 1000'e bölünür.
    static func unitPrice(price: Double, amount: Double, inSmallUnits: Bool) -> Double? {
        let base = inSmallUnits ? amount / 1000 : amount
        guard price > 0, base > 0 else { return nil }
        return price / base
    }
}
