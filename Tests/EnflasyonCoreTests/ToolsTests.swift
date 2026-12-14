import XCTest
@testable import EnflasyonCore

private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
    Calendar.turkey.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
}

final class RentIncreaseTests: XCTestCase {
    func testTwelveMonthAverageMatchesOfficialDecember2025() {
        let series = CPISeries(CPIDefaults.bundled)
        let r = RentIncrease.twelveMonthAverageChange(series, month: MonthKey(year: 2025, month: 12))!
        XCTAssertTrue(r.exact)
        XCTAssertEqual(r.rate * 100, 34.88, accuracy: 0.05)
    }

    func testCalculateUsesPreviousMonth() {
        let series = CPISeries(CPIDefaults.bundled)
        let r = RentIncrease.calculate(rent: 20000, renewal: MonthKey(year: 2026, month: 1), series: series)!
        XCTAssertEqual(r.month, MonthKey(year: 2025, month: 12))
        XCTAssertFalse(r.isProvisional)
        XCTAssertEqual(Money.double(r.newRent), 20000 * (1 + r.rate), accuracy: 0.01)
        XCTAssertEqual(r.increase, r.newRent - 20000)

        let future = RentIncrease.calculate(rent: 20000, renewal: series.latest!.month.adding(5), series: series)!
        XCTAssertTrue(future.isProvisional)
        XCTAssertEqual(future.month, series.latest!.month)
    }

    func testFallsBackToAnnualAverage() {
        let refs = (0..<12).map { CPIReference(month: MonthKey(year: 2030, month: 1).adding($0), annualGeneral: 24) }
        let r = RentIncrease.twelveMonthAverageChange(CPISeries(refs), month: MonthKey(year: 2030, month: 12))!
        XCTAssertFalse(r.exact)
        XCTAssertEqual(r.rate, 0.24, accuracy: 1e-9)
    }
}

final class SubscriptionTests: XCTestCase {
    func testMonthlyEquivalentAndPriceChange() {
        var ledger = Ledger()
        var netflix = RecurringRule(title: "Netflix", kind: .expense, amount: 200, frequency: .monthly, dayOfMonth: 5, startDate: day(2026, 1, 1))
        ledger.upsert(netflix)
        ledger.generateRecurring(today: day(2026, 3, 10))
        netflix = ledger.recurringRules[0]
        netflix.amount = 250
        ledger.upsert(netflix)
        ledger.upsert(RecurringRule(title: "Sigorta", kind: .expense, amount: 1200, frequency: .yearly, dayOfMonth: 1, startDate: day(2026, 1, 1)))
        ledger.upsert(RecurringRule(title: "Maaş", kind: .income, amount: 50000, frequency: .monthly, dayOfMonth: 1, startDate: day(2026, 1, 1)))
        let items = Subscriptions.items(rules: ledger.recurringRules, transactions: ledger.transactions)
        XCTAssertEqual(items.count, 2)
        let n = items.first { $0.rule.title == "Netflix" }!
        XCTAssertEqual(n.monthly, 250)
        XCTAssertEqual(n.yearly, 3000)
        XCTAssertEqual(n.priceChange!, 0.25, accuracy: 1e-9)
        XCTAssertEqual(items.first { $0.rule.title == "Sigorta" }!.monthly, 100)
    }
}

final class ShoppingTests: XCTestCase {
    func testEstimateAndCheapestMarket() {
        var ledger = Ledger()
        var draft = ReceiptDraft.manual(date: day(2026, 11, 3), market: "Migros")
        draft.lines = [LineDraft(rawText: "SUT", name: "Süt 1 L", productID: nil, matchKind: .new, category: .gida, unit: .litre,
                                 packageSize: 1, isWeighed: false, quantity: 1, totalPrice: 40)]
        ledger.commit(draft)
        let milk = ledger.products[0].id
        var bim = ReceiptDraft.manual(date: day(2026, 11, 20), market: "BİM")
        bim.lines = [LineDraft(rawText: "SUT", name: "Süt 1 L", productID: milk, matchKind: .remembered, category: .gida, unit: .litre,
                               packageSize: 1, isWeighed: false, quantity: 2, totalPrice: 70)]
        ledger.commit(bim)
        ledger.upsert(ShoppingItem(name: "Süt", productID: milk, quantity: 3))
        ledger.upsert(ShoppingItem(name: "Ekmek"))
        let e = ShoppingEstimate.make(items: ledger.shoppingItems, ledger: ledger, now: day(2026, 12, 1))
        XCTAssertEqual(e.total, 105, accuracy: 0.001) // son fiyat 35 TL × 3
        XCTAssertEqual(e.missing, 1)
        let line = e.lines[ledger.shoppingItems[0].id]!
        XCTAssertEqual(line.cheapestMarket, "BİM")
        XCTAssertEqual(e.bestMarket?.name, "BİM")
    }

