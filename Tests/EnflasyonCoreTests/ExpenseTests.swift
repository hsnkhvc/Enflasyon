import XCTest
@testable import EnflasyonCore

private let cal = Calendar.turkey

private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
}

private func parts(_ date: Date) -> [Int] {
    let c = cal.dateComponents([.year, .month, .day], from: date)
    return [c.year!, c.month!, c.day!]
}

final class InstallmentTests: XCTestCase {
    func testSplitRoundsAndPutsRemainderOnFirst() {
        XCTAssertEqual(InstallmentService.split(1000, count: 3), [Decimal(string: "333.34")!, Decimal(string: "333.33")!, Decimal(string: "333.33")!])
        let p = InstallmentService.split(Decimal(string: "200")!, count: 3)
        XCTAssertEqual(p.reduce(0, +), 200)
        XCTAssertEqual(InstallmentService.split(Decimal(string: "99.99")!, count: 2).reduce(0, +), Decimal(string: "99.99")!)
    }

    func testInstallmentsFallInThreeMonths() {
        var ledger = Ledger()
        ledger.addInstallmentPlan(title: "Telefon", total: 1000, count: 3, purchaseDate: day(2026, 1, 10),
                                  categoryID: nil, cardID: nil, paymentMethod: .debitCard)
        let items = ledger.transactions.sorted { $0.date < $1.date }
        XCTAssertEqual(items.map { parts($0.date) }, [[2026, 1, 10], [2026, 2, 10], [2026, 3, 10]])
        XCTAssertEqual(items.map(\.amount), [Decimal(string: "333.34")!, Decimal(string: "333.33")!, Decimal(string: "333.33")!])
        let a = ledger.analytics
        XCTAssertEqual(a.summary(for: MonthKey(year: 2026, month: 2)).expense, Decimal(string: "333.33")!)
        XCTAssertEqual(a.installmentsDue(in: MonthKey(year: 2026, month: 3)), Decimal(string: "333.33")!)
    }

    func testPurchaseAfterStatementGoesToNextStatement() {
        var ledger = Ledger()
        let card = CreditCard(name: "Bonus", statementDay: 15, dueDay: 25)
        ledger.upsert(card)
        ledger.addInstallmentPlan(title: "TV", total: 3000, count: 3, purchaseDate: day(2026, 3, 20),
                                  categoryID: nil, cardID: card.id, paymentMethod: .creditCard)
        let dates = ledger.transactions.map(\.date).sorted().map(parts)
        XCTAssertEqual(dates, [[2026, 4, 15], [2026, 5, 15], [2026, 6, 15]])

        var other = Ledger()
        other.upsert(card)
        other.addInstallmentPlan(title: "TV", total: 3000, count: 3, purchaseDate: day(2026, 3, 10),
                                 categoryID: nil, cardID: card.id, paymentMethod: .creditCard)
        XCTAssertEqual(parts(other.transactions.map(\.date).min()!), [2026, 3, 15])
    }

    func testEditKeepsPastInstallments() {
        var ledger = Ledger()
        let plan = ledger.addInstallmentPlan(title: "Koltuk", total: 1200, count: 4, purchaseDate: day(2026, 1, 5),
                                             categoryID: nil, cardID: nil, paymentMethod: .cash)
        // 1 ve 2. taksit geçmişte (Ocak, Şubat); toplam 1500, 5 taksite çıkar.
        ledger.updateInstallmentPlan(plan.id, title: "Koltuk takımı", total: 1500, count: 5, categoryID: nil, today: day(2026, 3, 1))
        let items = ledger.transactions.sorted { $0.date < $1.date }
        XCTAssertEqual(items.count, 5)
        XCTAssertEqual(items[0].amount, 300)
        XCTAssertEqual(items[1].amount, 300)
        XCTAssertEqual(items.reduce(Decimal(0)) { $0 + $1.amount }, 1500)
        XCTAssertEqual(items.map { parts($0.date)[1] }, [1, 2, 3, 4, 5])
        XCTAssertEqual(ledger.plan(plan.id)?.count, 5)

        ledger.deleteInstallmentPlan(plan.id)
        XCTAssertTrue(ledger.transactions.isEmpty)
        XCTAssertTrue(ledger.installmentPlans.isEmpty)
    }
}

