import Foundation

/// Yıl sonu özeti: bir takvim yılının harcama, fiyat artışı ve enflasyon özeti.
struct YearReview: Sendable {
    struct CategoryAmount: Identifiable, Sendable {
        var categoryID: UUID?
        var amount: Decimal
        var id: String { categoryID?.uuidString ?? "none" }
    }

    struct MonthAmount: Sendable {
        var month: MonthKey
        var amount: Decimal
    }

    struct Riser: Identifiable, Sendable {
        var id: UUID
        var name: String
        /// 0.45 = yıl içinde %45 zamlandı.
        var change: Double
    }

    var year: Int
    var income: Decimal = 0
    var expense: Decimal = 0
    var receiptCount = 0
    var topCategories: [CategoryAmount] = []
    var busiestMonth: MonthAmount?
    var risers: [Riser] = []
    /// Yıl sonuna kadarki verilerle kişisel enflasyon (yalnızca yıl içinde veri varsa).
    var personalInflation: Double?
    /// Aralık ayındaki yıllık TÜFE (kesir).
    var officialInflation: Double?

    var hasData: Bool { expense > 0 || income > 0 || receiptCount > 0 }

    static func make(year: Int, ledger: Ledger, calendar: Calendar = .turkey) -> YearReview {
        var review = YearReview(year: year)
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let end = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)) else { return review }
        let interval = DateInterval(start: start, end: end)

        let analytics = ledger.analytics
        var byCategory: [UUID?: Decimal] = [:]
        for t in analytics.transactions(in: interval) {
            switch t.kind {
            case .income: review.income += t.amount
            case .expense:
                review.expense += t.amount
                byCategory[t.categoryID, default: 0] += t.amount
            }
        }
        review.topCategories = byCategory.map { CategoryAmount(categoryID: $0.key, amount: $0.value) }
            .sorted { $0.amount > $1.amount }
            .prefix(3).map { $0 }

        var busiest: MonthAmount?
        for m in 1...12 {
            let key = MonthKey(year: year, month: m)
            let spent = analytics.summary(for: key).expense
            if spent > 0, spent > (busiest?.amount ?? 0) { busiest = MonthAmount(month: key, amount: spent) }
        }
        review.busiestMonth = busiest

        review.receiptCount = ledger.receipts.filter { $0.date >= start && $0.date < end }.count

        let allPoints = ledger.pricePoints()
        let inYear = allPoints.filter { $0.date >= start && $0.date < end }
        let grouped = Dictionary(grouping: inYear, by: \.productID)
        var risers: [Riser] = []
        for (id, points) in grouped {
            let sorted = points.sorted { $0.date < $1.date }
            guard let first = sorted.first, let last = sorted.last, sorted.count >= 2,
                  last.date.timeIntervalSince(first.date) >= 14 * 86_400, first.unitPrice > 0 else { continue }
            let change = last.unitPrice / first.unitPrice - 1
            if change > 0, let name = ledger.product(id)?.name { risers.append(Riser(id: id, name: name, change: change)) }
        }
        review.risers = risers.sorted { $0.change > $1.change }.prefix(5).map { $0 }

        let result = InflationCalculator.compute(points: allPoints.filter { $0.date < end })
        if let latest = result.latestMonth, latest.year == year { review.personalInflation = result.annualRate }

        if let ref = ledger.cpiSeries.reference(atOrBefore: MonthKey(year: year, month: 12)), ref.month.year == year {
            review.officialInflation = ref.annualGeneral / 100
        }
        return review
    }

    /// Verisi olan yıllar (yeniden eskiye); bugünün yılı her zaman vardır.
    static func availableYears(ledger: Ledger, now: Date = Date(), calendar: Calendar = .turkey) -> [Int] {
        var years: Set<Int> = [calendar.component(.year, from: now)]
        for r in ledger.receipts { years.insert(calendar.component(.year, from: r.date)) }
        for t in ledger.transactions { years.insert(calendar.component(.year, from: t.date)) }
        return years.sorted(by: >)
    }
}
