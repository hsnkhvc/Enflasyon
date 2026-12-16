import Foundation

// MARK: - Kredi kartı dönemleri

/// Hesap kesim / son ödeme tarihleri. Ekstre dönemi: önceki hesap kesim günü + 1 → bu ayın hesap kesim günü.
struct CardPeriodService: Sendable {
    var card: CreditCard
    var calendar: Calendar = .turkey

    /// `month` ayındaki hesap kesim tarihi (ayda o gün yoksa son gün).
    func statementClose(in month: MonthKey) -> Date {
        calendar.clampedDate(in: month, day: card.statementDay)
    }

    /// Bu tarihte yapılan harcamanın yazılacağı ekstrenin kesim tarihi.
    func closingDate(forPurchase date: Date) -> Date {
        let month = MonthKey(date, calendar: calendar)
        let close = statementClose(in: month)
        if calendar.dayStart(date) <= calendar.dayStart(close) { return close }
        return statementClose(in: month.adding(1))
    }

    /// Kesim tarihi `close` olan ekstrenin dönemi [başlangıç, bitiş).
    func period(endingAt close: Date) -> DateInterval {
        let month = MonthKey(close, calendar: calendar)
        let previous = statementClose(in: month.adding(-1))
        let start = calendar.date(byAdding: .day, value: 1, to: calendar.dayStart(previous)) ?? previous
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.dayStart(close)) ?? close
        return DateInterval(start: start, end: end)
    }

    /// Bugünü içeren (henüz kesilmemiş) dönem.
    func currentPeriod(today: Date = Date()) -> DateInterval {
        period(endingAt: closingDate(forPurchase: today))
    }

    /// Kesim tarihi `close` olan ekstrenin son ödeme tarihi (kesimden sonraki ilk son ödeme günü).
    /// Hafta sonuna denk gelirse tarih değiştirilmez.
    func dueDate(forClose close: Date) -> Date {
        let month = MonthKey(close, calendar: calendar)
        let due = calendar.clampedDate(in: month, day: card.dueDay)
        if calendar.dayStart(due) > calendar.dayStart(close) { return due }
        return calendar.clampedDate(in: month.adding(1), day: card.dueDay)
    }

    func isWeekend(_ date: Date) -> Bool {
        let weekday = calendar.component(.weekday, from: date)
        return weekday == 1 || weekday == 7
    }

    /// Dönemdeki kart harcaması (iadeler/gelir düşülür).
    func spending(in interval: DateInterval, transactions: [MoneyTransaction]) -> Decimal {
        transactions.filter { $0.cardID == card.id && interval.contains($0.date) && $0.date < interval.end }
            .reduce(Decimal(0)) { $0 + ($1.kind == .expense ? $1.amount : -$1.amount) }
    }

    struct Statement: Sendable, Hashable {
        var close: Date
        var due: Date
        var amount: Decimal
        /// Kesim tarihi geçti mi (tutar kesinleşti mi)?
        var isClosed: Bool
    }

    /// Ödenmesi yaklaşan ekstre: kesilmiş ve son ödemesi geçmemiş olan, yoksa içinde bulunulan dönem.
    func upcomingStatement(today: Date = Date(), transactions: [MoneyTransaction]) -> Statement {
        let day = calendar.dayStart(today)
        let month = MonthKey(today, calendar: calendar)
        for m in [month.adding(-1), month] {
            let close = statementClose(in: m)
            let due = dueDate(forClose: close)
            if calendar.dayStart(close) < day, calendar.dayStart(due) >= day {
                return Statement(close: close, due: due,
                                 amount: spending(in: period(endingAt: close), transactions: transactions), isClosed: true)
            }
        }
        let close = closingDate(forPurchase: today)
        return Statement(close: close, due: dueDate(forClose: close),
                         amount: spending(in: period(endingAt: close), transactions: transactions), isClosed: false)
    }

    /// Bugünden sonra son ödemesi olan ilk `count` ekstre (bildirim planlamak için).
    func nextStatements(today: Date = Date(), count: Int = 2, transactions: [MoneyTransaction]) -> [Statement] {
        let day = calendar.dayStart(today)
        let month = MonthKey(today, calendar: calendar)
        var result: [Statement] = []
        for offset in -1...count + 1 {
            let close = statementClose(in: month.adding(offset))
            let due = dueDate(forClose: close)
            guard calendar.dayStart(due) >= day else { continue }
            result.append(Statement(close: close, due: due,
                                    amount: spending(in: period(endingAt: close), transactions: transactions),
                                    isClosed: calendar.dayStart(close) < day))
            if result.count == count { break }
        }
        return result
    }
}