final class CardPeriodTests: XCTestCase {
    func testPeriodAndDueDate() {
        let s = CardPeriodService(card: CreditCard(name: "World", statementDay: 15, dueDay: 25))
        let period = s.period(endingAt: day(2026, 3, 15))
        XCTAssertEqual(parts(period.start), [2026, 2, 16])
        XCTAssertEqual(parts(period.end), [2026, 3, 16])
        XCTAssertEqual(parts(s.dueDate(forClose: day(2026, 3, 15))), [2026, 3, 25])

        // Son ödeme günü kesimden küçükse bir sonraki aya düşer.
        let s2 = CardPeriodService(card: CreditCard(name: "Axess", statementDay: 28, dueDay: 7))
        XCTAssertEqual(parts(s2.dueDate(forClose: day(2026, 3, 28))), [2026, 4, 7])
    }

    func testDayClampedToMonthEnd() {
        let s = CardPeriodService(card: CreditCard(name: "X", statementDay: 31, dueDay: 10))
        XCTAssertEqual(parts(s.statementClose(in: MonthKey(year: 2026, month: 2))), [2026, 2, 28])
        XCTAssertEqual(parts(s.statementClose(in: MonthKey(year: 2028, month: 2))), [2028, 2, 29])
        XCTAssertEqual(parts(s.period(endingAt: day(2026, 3, 31)).start), [2026, 3, 1])
    }

    func testUpcomingStatementAmount() {
        let card = CreditCard(name: "Bonus", statementDay: 15, dueDay: 25)
        let s = CardPeriodService(card: card)
        let txns = [
            MoneyTransaction(kind: .expense, amount: 100, date: day(2026, 3, 1), cardID: card.id),
            MoneyTransaction(kind: .expense, amount: 50, date: day(2026, 3, 15), cardID: card.id),
            MoneyTransaction(kind: .expense, amount: 999, date: day(2026, 3, 16), cardID: card.id),
            MoneyTransaction(kind: .expense, amount: 7, date: day(2026, 3, 2)),
        ]
        let st = s.upcomingStatement(today: day(2026, 3, 20), transactions: txns)
        XCTAssertTrue(st.isClosed)
        XCTAssertEqual(parts(st.due), [2026, 3, 25])
        XCTAssertEqual(st.amount, 150)
        XCTAssertTrue(s.isWeekend(day(2026, 3, 28))) // Cumartesi
    }
}

final class RecurringTests: XCTestCase {
    func testRentOn31stFallsOnFebruaryEndAndNoDuplicates() {
        var ledger = Ledger()
        ledger.upsert(RecurringRule(title: "Kira", kind: .expense, amount: 20000, frequency: .monthly,
                                    dayOfMonth: 31, startDate: day(2026, 1, 1)))
        XCTAssertEqual(ledger.generateRecurring(today: day(2026, 3, 31)), 3)
        let dates = ledger.transactions.map(\.date).sorted().map(parts)
        XCTAssertEqual(dates, [[2026, 1, 31], [2026, 2, 28], [2026, 3, 31]])
        XCTAssertEqual(ledger.generateRecurring(today: day(2026, 3, 31)), 0)

        // Başka cihazdan gelen kayıt: kural tarihi geride kalsa bile aynı gün için ikinci işlem üretilmez.
        ledger.recurringRules[0].lastGeneratedDate = nil
        XCTAssertEqual(ledger.generateRecurring(today: day(2026, 3, 31)), 0)
        XCTAssertEqual(ledger.transactions.count, 3)
        XCTAssertEqual(ledger.generateRecurring(today: day(2026, 4, 30)), 1)
        XCTAssertEqual(parts(ledger.transactions.map(\.date).max()!), [2026, 4, 30])
    }

    func testWeeklyAndEndDate() {
        let rule = RecurringRule(title: "Pazar", kind: .expense, amount: 300, frequency: .weekly, dayOfMonth: 1,
                                 startDate: day(2026, 3, 1), endDate: day(2026, 3, 20))
        let dates = RecurringService.occurrences(of: rule, after: nil, through: day(2026, 6, 1)).map(parts)
        XCTAssertEqual(dates, [[2026, 3, 1], [2026, 3, 8], [2026, 3, 15]])
    }