    func testUnitPriceCompare() {
        XCTAssertEqual(UnitPriceCompare.unitPrice(price: 89, amount: 450, inSmallUnits: true)!, 197.78, accuracy: 0.01)
        XCTAssertEqual(UnitPriceCompare.unitPrice(price: 189, amount: 1, inSmallUnits: false)!, 189, accuracy: 0.01)
        XCTAssertNil(UnitPriceCompare.unitPrice(price: 10, amount: 0, inSmallUnits: true))
    }
}

final class SavingsTests: XCTestCase {
    let xml = """
    <?xml version="1.0" encoding="UTF-8"?>
    <Tarih_Date Tarih="11.12.2026" Date="12/11/2026"  Bulten_No="2026/234" >
    <Currency CrossOrder="0" Kod="USD" CurrencyCode="USD">
    <Unit>1</Unit><Isim>ABD DOLARI</Isim>
    <ForexBuying>51.0188</ForexBuying><ForexSelling>51.1107</ForexSelling>
    </Currency>
    <Currency CrossOrder="8" Kod="JPY" CurrencyCode="JPY">
    <Unit>100</Unit><Isim>JAPON YENİ</Isim>
    <ForexBuying>32.6</ForexBuying><ForexSelling>32.8</ForexSelling>
    </Currency>
    <Currency CrossOrder="9" Kod="EUR" CurrencyCode="EUR">
    <Unit>1</Unit><Isim>EURO</Isim>
    <ForexBuying>59.0</ForexBuying><ForexSelling>59.2</ForexSelling>
    </Currency>
    <Currency CrossOrder="20" Kod="XDR" CurrencyCode="XDR">
    <Unit>1</Unit><ForexBuying>68.0</ForexBuying><ForexSelling></ForexSelling>
    </Currency>
    </Tarih_Date>
    """

