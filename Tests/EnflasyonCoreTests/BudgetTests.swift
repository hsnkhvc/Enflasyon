import XCTest
@testable import EnflasyonCore

final class BudgetTests: XCTestCase {
    let cal = Calendar.turkey
    let market = DefaultCategories.id(1)
    let rent = DefaultCategories.id(3)

    func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func analytics(_ items: [(UUID, Decimal, Date)]) -> ExpenseAnalytics {
        let txs = items.map { MoneyTransaction(kind: .expense, amount: $0.1, date: $0.2, categoryID: $0.0) }
        return ExpenseAnalytics(transactions: txs, categories: DefaultCategories.all, calendar: cal)
    }

    func testLevelsAndRemaining() {
        let a = analytics([(market, 8_500, date(2026, 12, 5)), (rent, 20_000, date(2026, 12, 1))])
        let limits = [BudgetLimit(categoryID: market, amount: 10_000), BudgetLimit(categoryID: rent, amount: 20_000),
                      BudgetLimit(categoryID: nil, amount: 50_000)]
        let st = BudgetService.statuses(limits: limits, analytics: a, month: MonthKey(year: 2026, month: 12), now: date(2026, 12, 6))
        XCTAssertEqual(st.count, 3)
        XCTAssertEqual(st[0].limit.categoryID, rent)          // kira: doldu → en kötü başta
        XCTAssertEqual(st[0].level, .over)
        let m = st.first { $0.limit.categoryID == market }!
        XCTAssertEqual(m.level, .warning)
        XCTAssertEqual(m.remaining, 1_500)
        XCTAssertEqual(m.ratio, 0.85, accuracy: 1e-9)
        let total = st.first { $0.limit.categoryID == nil }!
        XCTAssertEqual(total.spent, 28_500)
        XCTAssertEqual(total.level, .ok)
    }

    func testProjectionOnlyWhenEnoughDaysPassed() {
        let a = analytics([(market, 3_000, date(2026, 12, 8))])
        let limit = [BudgetLimit(categoryID: market, amount: 10_000)]
        let early = BudgetService.statuses(limits: limit, analytics: a, month: MonthKey(year: 2026, month: 12), now: date(2026, 12, 5))
        XCTAssertNil(early[0].projected)
        // 10. günde 3000 harcandı → 31 günde ≈ 9300.
        let mid = BudgetService.statuses(limits: limit, analytics: a, month: MonthKey(year: 2026, month: 12), now: date(2026, 12, 10))
        XCTAssertEqual(mid[0].projected, 9_300)
        XCTAssertFalse(mid[0].projectedOver)
        // Geçmiş ayda tahmin yok.
        let past = BudgetService.statuses(limits: limit, analytics: a, month: MonthKey(year: 2026, month: 12), now: date(2027, 1, 20))
        XCTAssertNil(past[0].projected)
    }

    func testWorsenedOnlyReportsCrossings() {
        let limit = BudgetLimit(categoryID: market, amount: 1_000)
        func status(_ spent: Decimal) -> BudgetStatus {
            BudgetStatus(limit: limit, spent: spent, ratio: Money.double(spent / 1_000),
                         level: BudgetService.level(spent: spent, limit: 1_000), projected: nil)
        }
        XCTAssertEqual(BudgetService.worsened(previous: [limit.id: .ok], now: [status(850)]).count, 1)
        XCTAssertTrue(BudgetService.worsened(previous: [limit.id: .warning], now: [status(900)]).isEmpty)
        XCTAssertEqual(BudgetService.worsened(previous: [limit.id: .warning], now: [status(1_000)]).count, 1)
        XCTAssertTrue(BudgetService.worsened(previous: [limit.id: .over], now: [status(500)]).isEmpty)
        XCTAssertEqual(BudgetService.worsened(previous: [:], now: [status(1_200)]).count, 1)
    }

    func testLedgerBudgetsCrudAndCompatibility() throws {
        var l = Ledger()
        l.upsertBudget(BudgetLimit(categoryID: market, amount: 5_000))
        l.upsertBudget(BudgetLimit(categoryID: market, amount: 6_000))     // aynı kategori: güncellenir
        XCTAssertEqual(l.budgets.count, 1)
        XCTAssertEqual(l.budgets[0].amount, 6_000)
        l.upsertBudget(BudgetLimit(categoryID: nil, amount: 30_000))
        XCTAssertEqual(l.budgets.count, 2)

        // Eski dosyada budgets alanı yoktur.
        let old = try Ledger.makeEncoder().encode(Ledger())
        var obj = try JSONSerialization.jsonObject(with: old) as! [String: Any]
        obj.removeValue(forKey: "budgets")
        let decoded = try Ledger.decode(try JSONSerialization.data(withJSONObject: obj))
        XCTAssertTrue(decoded.budgets.isEmpty)

        // Gidiş-dönüş.
        let round = try Ledger.decode(try Ledger.makeEncoder().encode(l))
        XCTAssertEqual(round.budgets.count, 2)

        // Kategori silinince limiti de gider.
        let custom = ExpenseCategory(name: "Hobi", icon: "star", colorHex: "#FF0000", kind: .expense, sortOrder: 99)
        l.categories.append(custom)
        l.upsertBudget(BudgetLimit(categoryID: custom.id, amount: 1_000))
        l.deleteCategory(custom.id)
        XCTAssertFalse(l.budgets.contains { $0.categoryID == custom.id })
    }
}