    func testChangingSalaryDayDoesNotDuplicatePastMonths() {
        var ledger = Ledger()
        var rule = RecurringRule(title: "Maaş", kind: .income, amount: 50000, frequency: .monthly,
                                 dayOfMonth: 15, startDate: day(2026, 1, 15))
        ledger.upsert(rule, today: day(2026, 3, 20))
        XCTAssertEqual(ledger.generateRecurring(today: day(2026, 3, 20)), 3)

        // Maaş günü 15'ten 1'e alınır: eski günlerdeki kayıtlar silinir, her ay tek maaş kalır.
        rule = ledger.recurringRules[0]
        rule.dayOfMonth = 1
        ledger.upsert(rule, today: day(2026, 3, 20))
        ledger.generateRecurring(today: day(2026, 3, 20))
        let dates = ledger.transactions.map(\.date).sorted().map(parts)
        XCTAssertEqual(dates, [[2026, 2, 1], [2026, 3, 1]])

        // Yalnızca tutar değişirse geçmiş kayıtlar olduğu gibi kalır.
        rule = ledger.recurringRules[0]
        rule.amount = 60000
        ledger.upsert(rule, today: day(2026, 3, 20))
        ledger.generateRecurring(today: day(2026, 3, 20))
        XCTAssertEqual(ledger.transactions.map(\.amount), [50000, 50000])
    }

    func testInactiveRuleSkipped() {
        var ledger = Ledger()
        var rule = RecurringRule(title: "Spor", kind: .expense, amount: 900, frequency: .monthly, dayOfMonth: 5, startDate: day(2026, 1, 1))
        rule.isActive = false
        ledger.upsert(rule)
        XCTAssertEqual(ledger.generateRecurring(today: day(2026, 6, 1)), 0)
    }
}

final class ReceiptLinkTests: XCTestCase {
    func testReceiptCreatesAndDeletesExpense() {
        var ledger = Ledger()
        var draft = ReceiptDraft.manual(date: day(2026, 4, 3), market: "BİM")
        draft.lines = [LineDraft(rawText: "SUT", name: "Süt", productID: nil, matchKind: .new, category: .gida, unit: .litre,
                                 packageSize: 1, isWeighed: false, quantity: 2, totalPrice: 64.5)]
        let receipt = ledger.commit(draft)
        XCTAssertEqual(ledger.transactions.count, 1)
        let t = ledger.transactions[0]
        XCTAssertEqual(t.receiptID, receipt.id)
        XCTAssertEqual(t.amount, Decimal(string: "64.5")!)
        XCTAssertEqual(ledger.category(t.categoryID)?.defaultKey, "market")

        ledger.deleteReceipt(receipt.id)
        XCTAssertTrue(ledger.transactions.isEmpty)

        let second = ledger.commit(draft)
        ledger.deleteTransaction(ledger.transactions[0].id)
        XCTAssertNil(ledger.receipts.first { $0.id == second.id })
    }