// MARK: - Taksit

enum InstallmentService {
    static let allowedCounts = 2...36

    /// Toplamı `count` taksite böler; her taksit kuruşa yuvarlanır, fark ilk taksite eklenir.
    /// 1.000 / 3 → 333,34 + 333,33 + 333,33
    static func split(_ total: Decimal, count: Int) -> [Decimal] {
        guard count > 0 else { return [] }
        let each = Money.round(total / Decimal(count))
        var parts = Array(repeating: each, count: count)
        parts[0] += total - each * Decimal(count)
        return parts
    }

    /// `index`. taksitin (0'dan) düştüğü tarih.
    /// Kartlı alışverişte taksitler ekstre kesim tarihlerine düşer: kesimden sonraki alışverişin
    /// ilk taksiti bir sonraki ekstreye yazılır. Kartsızda alışveriş gününden itibaren her ay.
    static func date(index: Int, firstDate: Date, purchaseDate: Date, card: CreditCard?, calendar: Calendar = .turkey) -> Date {
        let month = MonthKey(firstDate, calendar: calendar).adding(index)
        if let card {
            return CardPeriodService(card: card, calendar: calendar).statementClose(in: month)
        }
        return calendar.clampedDate(in: month, day: calendar.component(.day, from: purchaseDate))
    }

    static func firstDate(purchaseDate: Date, card: CreditCard?, calendar: Calendar = .turkey) -> Date {
        if let card {
            return CardPeriodService(card: card, calendar: calendar).closingDate(forPurchase: purchaseDate)
        }
        return purchaseDate
    }

    /// Yeni plan ve taksit işlemleri.
    static func makePlan(title: String, total: Decimal, count: Int, purchaseDate: Date,
                         categoryID: UUID?, card: CreditCard?, paymentMethod: PaymentMethod,
                         calendar: Calendar = .turkey) -> (InstallmentPlan, [MoneyTransaction]) {
        let n = min(max(count, allowedCounts.lowerBound), allowedCounts.upperBound)
        let first = firstDate(purchaseDate: purchaseDate, card: card, calendar: calendar)
        let plan = InstallmentPlan(title: title, totalAmount: total, count: n, purchaseDate: purchaseDate,
                                   firstDate: first, categoryID: categoryID, cardID: card?.id,
                                   paymentMethod: card == nil ? paymentMethod : .creditCard)
        return (plan, transactions(for: plan, indices: 0..<n, amounts: split(total, count: n), card: card, calendar: calendar))
    }

    static func transactions(for plan: InstallmentPlan, indices: Range<Int>, amounts: [Decimal],
                             card: CreditCard?, calendar: Calendar = .turkey) -> [MoneyTransaction] {
        zip(indices, amounts).map { i, amount in
            MoneyTransaction(kind: .expense, amount: amount,
                             date: date(index: i, firstDate: plan.firstDate, purchaseDate: plan.purchaseDate, card: card, calendar: calendar),
                             note: "\(plan.title) (\(i + 1)/\(plan.count))",
                             paymentMethod: plan.paymentMethod, categoryID: plan.categoryID, cardID: plan.cardID,
                             installmentPlanID: plan.id, installmentIndex: i + 1)
        }
    }

