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