    func testParseTCMB() {
        let rates = MarketRates.parseTCMB(xml)
        XCTAssertEqual(rates["USD"]!, 51.1107, accuracy: 1e-9)
        XCTAssertEqual(rates["EUR"]!, 59.2, accuracy: 1e-9)
        XCTAssertEqual(rates["JPY"]!, 0.328, accuracy: 1e-9)
        XCTAssertNil(rates["XDR"])
        let date = MarketRates.parseTCMBDate(xml)!
        XCTAssertEqual(Calendar.turkey.component(.day, from: date), 11)
        XCTAssertEqual(MarketRates.parseGoldOunceUSD(Data(#"{"name":"Gold","price":2650.5,"symbol":"XAU"}"#.utf8)), 2650.5)
        XCTAssertNil(MarketRates.parseGoldOunceUSD(Data("{}".utf8)))
    }

    func testQuotesAndSummary() {
        let quotes = MarketRates.quotes(currencies: ["USD": 50], goldOunceUSD: 3110.34768, date: day(2026, 12, 11))
        let gram = quotes.first { $0.asset == .gramGold }!.price
        XCTAssertEqual(Money.double(gram), 5000, accuracy: 0.01)
        XCTAssertEqual(Money.double(quotes.first { $0.asset == .quarter }!.price), 5000 * 1.6038, accuracy: 0.05)
        XCTAssertEqual(quotes.first { $0.asset == .usd }!.price, 50)
        XCTAssertNil(quotes.first { $0.asset == .eur })

        var ledger = Ledger()
        ledger.upsert(SavingsHolding(asset: .gramGold, quantity: 10, unitCost: 4000, date: day(2026, 1, 15)))
        ledger.upsert(SavingsHolding(asset: .other, name: "Fon", quantity: 1, unitCost: 1000, date: day(2026, 6, 1)))
        ledger.mergeAutomaticQuotes(quotes)
        let s = SavingsSummary.make(holdings: ledger.holdings, quotes: ledger.quotes, cpi: CPISeries(CPIDefaults.bundled))
        XCTAssertEqual(s.totalCost, 41000)
        XCTAssertEqual(Money.double(s.totalValue), 51000, accuracy: 0.1)
        XCTAssertEqual(s.unpricedCount, 1)
        let gold = s.rows.first { $0.holding.asset == .gramGold }!
        XCTAssertEqual(gold.nominalReturn!, 0.25, accuracy: 1e-6)
        XCTAssertNotNil(gold.cpiChange)
        XCTAssertEqual(gold.realReturn!, 1.25 / (1 + gold.cpiChange!) - 1, accuracy: 1e-9)
        XCTAssertGreaterThan(Money.double(s.inflationAdjustedCost), 41000)

        // Elle girilen fiyat otomatik güncellemeyle ezilmez.
        ledger.setManualQuote(.gramGold, price: 4500)
        ledger.mergeAutomaticQuotes(quotes)
        XCTAssertEqual(ledger.quote(.gramGold)?.price, 4500)
        ledger.setManualQuote(.gramGold, price: nil)
        XCTAssertNil(ledger.quote(.gramGold))
    }

    func testOldLedgerWithoutToolsDecodes() throws {
        var ledger = Ledger()
        ledger.upsert(ShoppingItem(name: "Süt"))
        ledger.upsert(SavingsHolding(asset: .usd, quantity: 100, unitCost: 40, date: day(2026, 1, 1)))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let again = try decoder.decode(Ledger.self, from: encoder.encode(ledger))
        XCTAssertEqual(again.shoppingItems.count, 1)
        XCTAssertEqual(again.holdings.first?.quantity, 100)
        let v2 = #"{"version":2,"receipts":[],"products":[],"aliases":[],"cpi":[]}"#
        XCTAssertTrue(try decoder.decode(Ledger.self, from: Data(v2.utf8)).holdings.isEmpty)
    }
}

final class SubscriptionEndDateTests: XCTestCase {
    func testRemainingUntilEndDate() {
        // Telefon: 1.500 TL, ayın 14'ü, 14 Aralık 2026 - 6 Şubat 2027.
        let rule = RecurringRule(title: "Telefon", kind: .expense, amount: 1500, frequency: .monthly, dayOfMonth: 14,
                                 startDate: day(2026, 12, 14), endDate: day(2027, 2, 6))
        let items = Subscriptions.items(rules: [rule], transactions: [], today: day(2026, 12, 14))
        XCTAssertEqual(items.count, 1)
        // 14 Ara bugün (geçmiş sayılır), 14 Oca kalan; 14 Şub bitişten sonra.
        XCTAssertEqual(items[0].remainingCount, 1)
        XCTAssertEqual(items[0].remainingTotal, 1500)
        // Önümüzdeki 12 ay: 14 Ara + 14 Oca.
        XCTAssertEqual(items[0].next12Months, 3000)
    }

    func testEndedRuleIsNotASubscription() {
        let rule = RecurringRule(title: "Eski", kind: .expense, amount: 100, frequency: .monthly, dayOfMonth: 1,
                                 startDate: day(2026, 1, 1), endDate: day(2026, 6, 1))
        XCTAssertTrue(Subscriptions.items(rules: [rule], transactions: [], today: day(2026, 12, 14)).isEmpty)
    }

    func testOpenEndedRuleCountsTwelveMonths() {
        let rule = RecurringRule(title: "Netflix", kind: .expense, amount: 200, frequency: .monthly, dayOfMonth: 5,
                                 startDate: day(2026, 1, 1))
        let item = Subscriptions.items(rules: [rule], transactions: [], today: day(2026, 12, 14))[0]
        XCTAssertNil(item.remainingCount)
        XCTAssertEqual(item.next12Months, 2400)
    }
}