    /// Planı düzenler: geçmiş tarihli taksitler aynen kalır, kalanlar yeni toplam ve sayıya göre yeniden üretilir.
    /// Dönen dizi, planın güncel tüm taksitleridir.
    static func regenerate(plan: InstallmentPlan, newTitle: String, newTotal: Decimal, newCount: Int,
                           categoryID: UUID?, existing: [MoneyTransaction], card: CreditCard?,
                           today: Date = Date(), calendar: Calendar = .turkey) -> (InstallmentPlan, [MoneyTransaction]) {
        let day = calendar.dayStart(today)
        let past = existing.filter { $0.installmentPlanID == plan.id && calendar.dayStart($0.date) < day }
            .sorted { ($0.installmentIndex ?? 0) < ($1.installmentIndex ?? 0) }
        var updated = plan
        updated.title = newTitle
        updated.categoryID = categoryID
        let count = max(min(max(newCount, allowedCounts.lowerBound), allowedCounts.upperBound), past.count)
        updated.count = count
        let paid = past.reduce(Decimal(0)) { $0 + $1.amount }
        updated.totalAmount = max(newTotal, paid)
        let remaining = count - past.count
        guard remaining > 0 else { return (updated, past) }
        let future = transactions(for: updated, indices: past.count..<count,
                                  amounts: split(updated.totalAmount - paid, count: remaining), card: card, calendar: calendar)
        return (updated, past + future)
    }
}

// MARK: - Tekrarlayan işlemler

enum RecurringService {
    /// `after` (hariç) ile `through` (dahil) arasındaki tekrar tarihleri.
    static func occurrences(of rule: RecurringRule, after: Date?, through: Date, calendar: Calendar = .turkey, limit: Int = 600) -> [Date] {
        let startDay = calendar.dayStart(rule.startDate)
        var endDay = calendar.dayStart(through)
        if let end = rule.endDate { endDay = min(endDay, calendar.dayStart(end)) }
        let afterDay = after.map { calendar.dayStart($0) }
        var result: [Date] = []
        var i = 0
        while result.count < limit, i < limit * 2 {
            let date: Date
            switch rule.frequency {
            case .weekly:
                date = calendar.date(byAdding: .day, value: 7 * i, to: rule.startDate) ?? rule.startDate
            case .monthly:
                date = calendar.clampedDate(in: MonthKey(rule.startDate, calendar: calendar).adding(i), day: rule.dayOfMonth)
            case .yearly:
                date = calendar.clampedDate(in: MonthKey(rule.startDate, calendar: calendar).adding(12 * i), day: rule.dayOfMonth)
            }
            i += 1
            let day = calendar.dayStart(date)
            if day > endDay { break }
            if day < startDay { continue }
            if let afterDay, day <= afterDay { continue }
            result.append(date)
        }
        return result
    }

    /// Başlangıç tarihi geçmişteyse kayıt anında geriye dönük eklenecek işlem sayısı için uyarı metni.
    static func backfillNote(for rule: RecurringRule, today: Date = Date(), calendar: Calendar = .turkey) -> String? {
        let count = occurrences(of: rule, after: nil, through: today, calendar: calendar).count
        guard count > 1 else { return nil }
        return "Başlangıç geçmişte: kaydedince geçmiş dönemler için \(count) işlem birden eklenir. Yalnızca bundan sonrası için başlangıcı bugüne al."
    }

    /// Aktif kurallar için bugüne kadar eksik kalan işlemleri üretir.
    /// Aynı kural + aynı gün için ikinci işlem üretilmez (iki cihazda çift kayıt olmasın).
    static func generate(rules: [RecurringRule], existing: [MoneyTransaction], today: Date = Date(),
                         calendar: Calendar = .turkey) -> (new: [MoneyTransaction], rules: [RecurringRule]) {
        var produced: [MoneyTransaction] = []
        var updatedRules = rules
        var taken = Set(existing.compactMap { t in t.recurringRuleID.map { "\($0)|\(calendar.dayStart(t.date).timeIntervalSince1970)" } })
        for (index, rule) in rules.enumerated() where rule.isActive {
            let dates = occurrences(of: rule, after: rule.lastGeneratedDate, through: today, calendar: calendar)
            for date in dates {
                let key = "\(rule.id)|\(calendar.dayStart(date).timeIntervalSince1970)"
                guard !taken.contains(key) else { continue }
                taken.insert(key)
                produced.append(MoneyTransaction(kind: rule.kind, amount: rule.amount, date: date, note: rule.title,
                                                 paymentMethod: rule.paymentMethod, categoryID: rule.categoryID,
                                                 cardID: rule.cardID, recurringRuleID: rule.id))
            }
            if let last = dates.last {
                updatedRules[index].lastGeneratedDate = last
            }
        }
        return (produced, updatedRules)
    }
}
