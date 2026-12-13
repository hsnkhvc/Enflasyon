import XCTest
@testable import EnflasyonCore

/// Eski sürümün ürün adlarını nasıl bozduğu; onarım bu çıktıyla eşleşen adlara uygulanır.
final class LegacyNameTests: XCTestCase {
    func testLegacyNameMatchesOldBehavior() {
        XCTAssertEqual(TextNormalizer.legacyDisplayName("ERIKLI SU 5LT"), "Erıklı Su 5lt")
        XCTAssertEqual(TextNormalizer.legacyDisplayName("ERIKLI SU 5LT ЗАЛАВQIA"), "Erıklı Su 5lt Залавqıa")
        XCTAssertEqual(TextNormalizer.legacyDisplayName("BONFILE"), "Bonfıle")
    }
}

final class BundledCPITests: XCTestCase {
    func testBundledFillsMissingFoodButKeepsStoredValues() {
        var l = Ledger()
        let m = MonthKey(year: 2026, month: 10)
        l.cpi = [CPIReference(month: m, annualGeneral: 33.0, annualFood: nil, monthlyGeneral: nil, monthlyFood: nil)]
        let bundled = [
            CPIReference(month: m, annualGeneral: 30.0, annualFood: 31.5, monthlyGeneral: 1.1, monthlyFood: 2.2),
            CPIReference(month: MonthKey(year: 2026, month: 11), annualGeneral: 30.08, annualFood: 31.5, monthlyGeneral: 1.11, monthlyFood: 2.24),
        ]
        l.mergeBundledCPI(bundled)
        XCTAssertEqual(l.cpi.count, 2)
        XCTAssertEqual(l.cpi[0].annualGeneral, 33.0)        // kayıtlı değer korunur
        XCTAssertEqual(l.cpi[0].annualFood, 31.5)           // boş alan dolar
        XCTAssertEqual(l.cpi[0].monthlyFood, 2.2)
        XCTAssertEqual(l.cpi[1].annualGeneral, 30.08)
    }
}

final class SkippedLineTests: XCTestCase {
    func testWrappedNameWithSeparateAmountLine() {
        let lines = [
            "BIM BIRLESIK MAGAZALAR A.S.",
            "TARIH: 12.12.2026  SAAT: 14:32",
            "PINAR SUT 1 LT  %1  *34,50",
            "UNAL FIRINDAN TAZE EKMEK",
            "%1  *12,00",
            "DOMATES KG  %1  *45,90",
            "TOPKDV  *1,20",
            "TOPLAM  *92,40",
        ]
        let parsed = ReceiptParser.parse(lines: lines)
        XCTAssertEqual(parsed.items.count, 2)
        let skipped = ReceiptParser.skippedLines(rawLines: lines, parsed: parsed)
        XCTAssertEqual(skipped.count, 1)
        XCTAssertEqual(skipped.first?.amount, 12.0)
        XCTAssertEqual(skipped.first?.name, "UNAL FIRINDAN TAZE EKMEK")
    }

    func testDiscountsTotalsAndMetadataAreNotSkipped() {
        let lines = [
            "PINAR SUT 1 LT  %1  *34,50",
            "INDIRIM  -5,00",
            "KDV  *0,31",
            "TOPLAM  *29,50",
            "NAKIT  *30,00",
        ]
        let parsed = ReceiptParser.parse(lines: lines)
        XCTAssertTrue(ReceiptParser.skippedLines(rawLines: lines, parsed: parsed).isEmpty)
    }
}
