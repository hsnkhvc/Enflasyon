import XCTest
@testable import EnflasyonCore

final class ExtrasTests: XCTestCase {
    let cal = Calendar.turkey
    func date(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

    func milkLedger(prices: [(Date, Double)]) -> (Ledger, TrackedProduct) {
        var l = Ledger()
        let milk = TrackedProduct(name: "Süt", category: .gida, unit: .litre, packageSize: 1)
        l.products = [milk]
        l.receipts = prices.map { d, p in
            Receipt(date: d, market: "BİM", total: p,
                    lines: [ReceiptLine(rawText: "SUT", quantity: 1, packageSize: 1, unit: .litre, totalPrice: p, productID: milk.id)])
        }
        return (l, milk)
    }

    // MARK: CSV

    func testCSVTextEscapesAndBlocksFormulas() {
        XCTAssertEqual(CSVExport.text("Süt \"tam\""), "\"Süt \"\"tam\"\"\"")
        XCTAssertEqual(CSVExport.text("=HYPERLINK(\"x\")"), "\"'=HYPERLINK(\"\"x\"\")\"")
        XCTAssertEqual(CSVExport.text("+90 555"), "\"'+90 555\"")
        XCTAssertEqual(CSVExport.text("a\nb"), "\"a b\"")
    }

    func testTransactionsCSV() {
        var l = Ledger()
        let market = DefaultCategories.id(1)
        l.transactions = [
            MoneyTransaction(kind: .expense, amount: 450.5, date: date(2026, 12, 3), note: "=cmd", categoryID: market),
            MoneyTransaction(kind: .income, amount: 40_000, date: date(2026, 12, 1)),
        ]
        let lines = CSVExport.transactions(l).split(separator: "\n").map(String.init)
        XCTAssertEqual(lines[0], "Tarih;Tür;Kategori;Tutar (TL);Açıklama;Ödeme;Kart;Taksit")
        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines[1].contains(";Gelir;"))          // 1 Aralık önce
        XCTAssertTrue(lines[2].contains(";Gider;"))
        XCTAssertTrue(lines[2].contains("450,50"))
        XCTAssertTrue(lines[2].contains("'=cmd"))
    }

    func testBackupRoundTripAndRejection() throws {
        let (l, _) = milkLedger(prices: [(date(2026, 1, 10), 30), (date(2026, 2, 10), 33)])
        let data = try l.backupData()
        let back = Ledger.restored(from: data)
        XCTAssertEqual(back?.receipts.count, 2)
        XCTAssertEqual(back?.products.first?.name, "Süt")
        XCTAssertNil(Ledger.restored(from: Data("bozuk".utf8)))
        var obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        obj["version"] = 99
        XCTAssertNil(Ledger.restored(from: try JSONSerialization.data(withJSONObject: obj)))
    }

    // MARK: Yıl özeti

    func testYearReview() {
        var (l, _) = milkLedger(prices: [(date(2026, 1, 10), 30), (date(2026, 11, 10), 45), (date(2025, 5, 1), 20)])
        let market = DefaultCategories.id(1), rent = DefaultCategories.id(3)
        l.transactions = [
            MoneyTransaction(kind: .expense, amount: 1_000, date: date(2026, 3, 5), categoryID: market),
            MoneyTransaction(kind: .expense, amount: 12_000, date: date(2026, 7, 1), categoryID: rent),
            MoneyTransaction(kind: .expense, amount: 500, date: date(2026, 7, 9), categoryID: market),
            MoneyTransaction(kind: .income, amount: 40_000, date: date(2026, 7, 1)),
            MoneyTransaction(kind: .expense, amount: 999, date: date(2025, 7, 1), categoryID: market),
        ]
        let r = YearReview.make(year: 2026, ledger: l)
        XCTAssertEqual(r.expense, 13_500)
        XCTAssertEqual(r.income, 40_000)
        XCTAssertEqual(r.receiptCount, 2)
        XCTAssertEqual(r.topCategories.first?.categoryID, rent)
        XCTAssertEqual(r.busiestMonth?.month, MonthKey(year: 2026, month: 7))
        XCTAssertEqual(r.risers.count, 1)
        XCTAssertEqual(r.risers[0].change, 0.5, accuracy: 1e-9)       // 30 → 45; 2025 fişi sayılmaz
        XCTAssertNotNil(r.officialInflation)
        XCTAssertTrue(r.hasData)
        XCTAssertFalse(YearReview.make(year: 2020, ledger: l).hasData)
        XCTAssertEqual(YearReview.availableYears(ledger: l, now: date(2026, 12, 13)), [2026, 2025])
    }

    // MARK: Maaşın alım gücü

    func testPurchasingPower() throws {
        let p = try XCTUnwrap(PurchasingPower.compute(oldSalary: 40_000, newSalary: 50_000, inflation: 0.30))
        XCTAssertEqual(p.nominalChange, 0.25, accuracy: 1e-9)
        XCTAssertEqual(p.realChange, 1.25 / 1.3 - 1, accuracy: 1e-9)
        XCTAssertEqual(p.neededSalary, 52_000)
        XCTAssertEqual(p.gap, 2_000)
        XCTAssertNil(PurchasingPower.compute(oldSalary: 0, newSalary: 1, inflation: 0.3))
        let better = try XCTUnwrap(PurchasingPower.compute(oldSalary: 40_000, newSalary: 60_000, inflation: 0.30))
        XCTAssertGreaterThan(better.realChange, 0)
        XCTAssertLessThan(better.gap, 0)
    }