    func testMigrationFromVersion1KeepsDataAndBackfills() throws {
        let receiptID = UUID()
        let json = """
        {"version":1,"receipts":[{"id":"\(receiptID)","date":"2026-02-10T10:00:00Z","market":"A101","total":250.4,
        "lines":[],"isManual":true}],"products":[],"aliases":[],"cpi":[]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let ledger = try decoder.decode(Ledger.self, from: Data(json.utf8))
        XCTAssertEqual(ledger.version, Ledger.currentVersion)
        XCTAssertEqual(ledger.receipts.count, 1)
        XCTAssertEqual(ledger.categories.count, DefaultCategories.all.count)
        XCTAssertEqual(ledger.transactions.count, 1)
        XCTAssertEqual(ledger.transactions[0].receiptID, receiptID)
        XCTAssertEqual(ledger.transactions[0].amount, Decimal(string: "250.4")!)

        // Kaydedip tekrar açınca çift kayıt oluşmaz.
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let again = try decoder.decode(Ledger.self, from: encoder.encode(ledger))
        XCTAssertEqual(again.transactions.count, 1)
        XCTAssertEqual(again.categories.count, DefaultCategories.all.count)
    }
}

final class AnalyticsTests: XCTestCase {
    private func market() -> UUID { DefaultCategories.all.first { $0.defaultKey == "market" }!.id }
    private func rent() -> UUID { DefaultCategories.all.first { $0.defaultKey == "kira" }!.id }
    private func salary() -> UUID { DefaultCategories.all.first { $0.defaultKey == "maas" }!.id }

    func testSummaryAndWeights() {
        var ledger = Ledger()
        ledger.upsert(MoneyTransaction(kind: .income, amount: 50000, date: day(2026, 5, 1), categoryID: salary()))
        ledger.upsert(MoneyTransaction(kind: .expense, amount: 20000, date: day(2026, 5, 3), categoryID: rent()))
        ledger.upsert(MoneyTransaction(kind: .expense, amount: 5000, date: day(2026, 5, 9), categoryID: market()))
        let s = ledger.analytics.summary(for: MonthKey(year: 2026, month: 5))
        XCTAssertEqual(s.income, 50000)
        XCTAssertEqual(s.expense, 25000)
        XCTAssertEqual(s.net, 25000)
        XCTAssertEqual(s.byCategory.first?.categoryID, rent())
        let w = ledger.analytics.groupWeights(endingAt: day(2026, 5, 31), months: 12)
        XCTAssertEqual(w["konut"], Decimal(string: "0.8"))
        XCTAssertEqual(w["gida"], Decimal(string: "0.2"))
        XCTAssertNil(w["maas"])
    }

    func testSpendingChangeYearlyAndFallback() {
        var ledger = Ledger()
        ledger.upsert(MoneyTransaction(kind: .expense, amount: 4000, date: day(2025, 5, 9), categoryID: market()))
        ledger.upsert(MoneyTransaction(kind: .expense, amount: 5000, date: day(2026, 5, 9), categoryID: market()))
        ledger.upsert(MoneyTransaction(kind: .expense, amount: 20000, date: day(2026, 3, 3), categoryID: rent()))
        ledger.upsert(MoneyTransaction(kind: .expense, amount: 20000, date: day(2026, 4, 3), categoryID: rent()))
        ledger.upsert(MoneyTransaction(kind: .expense, amount: 22000, date: day(2026, 5, 3), categoryID: rent()))
        let changes = ledger.analytics.spendingChanges(for: MonthKey(year: 2026, month: 5))
        let gida = changes.first { $0.group == "gida" }!
        XCTAssertTrue(gida.isYearly)
        XCTAssertEqual(gida.change, 0.25, accuracy: 1e-9)
        let konut = changes.first { $0.group == "konut" }!
        XCTAssertFalse(konut.isYearly)
        XCTAssertEqual(konut.change, 0.10, accuracy: 1e-9)
    }

    func testBlendNormalizesOverGroupsWithPrices() {
        let blended = ExpenseAnalytics.blend(weights: ["gida": Decimal(string: "0.3")!, "ev": Decimal(string: "0.1")!, "konut": Decimal(string: "0.6")!],
                                             priceChanges: ["gida": 0.40, "ev": 0.20])!
        XCTAssertEqual(blended.rate, 0.75 * 0.40 + 0.25 * 0.20, accuracy: 1e-9)
        XCTAssertEqual(blended.excludedGroups, ["konut"])
        XCTAssertNil(ExpenseAnalytics.blend(weights: ["konut": 1], priceChanges: ["gida": 0.4]))
    }

    func testGroupPriceChangesFromProductCategories() {
        var r = InflationResult()
        r.categoryAnnualRates = [.gida: 0.40, .icecek: 0.20, .temizlik: 0.30]
        r.categorySpendShare = [.gida: 0.6, .icecek: 0.2, .temizlik: 0.2]
        let g = ExpenseAnalytics.groupPriceChanges(from: r)
        XCTAssertEqual(g["gida"]!, (0.40 * 0.6 + 0.20 * 0.2) / 0.8, accuracy: 1e-9)
        XCTAssertEqual(g["ev"]!, 0.30, accuracy: 1e-9)
    }
}

final class MoneyTests: XCTestCase {
    func testFormatting() {
        XCTAssertEqual(Fmt.money(Decimal(string: "1234.56")!), "₺1.234,56")
        XCTAssertEqual(Fmt.money(-5), "-₺5,00")
        XCTAssertEqual(Fmt.signedMoney(100), "+₺100,00")
        XCTAssertEqual(Fmt.editable(Decimal(string: "1234.5")!), "1234,50")
    }

    func testParse() {
        XCTAssertEqual(Money.parse("1.234,56"), Decimal(string: "1234.56"))
        XCTAssertEqual(Money.parse("1234,5"), Decimal(string: "1234.5"))
        XCTAssertEqual(Money.parse("₺ 250"), 250)
        XCTAssertEqual(Money.parse("1.250"), 1250)
        XCTAssertEqual(Money.parse("12.5"), Decimal(string: "12.5"))
        XCTAssertNil(Money.parse("abc"))
        XCTAssertNil(Money.parse(""))
    }

    func testSampleTransactionsUseDefaultCategories() {
        let txns = SampleData.transactions(months: 3, endingAt: day(2026, 6, 30))
        XCTAssertFalse(txns.isEmpty)
        let ids = Set(DefaultCategories.all.map(\.id))
        XCTAssertTrue(txns.allSatisfy { $0.categoryID.map(ids.contains) ?? false })
    }
}
