import Foundation

/// Enflasyon modülünün gider verisine eriştiği tek arayüz.
protocol SpendingProvider {
    func totalSpending(group: String, in interval: DateInterval) -> Decimal
    func groupWeights(endingAt date: Date, months: Int) -> [String: Decimal]
}

struct MonthlySummary: Sendable {
    var month: MonthKey
    var income: Decimal = 0
    var expense: Decimal = 0
    var net: Decimal { income - expense }
    /// Gider kategorilerine göre dağılım (büyükten küçüğe). Kategorisizler nil anahtarla.
    var byCategory: [(categoryID: UUID?, amount: Decimal)] = []
}

/// Kategori harcama değişimi (fiyat + miktar etkisi birlikte).
struct GroupSpendingChange: Identifiable, Sendable {
    var group: String
    var current: Decimal
    var reference: Decimal
    /// 0.25 = %25 artış.
    var change: Double
    /// true: geçen yılın aynı ayına göre; false: son 3 ayın ortalamasına göre (aylık).
    var isYearly: Bool
    var id: String { group }
}

/// Gider ağırlıklı kişisel enflasyon (bölüm 7.2).
struct BlendedInflation: Sendable {
    struct Part: Identifiable, Sendable {
        var group: String
        /// Normalize edilmiş ağırlık (toplam 1).
        var weight: Double
        var priceChange: Double
        var id: String { group }
    }

    var rate: Double
    var parts: [Part]
    /// Gider verisi olup fiyat verisi olmayan gruplar.
    var excludedGroups: [String]
}

struct ExpenseAnalytics: SpendingProvider, Sendable {
    var transactions: [MoneyTransaction]
    var categories: [ExpenseCategory]
    var calendar: Calendar = .turkey

    private var groupByCategory: [UUID: String] {
        Dictionary(categories.compactMap { c in c.inflationGroup.map { (c.id, $0) } }, uniquingKeysWith: { a, _ in a })
    }

    func monthInterval(_ month: MonthKey) -> DateInterval {
        let start = calendar.date(from: DateComponents(year: month.year, month: month.month, day: 1)) ?? Date()
        let next = month.adding(1)
        let end = calendar.date(from: DateComponents(year: next.year, month: next.month, day: 1)) ?? start
        return DateInterval(start: start, end: end)
    }

    func transactions(in interval: DateInterval) -> [MoneyTransaction] {
        transactions.filter { $0.date >= interval.start && $0.date < interval.end }
    }

    /// Takvim ayı özeti. Taksitler düştükleri aya yazılır.
    func summary(for month: MonthKey) -> MonthlySummary {
        var s = MonthlySummary(month: month)
        var byCategory: [UUID?: Decimal] = [:]
        for t in transactions(in: monthInterval(month)) {
            switch t.kind {
            case .income: s.income += t.amount
            case .expense:
                s.expense += t.amount
                byCategory[t.categoryID, default: 0] += t.amount
            }
        }
        s.byCategory = byCategory.map { ($0.key, $0.value) }.sorted { $0.amount > $1.amount }
        return s
    }

    /// `month` ayında tarihi olan taksitlerin toplamı.
    func installmentsDue(in month: MonthKey) -> Decimal {
        transactions(in: monthInterval(month)).filter { $0.installmentPlanID != nil && $0.kind == .expense }
            .reduce(Decimal(0)) { $0 + $1.amount }
    }

    // MARK: SpendingProvider

    func totalSpending(group: String, in interval: DateInterval) -> Decimal {
        let map = groupByCategory
        return transactions(in: interval)
            .filter { $0.kind == .expense && $0.categoryID.flatMap { map[$0] } == group }
            .reduce(Decimal(0)) { $0 + $1.amount }
    }

    /// Son `months` takvim ayında (date'in ayı dahil) her grubun harcama payı. Toplam 1.
    func groupWeights(endingAt date: Date, months: Int) -> [String: Decimal] {
        let end = MonthKey(date, calendar: calendar)
        let interval = DateInterval(start: monthInterval(end.adding(-(months - 1))).start, end: monthInterval(end).end)
        let map = groupByCategory
        var totals: [String: Decimal] = [:]
        for t in transactions(in: interval) where t.kind == .expense {
            if let g = t.categoryID.flatMap({ map[$0] }) { totals[g, default: 0] += t.amount }
        }
        let sum = totals.values.reduce(Decimal(0), +)
        guard sum > 0 else { return [:] }
        return totals.mapValues { $0 / sum }
    }

    // MARK: Göstergeler

    /// Her grup için bu ayın harcamasını geçen yılın aynı ayıyla karşılaştırır. Geçen yıl verisi yoksa
    /// son 3 ayın ortalamasına göre aylık değişimi verir.
    func spendingChanges(for month: MonthKey) -> [GroupSpendingChange] {
        var result: [GroupSpendingChange] = []
        for (group, _) in InflationGroup.all {
            let current = totalSpending(group: group, in: monthInterval(month))
            guard current > 0 else { continue }
            let lastYear = totalSpending(group: group, in: monthInterval(month.adding(-12)))
            if lastYear > 0 {
                result.append(GroupSpendingChange(group: group, current: current, reference: lastYear,
                                                  change: Money.double(current / lastYear) - 1, isYearly: true))
                continue
            }
            let previous = (1...3).map { totalSpending(group: group, in: monthInterval(month.adding(-$0))) }
            let withData = previous.filter { $0 > 0 }
            guard !withData.isEmpty else { continue }
            let average = withData.reduce(Decimal(0), +) / Decimal(withData.count)
            result.append(GroupSpendingChange(group: group, current: current, reference: average,
                                              change: Money.double(current / average) - 1, isYearly: false))
        }
        return result.sorted { $0.current > $1.current }
    }

    /// Kişisel enflasyon = Σ (grup ağırlığı × grup fiyat değişimi). Fiyat verisi olmayan gruplar çıkarılır,
    /// kalan ağırlıklar 1'e normalize edilir.
    static func blend(weights: [String: Decimal], priceChanges: [String: Double]) -> BlendedInflation? {
        let usable = weights.filter { priceChanges[$0.key] != nil && $0.value > 0 }
        let sum = usable.values.reduce(Decimal(0), +)
        guard sum > 0 else { return nil }
        let parts = usable.map { g, w in
            BlendedInflation.Part(group: g, weight: Money.double(w / sum), priceChange: priceChanges[g] ?? 0)
        }
        .sorted { $0.weight > $1.weight }
        let rate = parts.reduce(0) { $0 + $1.weight * $1.priceChange }
        let excluded = weights.keys.filter { usable[$0] == nil }.sorted()
        return BlendedInflation(rate: rate, parts: parts, excludedGroups: excluded)
    }

    /// Ürün fiyatı verisinden grup bazında fiyat değişimi: grup içindeki ürün kategorileri harcama payıyla ağırlıklanır.
    static func groupPriceChanges(from result: InflationResult) -> [String: Double] {
        var sums: [String: (weighted: Double, weight: Double)] = [:]
        for (category, rate) in result.categoryAnnualRates {
            guard let group = InflationGroup.group(for: category) else { continue }
            let share = max(result.categorySpendShare[category] ?? 0, 0.000_001)
            var entry = sums[group] ?? (0, 0)
            entry.weighted += rate * share
            entry.weight += share
            sums[group] = entry
        }
        return sums.compactMapValues { $0.weight > 0 ? $0.weighted / $0.weight : nil }
    }
}