    func testSuggestedSalaries() {
        var l = Ledger()
        let salary = DefaultCategories.id(12)      // maaş
        XCTAssertEqual(l.categories.first { $0.id == salary }?.defaultKey, "maas")
        l.transactions = [
            MoneyTransaction(kind: .income, amount: 35_000, date: date(2025, 12, 1), categoryID: salary),
            MoneyTransaction(kind: .income, amount: 48_000, date: date(2026, 12, 1), categoryID: salary),
            MoneyTransaction(kind: .income, amount: 5_000, date: date(2026, 12, 5)),           // maaş değil
        ]
        let s = PurchasingPower.suggestedSalaries(ledger: l, now: date(2026, 12, 13))
        XCTAssertEqual(s.old, 35_000)
        XCTAssertEqual(s.new, 48_000)
        XCTAssertNil(PurchasingPower.suggestedSalaries(ledger: Ledger(), now: date(2026, 12, 13)).new)
    }

    // MARK: Fiyat artışı

    func testPriceRiseDetector() {
        let (l, milk) = milkLedger(prices: [(date(2026, 11, 1), 30), (date(2026, 12, 1), 36)])
        let latest = l.receipts.first { $0.date == date(2026, 12, 1) }!
        let rises = PriceRiseDetector.rises(in: latest, ledger: l)
        XCTAssertEqual(rises.count, 1)
        XCTAssertEqual(rises[0].id, milk.id)
        XCTAssertEqual(rises[0].change, 0.2, accuracy: 1e-9)
        // %5 artış eşiğin altında.
        let (l2, _) = milkLedger(prices: [(date(2026, 11, 1), 30), (date(2026, 12, 1), 31.5)])
        XCTAssertTrue(PriceRiseDetector.rises(in: l2.receipts.first { $0.date == date(2026, 12, 1) }!, ledger: l2).isEmpty)
        // İlk alım: karşılaştırılacak öncül yok.
        let first = l.receipts.first { $0.date == date(2026, 11, 1) }!
        XCTAssertTrue(PriceRiseDetector.rises(in: first, ledger: l).isEmpty)
    }
}

private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
    Calendar.turkey.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
}

final class SavingsCSVTests: XCTestCase {
    private func sample() -> [SavingsHolding] {
        [
            SavingsHolding(asset: .gramGold, quantity: Decimal(string: "9")!, unitCost: Decimal(string: "6400")!, date: day(2026, 12, 14)),
            SavingsHolding(asset: .gramGold, quantity: Decimal(string: "0.02")!, unitCost: Decimal(string: "5957.5")!, date: day(2026, 11, 3), note: "hediye; ufak"),
            SavingsHolding(asset: .other, name: "=Fon", quantity: 3, unitCost: 100, date: day(2026, 1, 5)),
        ]
    }

    func testRoundTrip() {
        let text = SavingsCSV.export(sample())
        let parsed = SavingsCSV.parse(text)
        XCTAssertEqual(parsed.invalid, 0)
        XCTAssertEqual(parsed.holdings.count, 3)
        let small = parsed.holdings.first { $0.quantity == Decimal(string: "0.02")! }
        XCTAssertEqual(small?.unitCost, Decimal(string: "5957.5")!)
        XCTAssertEqual(small?.note, "hediye; ufak")
        let fon = parsed.holdings.first { $0.asset == .other }
        XCTAssertEqual(fon?.name, "=Fon")   // formül koruması geri alınır
    }

    func testFormulaGuardInExport() {
        let text = SavingsCSV.export(sample())
        XCTAssertTrue(text.contains("\"'=Fon\""))
    }

    func testParsesCommaDelimitedAndNoHeader() {
        let csv = "gramGold,,2,\"6.100,50\",05.12.2026,\nusd,,100,35.5,2026-11-01,"
        let r = SavingsCSV.parse(csv)
        XCTAssertEqual(r.holdings.count, 2)
        XCTAssertEqual(r.holdings[0].unitCost, Decimal(string: "6100.5")!)
        XCTAssertEqual(r.holdings[1].asset, .usd)
    }

    func testInvalidRowsCounted() {
        let csv = SavingsCSV.header + "\nBilinmeyen;;1;10;01.01.2026;\nDolar;;abc;10;01.01.2026;\nDolar;;1;10;31.31.2026;\nDolar;;1;10;01.01.2026;"
        let r = SavingsCSV.parse(csv)
        XCTAssertEqual(r.holdings.count, 1)
        XCTAssertEqual(r.invalid, 3)
    }

    func testImportSkipsDuplicates() {
        var ledger = Ledger()
        ledger.holdings = sample()
        let result = ledger.importHoldings(SavingsCSV.parse(SavingsCSV.export(sample())).holdings)
        XCTAssertEqual(result.added, 0)
        XCTAssertEqual(result.duplicates, 3)
        let more = ledger.importHoldings([SavingsHolding(asset: .usd, quantity: 10, unitCost: 30, date: day(2026, 2, 2))])
        XCTAssertEqual(more.added, 1)
        XCTAssertEqual(ledger.holdings.count, 4)
    }
}
