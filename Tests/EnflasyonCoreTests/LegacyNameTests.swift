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
