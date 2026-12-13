import Foundation

/// Maaşın alım gücü: maaş artışı enflasyonun ne kadar önünde ya da gerisinde?
struct PurchasingPower: Sendable {
    /// 0.30 = maaş %30 arttı.
    var nominalChange: Double
    var inflation: Double
    /// Reel değişim: negatifse maaşın alım gücü azaldı.
    var realChange: Double
    /// Geçen yıl maaşın aldığı sepetin bugün kaç katı: (1 + nominal) / (1 + enflasyon).
    var basketRatio: Double
    /// Alım gücünü korumak için gereken maaş.
    var neededSalary: Decimal
    /// Gereken maaş − mevcut maaş (pozitifse açık var).
    var gap: Decimal

    static func compute(oldSalary: Decimal, newSalary: Decimal, inflation: Double) -> PurchasingPower? {
        guard oldSalary > 0, newSalary > 0, inflation > -0.99 else { return nil }
        let nominal = Money.double(newSalary / oldSalary) - 1
        let ratio = (1 + nominal) / (1 + inflation)
        let needed = Money.round(oldSalary * Decimal(1 + inflation))
        return PurchasingPower(nominalChange: nominal, inflation: inflation, realChange: ratio - 1,
                               basketRatio: ratio, neededSalary: needed, gap: needed - newSalary)
    }

    /// Maaş kategorisindeki gelirlerden önerilen değerler: bugünkü maaş = son aylardaki en yeni maaş ayı,
    /// geçen yılki = 12 ay önceki (±1 ay) maaş ayı.
    static func suggestedSalaries(ledger: Ledger, now: Date = Date(),
                                  calendar: Calendar = .turkey) -> (old: Decimal?, new: Decimal?) {
        let salaryIDs = Set(ledger.categories.filter { $0.defaultKey == "maas" }.map(\.id))
        guard !salaryIDs.isEmpty else { return (nil, nil) }
        var byMonth: [MonthKey: Decimal] = [:]
        for t in ledger.transactions where t.kind == .income && t.categoryID.map(salaryIDs.contains) == true && t.date <= now {
            byMonth[MonthKey(t.date, calendar: calendar), default: 0] += t.amount
        }
        let current = MonthKey(now, calendar: calendar)
        let newMonth = (0...3).map { current.adding(-$0) }.first { byMonth[$0] != nil }
        guard let newMonth else { return (nil, nil) }
        let target = newMonth.adding(-12)
        let oldMonth = [target, target.adding(-1), target.adding(1)].first { byMonth[$0] != nil }
        return (oldMonth.flatMap { byMonth[$0] }, byMonth[newMonth])
    }
}
